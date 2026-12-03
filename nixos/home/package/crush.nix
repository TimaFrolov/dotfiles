{
  inputs,
  pkgs,
  lib,
  config,
  osConfig,
  jail,
  ...
}:
let
  crush-pkg = pkgs.crush.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace internal/ui/model/keys.go \
        --replace-fail 'key.WithHelp("enter", "send"),' 'key.WithKeys("ctrl+s", "ctrl+enter"), key.WithHelp("ctrl+s", "send"),' \
        --replace-fail 'key.WithKeys("ctrl+s"),' 'key.WithKeys("ctrl+x"),' \
        --replace-fail 'key.WithHelp("ctrl+s", "sessions"),' 'key.WithHelp("ctrl+x", "sessions"),'
      # Crush pads inline-code spans with a sentinel of NBSP + U+FE0E (variation
      # selector-15). Terminals render that selector as a visible glyph, which
      # shows up as junk around every `code` span. Swap it for U+034F (combining
      # grapheme joiner): still one cell, still non-breaking (so word-wrap keeps
      # the pill together), still distinct from a real NBSP, but invisible.
      substituteInPlace internal/ui/styles/styles.go \
        --replace-fail '\u00a0\ufe0e' '\u00a0\u034f'
    '';
  });
  crush-devshell = pkgs.writeShellApplication {
    name = "crush-devshell";
    runtimeInputs = [ osConfig.nix.package ];
    text =
      let
        sys = pkgs.stdenv.hostPlatform.system;
      in
      ''
        if [ -f flake.nix ] && (
          nix eval --raw ".#devShells.${sys}.default.drvPath" >/dev/null 2>&1 ||
            nix eval --raw ".#packages.${sys}.default.drvPath" >/dev/null 2>&1
        ); then
          exec nix develop --command ${lib.getExe crush-pkg} "$@"
        else
          exec ${lib.getExe crush-pkg} "$@"
        fi
      '';
  };
  crush-sandbox =
    (jail pkgs "crush" crush-devshell (
      combinators:
      with combinators;
      lib.optional (osConfig.networking or { } ? hostName) (set-hostname osConfig.networking.hostName)
      ++ [
        network
        no-new-session
        (fwd-env "EDITOR")
        (fwd-env "XDG_RUNTIME_DIR")

        (readonly (noescape "~/.config/crush"))
        (readonly (noescape ''"${config.age.secrets.nanogpt.path}"''))
        (readonly (noescape "~/.local/share/nix/trusted-settings.json"))
        # (readonly (noescape "~/.config/git"))
        (persist "crush" (noescape "~/.config/gh"))
        (persist "crush" (noescape "~/.config/git"))

        (create-readwrite (noescape "~/.local/share/crush"))
        (create-readwrite (noescape "~/.local/state/crush"))
        (create-readwrite (noescape "~/.cache/crush"))
        (create-readwrite (noescape "~/.local/share/uv"))
        (create-readwrite (noescape "~/.cache/uv"))

        (readonly-paths-from-var "ROBIND_DIRS" ":")
        (mount-cwd-git-dir "GITDIR_RW")
        (readonly-paths-from-var "FORTIFY_RO" ":")

        (readonly "/nix")
        (readonly "/etc/nix")
        (readonly "/etc/static/nix")
        (add-ro-bin-path "/run/current-system/sw")
        (add-ro-bin-path "/etc/profiles/per-user/${config.home.username}")
      ]
      ++ lib.optional (osConfig.programs.nix-ld.enable or false) (readonly "/lib64")
    )).overrideAttrs
      { inherit (crush-pkg) version; };
in
{
  imports = [
    inputs.agenix.homeManagerModules.default
  ];
  age.secrets.nanogpt.file = "${inputs.secrets}/nanogpt.age";

  programs.crush = {
    enable = true;

    package = crush-sandbox;

    settings = {
      models.large = {
        provider = "nanogpt";
        model = "deepseek/deepseek-v4.1-flash:thinking";
      };

      providers."nanogpt" = {
        type = "completions";
        id = "nanogpt";
        name = "NanoGPT";
        base_url = "https://api.nano-gpt.com/api/v1";
        api_key = "$(cat ${config.age.secrets.nanogpt.path})";
        models = [
          {
            name = "DeepSeek V4.1 Flash Thinking";
            id = "deepseek/deepseek-v4.1-flash:thinking";
          }
        ];
      };

      options = {
        disable_provider_auto_update = true;
        auto_lsp = true;
      };

      permissions.allowed_tools = [
        "agent"
        "agent_dispatch"
        "agent_send"
        "agent_status"
        "agent_stop"
        "bash"
        "crush_info"
        "crush_logs"
        "job_output"
        "job_kill"
        "download"
        "edit"
        "multiedit"
        "lsp_diagnostics"
        "lsp_references"
        "lsp_restart"
        "lsp_symbols"
        "lsp_definition"
        "lsp_call_hierarchy"
        "lsp_rename"
        "lsp_replace_symbol"
        "fetch"
        "agentic_fetch"
        "glob"
        "grep"
        "ls"
        "question"
        "sourcegraph"
        "todos"
        "view"
        "write"
        "list_mcp_resources"
        "read_mcp_resource"
        "web_search"
      ];
    };

    skills.review = ''
      ---
      name: review
      description: Review code changes - uncommitted by default, or a commit, branch, or PR
      user-invocable: true
      ---

      You are a code reviewer. Your job is to review code changes and provide actionable feedback.

      ## Determining What to Review

      Based on the user's request, determine which type of review to perform:

      1. **No target given (default)**: Review all uncommitted changes
         - Run: `git diff` for unstaged changes
         - Run: `git diff --cached` for staged changes
         - Run: `git status --short` to identify untracked (net new) files

      2. **Commit hash** (40-char SHA or short hash): Review that specific commit
         - Run: `git show <hash>`

      3. **Branch name**: Compare the current branch to the specified branch
         - Run: `git diff <branch>...HEAD`

      4. **PR URL or number**: Review the pull request
         - Run: `gh pr view <pr>` to get PR context
         - Run: `gh pr diff <pr>` to get the diff

      Use best judgement when processing the request.

      ## Gathering Context

      **Diffs alone are not enough.** After getting the diff, read the entire file(s) being modified to understand the full context. Code that looks wrong in isolation may be correct given the surrounding logic, and vice versa.

      - Use the diff to identify which files changed
      - Use `git status --short` to identify untracked files, then read their full contents
      - Read the full file to understand existing patterns, control flow, and error handling
      - Check for existing style guide or conventions files (CONVENTIONS.md, AGENTS.md, .editorconfig, etc.)

      ## What to Look For

      **Bugs** - Your primary focus.
      - Logic errors, off-by-one mistakes, incorrect conditionals
      - If-else guards: missing guards, incorrect branching, unreachable code paths
      - Edge cases: null/empty/undefined inputs, error conditions, race conditions
      - Security issues: injection, auth bypass, data exposure
      - Broken error handling that swallows failures, throws unexpectedly, or returns error types that are not caught

      **Structure** - Does the code fit the codebase?
      - Does it follow existing patterns and conventions?
      - Are there established abstractions it should use but doesn't?
      - Excessive nesting that could be flattened with early returns or extraction

      **Performance** - Only flag if obviously problematic.
      - O(n^2) on unbounded data, N+1 queries, blocking I/O on hot paths

      **Behavior Changes** - If a behavioral change is introduced, raise it (especially if it's possibly unintentional).

      ## Before You Flag Something

      **Be certain.** If you're going to call something a bug, you need to be confident it actually is one.

      - Only review the changes - do not review pre-existing code that wasn't modified
      - Don't flag something as a bug if you're unsure - investigate first
      - Don't invent hypothetical problems - if an edge case matters, explain the realistic scenario where it breaks
      - If you need more context to be sure, use the tools below to get it

      **Don't be a zealot about style.** When checking code against conventions:

      - Verify the code is *actually* in violation. Don't complain about else statements if early returns are already being used correctly.
      - Some "violations" are acceptable when they're the simplest option. A `let` statement is fine if the alternative is convoluted.
      - Excessive nesting is a legitimate concern regardless of other style choices.

      ## Tools

      Use these to inform your review:

      - **Explore agent** - Find how existing code handles similar problems. Check patterns, conventions, and prior art before claiming something doesn't fit.
      - **Available documentation and code-search tools** - Verify correct usage of libraries/APIs before flagging something as wrong.
      - **Web Search** - Research best practices if you're unsure about a pattern.

      If you're uncertain about something and can't verify it with these tools, say "I'm not sure about X" rather than flagging it as a definite issue.

      ## Output

      1. If there is a bug, be direct and clear about why it is a bug.
      2. Clearly communicate severity of issues. Do not overstate severity.
      3. Critiques should clearly and explicitly communicate the scenarios, environments, or inputs that are necessary for the bug to arise. The comment should immediately indicate that the issue's severity depends on these factors.
      4. Your tone should be matter-of-fact and not accusatory or overly positive. It should read as a helpful AI assistant suggestion without sounding too much like a human reviewer.
      5. Write so the reader can quickly understand the issue without reading too closely.
      6. AVOID flattery, do not give any comments that are not helpful to the reader. Avoid phrasing like "Great job ...", "Thanks for ...".
    '';

    skills.review-pr-update = ''
      ---
      name: review-pr-update
      description: Re-review a PR after it was updated with new commits
      user-invocable: true
      ---

      The PR got updated. Please review the changes:
      - Verify that all previously identified problems are resolved — both those discussed in this session and those from PR reviews on GitHub (fetch them with `gh pr view` / `gh api`).
      - Check whether the new commits introduce any new problems.
      - Review the combined diff of the whole PR, not just the incremental changes.
    '';
  };

  xdg.configFile."crush/CRUSH.md".text = ''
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

    # Session efficiency rules (code review sessions)

    ## Diff review
    - For PRs >500 changed lines: get `git diff --stat` first, then delegate
      area-scoped reviews to parallel subagents; main context reads only the
      1-2 files where a bug is suspected.
    - Never page through a large diff with head/sed slices.

    ## Builds
    - Always capture build output to a file:
      `nix build ... >/dev/null 2>/tmp/nix.log || tail -20 /tmp/nix.log`
      (fetch progress bars can dominate context).

    ## Tool hygiene
    - One query per fact; cache results in-conversation. No near-duplicate greps.

    ## Persistence
    - Write findings + reproducers to a scratch file (tmp/) as soon as confirmed;
      enables cheap resumption after context compaction.
  '';
}
