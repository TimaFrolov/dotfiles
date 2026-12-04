{
  pkgs,
  ...
}:
{
  tima.dev.enable = true;

  security.lsm = [ "selinux" ];
  virtualisation.containers.enable = true;
  virtualisation.podman = {
    enable = true;
  };

  environment.systemPackages = with pkgs; [
    distrobox
    git-lfs
    vbindiff
    pwntools
    tokei
    gdb
    prettierd
    nixd
    bubblewrap
    nixfmt
    nvfetcher
    ast-grep
  ];

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
