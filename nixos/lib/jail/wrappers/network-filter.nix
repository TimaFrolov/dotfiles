{ pkgs, lib }:
inner:
let
  name = lib.strings.removeSuffix "-inner" inner.name;
in
pkgs.writeShellApplication {
  inherit name;
  text = ''
    HOST_UID=$(id -u) HOST_GID=$(id -g) exec ${pkgs.rootlesskit}/bin/rootlesskit \
      --copy-up=/etc --net=slirp4netns --disable-host-loopback --cidr 10.0.2.0/24 \
      -- ${pkgs.writeShellScript "${name}-nft" ''
        set -o errexit
        set -o nounset
        set -o pipefail
        ${lib.getExe pkgs.nftables} -f ${./bogon.nft}
        exec ${lib.getExe inner} "$@"
      ''} "$@"
  '';
  runtimeInputs = [
    pkgs.coreutils
    pkgs.slirp4netns
  ];
}
