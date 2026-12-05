{
  ...
}:
{
  # Known CVEs are not relevant since they require access to XMPP MUC.
  # Since it's intended that there are never two calls running at the same time,
  # access to MUC already equals access to call content.
  nixpkgs.config.permittedInsecurePackages = [ "jitsi-meet-1.0.9365" ];
  services.jitsi-meet = {
    enable = true;
    nginx.enable = true;
    hostName = "talk.timafrolov.me";

    secureDomain.enable = true;

    prosody = {
      enable = true;
      lockdown = true;
    };
  };
  services.jitsi-videobridge.openFirewall = true;
}
