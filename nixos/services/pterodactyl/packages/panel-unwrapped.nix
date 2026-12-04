{
  stdenvNoCC,
  php83,
  src,
  callPackage,
  version,
}:
let
  panel-assets = callPackage ./panel-assets.nix { inherit version src; };
  php = php83.withExtensions (e: e.enabled);
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "pterodactyl-panel";
  inherit version src;

  buildInputs = [ php ];

  nativeBuildInputs = [
    php.packages.composer
    php.composerHooks2.composerInstallHook
  ];

  composerVendor = php.mkComposerVendor {
    inherit (finalAttrs) pname src version;
    composerStrictValidation = true;
    vendorHash = "sha256-QkAJSaOgBfBoMfoQyjY5tc4Q8z/P1b+qEimWygNLhFk=";
  };

  doCheck = false;

  postInstall = ''
    # The composer install hook staged the app under $out/share/php.
    chmod -R u+w "$out"
    cp -a "$out"/share/php/pterodactyl-panel/. "$out"/
    rm -rf "$out"/share

    # Overlay the frontend assets built by the separate derivation.
    cp -a ${panel-assets}/public/assets/. "$out"/public/assets/

    # Keep build-time/dummy files out of the final package.
    rm -rf "$out"/node_modules "$out"/storage "$out"/bootstrap/cache
  '';

  passthru = {
    inherit php;
    panel-assets = panel-assets;
  };

  meta.mainProgram = "artisan";
})
