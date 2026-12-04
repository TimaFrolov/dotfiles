{
  buildGo126Module,
  src,
  version,
}:
buildGo126Module {
  pname = "pterodactyl-wings";
  inherit src version;
  vendorHash = "sha256-98hvLcpcsZqC0DQ8JQ+xQ/OmvQ2fvO7neSBf3NHLlZw=";

  meta.mainProgram = "wings";
}
