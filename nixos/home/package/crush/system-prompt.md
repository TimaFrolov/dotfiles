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
