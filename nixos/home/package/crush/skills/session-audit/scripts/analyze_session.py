#!/usr/bin/env python3
"""Read-only analyzer for Crush session token/time usage.

Opens a Crush SQLite session database without writing to it and prints a
JSON report for one session (the most recently updated top-level session
by default).

Usage:
    python3 analyze_session.py [--db PATH] [--session ID] [--top N]
"""

import argparse
import json
import os
import sqlite3
import sys
from collections import Counter, defaultdict

DB_CANDIDATES = (
    ".crush/crush.db",
    "~/.crush/crush.db",
    "~/.local/share/crush/crush.db",
    "~/.local/state/crush/crush.db",
)

# Tools whose input names a file path. read_files only stores one row per
# path, so repeat detection has to come from the tool calls themselves.
FILE_TOOLS = {
    "view",
    "grep",
    "glob",
    "lsp_definition",
    "lsp_references",
    "lsp_symbols",
    "lsp_call_hierarchy",
}


def find_db(explicit):
    candidates = []
    if explicit:
        candidates.append(os.path.expanduser(explicit))
    current = os.getcwd()
    while True:
        candidates.append(os.path.join(current, ".crush", "crush.db"))
        parent = os.path.dirname(current)
        if parent == current:
            break
        current = parent
    candidates.extend(os.path.expanduser(p) for p in DB_CANDIDATES)
    for path in candidates:
        if os.path.isfile(path):
            return path
    return None


def load_json(raw, default):
    if not raw:
        return default
    try:
        return json.loads(raw)
    except (TypeError, ValueError):
        return default


def table_cols(con, table):
    try:
        return {row[1] for row in con.execute("pragma table_info(%s)" % table)}
    except sqlite3.Error:
        return set()


def pick_session(con, cols, session_id):
    if session_id:
        row = con.execute("select * from sessions where id=?", (session_id,)).fetchone()
        if row is None:
            sys.exit("session not found: %s" % session_id)
        return row
    query = "select * from sessions"
    if "parent_session_id" in cols:
        query += " where parent_session_id is null"
    query += " order by updated_at desc limit 1"
    row = con.execute(query).fetchone()
    if row is None:
        sys.exit("no sessions in database")
    return row


def new_tool_stat():
    return {
        "calls": 0,
        "total_ms": 0,
        "max_ms": 0,
        "result_bytes": 0,
        "max_result_bytes": 0,
        "errors": 0,
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", help="path to crush.db (default: auto-detect)")
    ap.add_argument("--session", help="session id (default: most recently updated)")
    ap.add_argument("--top", type=int, default=10, help="largest results to show")
    args = ap.parse_args()

    db = find_db(args.db)
    if not db:
        sys.exit("crush database not found (looked for .crush/crush.db)")

    con = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=5)
    con.row_factory = sqlite3.Row

    session_cols = table_cols(con, "sessions")
    session = pick_session(con, session_cols, args.session)
    sid = session["id"]

    msgs = list(
        con.execute(
            "select * from messages where session_id=? order by created_at asc",
            (sid,),
        )
    )

    by_role = Counter()
    assistant_seconds = []
    calls = {}
    tools = defaultdict(new_tool_stat)
    largest = []
    bash_commands = Counter()
    file_access = Counter()

    for msg in msgs:
        role = msg["role"]
        by_role[role] += 1
        if role == "assistant" and msg["finished_at"] and msg["created_at"]:
            assistant_seconds.append(msg["finished_at"] - msg["created_at"])

        for part in load_json(msg["parts"], []):
            kind = part.get("type")
            data = part.get("data") or {}
            if kind == "tool_call":
                calls[data.get("id")] = data
                name = data.get("name") or "unknown"
                tools[name]["calls"] += 1
                payload = load_json(data.get("input"), {})
                if isinstance(payload, dict):
                    if name == "bash":
                        command = payload.get("command")
                        if command:
                            bash_commands[command] += 1
                    elif name in FILE_TOOLS:
                        path = payload.get("file_path") or payload.get("path")
                        if path:
                            file_access[path] += 1
            elif kind == "tool_result":
                call = calls.get(data.get("tool_call_id"), {})
                name = data.get("name") or call.get("name") or "unknown"
                stat = tools[name]
                start = call.get("started_at_ms")
                end = data.get("finished_at_ms")
                if isinstance(start, int) and isinstance(end, int) and end >= start:
                    duration = end - start
                    stat["total_ms"] += duration
                    stat["max_ms"] = max(stat["max_ms"], duration)
                content = data.get("content") or ""
                size = len(content)
                stat["result_bytes"] += size
                stat["max_result_bytes"] = max(stat["max_result_bytes"], size)
                if data.get("is_error"):
                    stat["errors"] += 1
                largest.append(
                    {
                        "tool": name,
                        "bytes": size,
                        "preview": content[:160].replace("\n", " "),
                    }
                )

    tool_summary = {}
    for name, stat in tools.items():
        avg = round(stat["total_ms"] / stat["calls"]) if stat["calls"] else 0
        tool_summary[name] = {
            "calls": stat["calls"],
            "total_ms": stat["total_ms"],
            "avg_ms": avg,
            "max_ms": stat["max_ms"],
            "result_bytes": stat["result_bytes"],
            "max_result_bytes": stat["max_result_bytes"],
            "errors": stat["errors"],
        }

    repeated_reads = [
        {"path": path, "reads": n}
        for path, n in file_access.most_common()
        if n > 1
    ]

    repeated_commands = [
        {"command": cmd, "count": n}
        for cmd, n in bash_commands.most_common()
        if n > 1
    ]

    wall_seconds = None
    if session["updated_at"] and session["created_at"]:
        wall_seconds = session["updated_at"] - session["created_at"]

    report = {
        "db": db,
        "session": {
            "id": sid,
            "title": session["title"],
            "message_count": session["message_count"],
            "prompt_tokens": session["prompt_tokens"],
            "completion_tokens": session["completion_tokens"],
            "cost": session["cost"],
            "created_at": session["created_at"],
            "updated_at": session["updated_at"],
            "wall_seconds": wall_seconds,
        },
        "messages": {
            "total": len(msgs),
            "by_role": dict(by_role),
            "assistant_seconds_total": sum(assistant_seconds),
            "assistant_seconds_avg": (
                round(sum(assistant_seconds) / len(assistant_seconds), 1)
                if assistant_seconds
                else None
            ),
            "assistant_seconds_max": max(assistant_seconds) if assistant_seconds else None,
        },
        "tools": tool_summary,
        "largest_results": sorted(largest, key=lambda x: x["bytes"], reverse=True)[
            : max(args.top, 1)
        ],
        "repeated_reads": repeated_reads,
        "repeated_commands": repeated_commands,
    }

    json.dump(report, sys.stdout, indent=2)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
