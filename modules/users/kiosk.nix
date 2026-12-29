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
      }: let
        steamShortcuts = pkgs.writeShellScript "steam-kiosk-shortcuts" ''
          ${builtins.readFile ../../scripts/steam-kiosk-shortcuts.sh}
        '';
      in {
        users.users.kiosk.extraGroups = ["networkmanager"];

        # Shared group so tk and kiosk can both read/write everything in /data.
        users.groups.steam.members = ["tk" "kiosk"];

        # Pre-create kiosk's own Steam home on /data with setgid so its contents
        # inherit the steam group (consistent with the rest of /data).
        systemd.tmpfiles.rules = [
          "d /data/SteamUserKiosk 2775 kiosk steam -"
        ];

        # ES-DE's Steam importer only sees .desktop shortcuts, not the library,
        # so regenerate kiosk's shortcuts from the shared /data library. Run
        # once at boot and again whenever /data/steamapps changes.
        systemd.services.steam-kiosk-shortcuts = {
          description = "Generate Steam .desktop shortcuts for the kiosk user";
          wantedBy = ["multi-user.target"];
          after = ["systemd-tmpfiles-setup.service"];
          serviceConfig = {
            Type = "oneshot";
            User = "kiosk"; # kiosk is in the `steam` group, so it can read /data
            ExecStart = "${steamShortcuts}";
          };
        };

        systemd.paths.steam-kiosk-shortcuts = {
          wantedBy = ["multi-user.target"];
          pathConfig = {
            PathChanged = "/data/steamapps"; # regenerate when games are added/removed
            Unit = "steam-kiosk-shortcuts.service";
          };
        };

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

        # # ES-DE declarative settings
        # home.file."ES-DE/settings/es_settings.xml".source = ../../dotfiles/es-de/es_settings.xml;

        home.packages = [
          pkgs.es-de
          pkgs.firefox
        ];

        # Launch ES-DE on login
        xdg.configFile."autostart/es-de.desktop".text = ''
          [Desktop Entry]
          Type=Application
          Name=ES-DE
          Exec=${pkgs.es-de}/bin/es-de --no-update-check
          Icon=es-de
          Terminal=false
        '';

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
