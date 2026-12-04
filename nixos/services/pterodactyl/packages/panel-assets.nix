{
  stdenvNoCC,
  nodejs_22,
  yarn,
  yarnConfigHook,
  yarnBuildHook,
  fetchYarnDeps,
  writableTmpDirAsHomeHook,
  src,
  version,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "pterodactyl-panel-assets";
  inherit version src;

  yarnOfflineCache = fetchYarnDeps {
    yarnLock = finalAttrs.src + "/yarn.lock";
    hash = "sha256-OvoTRw66wi3zLeWUpWGHIbYFYqSYrlEOEUYJ1Hg0ApM=";
  };

  nativeBuildInputs = [
    nodejs_22
    yarn
    writableTmpDirAsHomeHook
    yarnConfigHook
    yarnBuildHook
  ];

  yarnBuildScript = "build:production";

  installPhase = ''
    runHook preInstall
    mkdir -p $out/public/assets
    cp -r public/assets/* $out/public/assets/
    runHook postInstall
  '';
})
