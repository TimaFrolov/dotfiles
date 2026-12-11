---
name: session-audit
description: Analyze the current Crush session's time and token usage, explain where it went, and produce a concrete change proposal for the configuration sources (system prompt, skills, crushrc/crush.json, AGENTS.md) that the user can hand to their system-configuration agent.
user-invocable: true
---

# Session Audit

Measure what a session spent (tokens, wall time, tool calls), explain the
causes, and turn that into a reviewable proposal for the user's Crush
configuration sources.

## 1. Locate the session database

The database is SQLite at `<project>/.crush/crush.db`, falling back to
`~/.crush/crush.db` and `~/.local/share/crush/crush.db`. Always open it
read-only: never write to it while a session may be running.

The analyzer sits next to this file at `scripts/analyze_session.py`. Resolve it
relative to the SKILL.md location you were given and run it:

```
python3 <skill-dir>/scripts/analyze_session.py [--db PATH] [--session ID]
```

With no `--session`, it picks the most recently updated top-level session. If
the user names a session, pass `--session`. The report is JSON on stdout.

## 2. Read the numbers

The JSON contains:

- `session`: prompt/completion tokens, cost, wall-clock seconds, message count
- `messages`: counts per role, assistant generation seconds (total/avg/max)
- `tools.<name>`: calls, total/avg/max elapsed ms, result bytes, errors
- `largest_results`: the tool outputs that grew context the most
- `repeated_reads`: files opened more than once (from `view`/`grep`/`glob`)
- `repeated_commands`: identical shell commands run more than once

`session.cost` is what the provider reported. If it is 0 while tokens are
non-zero, the model has no pricing configured; compute cost from the token
counts times the model's published per-1M rates and mark it inferred.

Treat these as measured facts. Do not invent numbers. If a field is missing or
null, say so instead of guessing.

## 3. Find the cause

Look for concrete, measured waste, for example:

- One or two tools dominate bytes or time (huge `bash`/`view`/`grep` output)
- The same files or commands repeated across the session
- Many small turns where one larger turn would do
- Signs the configuration can fix: overly broad instructions, no guidance to
  cap tool output, a skill that should be loaded explicitly, a stale AGENTS.md,
  model or summary settings that do not match the work

Separate what the data proves from what you infer.

## 4. Write the proposal

Produce a short report plus a paste-ready handoff for the
system-configuration agent. Every proposed change must name:

- the config surface: system prompt (`system-prompt.md` / CRUSH.md), a skill
  (`SKILL.md`), `crushrc` / `crush.json`, or `AGENTS.md`
- the exact edit (before/after snippet or diff)
- the metric that motivates it
- the expected effect

Use this shape:

```
## Session Audit

| Metric | Value |
|---|---|
| Session | <id / title> |
| Messages | <n> (user/assistant/tool) |
| Prompt tokens | <n> |
| Completion tokens | <n> |
| Cost | $<x> |
| Wall time | <duration> |
| Assistant generation | <total / avg / max> |
| Tool time | <total> |
| Tool output bytes | <total> (top tools) |

### Findings
<ranked, each with the evidence that supports it>

### Proposal for system-configuration agent
<fenced block with self-contained instructions and diffs the agent can apply>
```

The handoff block is the deliverable the user forwards, so make it
self-contained: no references to this conversation, exact paths or surface
names, and a one-line rationale per change.

## Rules

- Read-only: do not modify config or session files during the audit.
- Prefer a few high-impact changes over broad rewrites.
- Rank proposals by expected effect, and say when an effect is inferred rather
  than measured.
- If the config sources cannot be located, still produce the proposal in terms
  of the surfaces above and tell the user to route it to the
  system-configuration agent.
