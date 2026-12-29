{
  inputs,
  self,
  lib,
  ...
}: {
  flake.modules = lib.mkMerge [
    (self.factory.user "bb" false)
    {
      nixos.bb = {
        pkgs,
        config,
        ...
      }: let
        steamShortcuts = pkgs.writeShellScript "steam-kiosk-shortcuts" ''
          ${builtins.readFile ../../scripts/steam-kiosk-shortcuts.sh}
        '';

        # AccountsService record pointing at bb's profile picture.
        accountsUserFile = pkgs.writeText "bb-accountsservice-user" ''
          [User]
          Icon=/var/lib/AccountsService/icons/bb
        '';
      in {
        users.users.bb.extraGroups = ["networkmanager"];

        # bb needs the shared `steam` group to read/write the shared library in /data.
        users.groups.steam.members = ["bb"];

        # Pre-create bb's own Steam home on /data with setgid so its contents
        # inherit the steam group (consistent with the rest of /data).
        systemd.tmpfiles.rules = [
          "d /data/SteamUserBB 2775 bb steam -"

          # Profile picture (Plasma login manager + lock screen)
          "d /var/lib/AccountsService 0775 root root -"
          "d /var/lib/AccountsService/icons 0775 root root -"
          "d /var/lib/AccountsService/users 0775 root root -"
          "L+ /var/lib/AccountsService/icons/bb - - - - ${./bb.jpg}"
          "L+ /var/lib/AccountsService/users/bb - - - - ${accountsUserFile}"
        ];

        # ES-DE's Steam importer only sees .desktop shortcuts, not the library,
        # so regenerate bb's shortcuts from the shared /data library. Run
        # once at boot and again whenever /data/steamapps changes.
        systemd.services.steam-kiosk-shortcuts = {
          description = "Generate Steam .desktop shortcuts for the bb user";
          wantedBy = ["multi-user.target"];
          after = ["systemd-tmpfiles-setup.service"];
          serviceConfig = {
            Type = "oneshot";
            User = "bb"; # bb is in the `steam` group, so it can read /data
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

        # Log bb in via Plasma Login Manager without a password. Rule
        # matches only the bb user.
        security.pam.services.plasmalogin.rules.auth.bb = {
          enable = true;
          order = config.security.pam.services.plasmalogin.rules.auth.login.order - 50;
          control = "sufficient";
          modulePath = "${config.security.pam.package}/lib/security/pam_succeed_if.so";
          args = ["user" "=" "bb"];
        };
      };

      homeManager.bb = {
        pkgs,
        config,
        ...
      }: {
        imports = [
          inputs.self.modules.homeManager.system-base
          inputs.plasma-manager6.homeModules.plasma-manager
        ];

        home.username = "bb";
        programs.plasma.enable = true;

        # NOTE: bb gets its OWN Steam home on /data (config, logs, CEF profile).
        # DO NOT reuse tk's `/data/SteamUserTK`: Chromium/CEF stores its
        # "Preferences"/"Local State"/"BrowserMetrics" as 0600/0700 files owned
        # by whichever uid launched Steam, so a second uid sharing the same home
        # gets "preferences" permission errors.
        #
        # To share the game library, set `/data` --manually-- as the primary game
        # library to share game data
        home.file.".local/share/Steam".source = config.lib.file.mkOutOfStoreSymlink "/data/SteamUserBB";
        home.file.".steam/steam".source = config.lib.file.mkOutOfStoreSymlink "/data/SteamUserBB";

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
