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

        # Pre-create kiosk's own Steam home on /data with setgid so its contents
        # inherit the steam group (consistent with the rest of /data).
        systemd.tmpfiles.rules = [
          "d /data/SteamUserKiosk 2775 kiosk steam -"
        ];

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

        # NOTE: Kiosk gets its OWN Steam home on /data (config, logs, CEF profile).
        # DO NOT reuse tk's `/data/SteamUserTK`: Chromium/CEF stores its
        # "Preferences"/"Local State"/"BrowserMetrics" as 0600/0700 files owned
        # by whichever uid launched Steam, so a second uid sharing the same home
        # gets "preferences" permission errors.
        #
        # To share the game library, set `/data` --manually-- as the primary game
        # library to share game data
        home.file.".local/share/Steam".source = config.lib.file.mkOutOfStoreSymlink "/data/SteamUserKiosk";
        home.file.".steam/steam".source = config.lib.file.mkOutOfStoreSymlink "/data/SteamUserKiosk";

        # # ES-DE declarative settings (immutable symlink; see dotfiles/es-de/es_settings.xml)
        # home.file."ES-DE/settings/es_settings.xml".source = ../../dotfiles/es-de/es_settings.xml;

        home.packages = [
          pkgs.es-de
        ];

        # # Launch ES-DE on login
        # xdg.configFile."autostart/es-de.desktop".text = ''
        #   [Desktop Entry]
        #   Type=Application
        #   Name=ES-DE
        #   Exec=${pkgs.es-de}/bin/es-de --no-update-check
        #   Icon=es-de
        #   Terminal=false
        # '';

        # Run Steam in the background on login
        xdg.configFile."autostart/steam-silent.desktop".text = ''
          [Desktop Entry]
          Type=Application
          Name=Steam
          Exec=${pkgs.steam}/bin/steam -silent
          Icon=steam
          Terminal=false
        '';
      };
    }
  ];
}
