{
  inputs,
  self,
  lib,
  ...
}: {
  flake.modules = lib.mkMerge [
    (self.factory.user "kiosk" false)
    {
      nixos.kiosk = {
        pkgs,
        config,
        ...
      }: {
        users.users.kiosk.extraGroups = ["networkmanager"];

        # Log kiosk in via Plasma Login Manager without a password. Rule
        # matches only the kiosk user.
        security.pam.services.plasmalogin.rules.auth.kiosk = {
          enable = true;
          order = config.security.pam.services.plasmalogin.rules.auth.login.order - 50;
          control = "sufficient";
          modulePath = "${config.security.pam.package}/lib/security/pam_succeed_if.so";
          args = ["user" "=" "kiosk"];
        };
      };

      homeManager.kiosk = {pkgs, ...}: {
        imports = [
          inputs.self.modules.homeManager.system-base
        ];

        home.username = "kiosk";

        home.packages = [
          # Patched build (pkgs.local.plasma-bigscreen): pre-authorizes the
          # swap-session app ID so Bigscreen does not show the
          # "Remote Control Requested" portal dialog on every login.
          pkgs.local.plasma-bigscreen
        ];

        # Autostart Plasma Bigscreen on login, reusing the swap-session app
        # entry that upstream ships (Type=Application,
        # Exec=plasma-bigscreen-swap-session). It replaces plasmashell with the
        # Bigscreen shell in-place, so the kiosk user logs into the normal
        # plasma session and Bigscreen appears on top.
        xdg.configFile."autostart/plasma-bigscreen-swap-session.desktop".source = "${pkgs.local.plasma-bigscreen}/share/applications/plasma-bigscreen-swap-session.desktop";
      };
    }
  ];
}
