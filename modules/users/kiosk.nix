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

        # Shared group so tk and kiosk can both read/write everything in /data.
        users.groups.steam.members = ["tk" "kiosk"];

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

      homeManager.kiosk = {
        pkgs,
        config,
        ...
      }: {
        imports = [
          inputs.self.modules.homeManager.system-base
          inputs.plasma-manager6.homeModules.plasma-manager
        ];

        home.username = "kiosk";
        programs.plasma.enable = true;

        # Reuse tk's Steam entirely (same account, config, userdata, libraries)
        home.file.".local/share/Steam".source = config.lib.file.mkOutOfStoreSymlink "/data/SteamUserTK";
        home.file.".steam/steam".source = config.lib.file.mkOutOfStoreSymlink "/data/SteamUserTK";

        home.packages = [
        ];

        # Launch Steam into Big Picture Mode on login
        xdg.configFile."autostart/steam-bigpicture.desktop".text = ''
          [Desktop Entry]
          Type=Application
          Name=Steam Big Picture
          Exec=${pkgs.steam}/bin/steam -bigpicture
          Icon=steam
          Terminal=false
        '';
      };
    }
  ];
}
