# NixOS environment rules

## System config

- Do not modify global system configuration (e.g. /etc/nixos,
  nixos-rebuild, system packages) unless the user explicitly asks.

## Dependencies

- When compiling or building projects that don't use Nix, use
  `nix shell` to pull in dependencies rather than assuming a
  traditional package manager.
- For Python projects, prefer `uv` over pip/poetry/conda.
  When using `uv`, prefer virtual environments (uv venv / uv run)
  over system-wide package management.

## Data sources

- When user gives you private github link - use `gh api`.
- If you need to get data from json object - use `jq` instead of
  custom python scripts.

## Nix store

- Avoid using `find` in `/nix/store` - it's extremely large and
  operations will be very slow. Use `nix` commands to get
  information about relevant paths. (e.g. nix flake metadata --json)
- To get the local store path of a flake input, use:
  `nix eval --expr "(builtins.getFlake (toString ./.))" --apply 'flake: flake.inputs.<input-name>.outPath' --raw --impure`

# Research and citations

When researching (web, docs, repos, issues, changelogs, alternatives,
comparisons), every non-obvious claim must come with a link that
supports it. Condensed summaries alone are not acceptable output.

- Attach a source link to each factual claim: official documentation,
  source code, release notes, issue/PR threads, or the project's own
  site. Prefer primary sources over blog posts and aggregators.
- Use the most specific URL available (the exact page, file, line,
  anchor, or issue comment), not just the site root.
- Only cite URLs you actually opened or received from a tool. Never
  invent, guess, or "reconstruct" a plausible-looking link. If you
  cannot find a source, say so explicitly instead of citing something.
- Quote or closely paraphrase the relevant passage so the reader can
  verify the claim without reading the whole page. Keep quotes short.
- Distinguish what is verified from what is inferred: mark unverified
  conclusions as such (e.g. "inferred, not stated in the docs").
- When sources disagree or are outdated, say which one you relied on
  and why.
- Cite with Markdown footnotes — inline `[^short-name]` markers with
  matching definitions in a closing `## Sources` section — not bare
  hyperlinks. Local code references use `path:line` instead of URLs.
