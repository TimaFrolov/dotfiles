{
  inputs,
  pkgs,
  lib,
  config,
  osConfig,
  mylib,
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
  crush-sandbox = mylib.jail pkgs "crush" crush-devshell (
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
  );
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
            pricing = {
              input = 0.0387;
              output = 0.4;
              cache_hit = 0.0089;
            };
          }
        ];
      };

      options = {
        disable_provider_auto_update = true;
        auto_lsp = true;
        tui.active_theme = "catppuccin-${config.catppuccin.flavor}";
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

    skills = import ./skills pkgs;
  };

  xdg.configFile."crush/CRUSH.md".source = ./system-prompt.md;
  xdg.configFile."crush/themes" = {
    source = "${pkgs.nv-sources.catppuccin-crush.src}/themes";
    recursive = true;
  };
}
