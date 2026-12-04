{
  stdenvNoCC,
  src,
  version,
  callPackage,
  dataDir ? "/var/www/pterodactyl",
}:
let
  panel-unwrapped = callPackage ./panel-unwrapped.nix { inherit src version; };
in
stdenvNoCC.mkDerivation {
  pname = "pterodactyl-panel";
  inherit version;

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    # Copy the unwrapped panel so changing `dataDir` never invalidates it.
    # Reflinks are used when the filesystem supports them, otherwise a plain
    # copy is made (hardlinks are not possible across the build sandbox).
    cp -a --reflink=auto ${panel-unwrapped}/. "$out"/
    chmod u+w "$out" "$out"/bootstrap

    # Runtime state lives in <dataDir>; symlink so Laravel can write.
    ln -s ${dataDir}/storage "$out"/storage
    ln -s ${dataDir}/cache "$out"/bootstrap/cache

    runHook postInstall
  '';

  passthru = {
    inherit (panel-unwrapped) php;
    inherit dataDir;
  };

  meta.mainProgram = "artisan";
}
