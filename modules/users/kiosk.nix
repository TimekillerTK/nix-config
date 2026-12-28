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
          # Patched build (pkgs.local.plasma-bigscreen): pre-authorizes the
          # swap-session app ID so Bigscreen does not show the
          # "Remote Control Requested" portal dialog on every login.
          pkgs.local.plasma-bigscreen

          # FIXME: testing,remove later
          pkgs.firefox
        ];

        # FIXME: These xdg.configFiles should probably be managed by plasma-manager
        #
        # Autostart Plasma Bigscreen on login, reusing the swap-session app
        # entry that upstream ships (Type=Application,
        # Exec=plasma-bigscreen-swap-session). It replaces plasmashell with the
        # Bigscreen shell in-place, so the kiosk user logs into the normal
        # plasma session and Bigscreen appears on top.
        xdg.configFile."autostart/plasma-bigscreen-swap-session.desktop".source = "${pkgs.local.plasma-bigscreen}/share/applications/plasma-bigscreen-swap-session.desktop";

        # Run Steam in the background on login
        xdg.configFile."autostart/steam-silent.desktop".text = ''
          [Desktop Entry]
          Type=Application
          Name=Steam
          Exec=${pkgs.steam}/bin/steam -silent
          Icon=steam
          Terminal=false
        '';

        # Pinned favorites shown in the top "Favorites" row of the Bigscreen
        # home screen (~/.config/bigscreen-favs). `storageId` is the field used
        # to launch the app -> name/icon are display-only.
        xdg.configFile."bigscreen-favs".text = ''
          [Favs][0]
          storageId=firefox.desktop
          name=Firefox
          icon=firefox
          comment=Web Browser
        '';

        # Apps hidden from the Bigscreen launcher (~/.config/applications-blocklistrc),
        # as a comma-separated list of desktop entry names.
        xdg.configFile."applications-blocklistrc".text = ''
          [Applications]
        '';

        # Disable the "Games" section on home screen, lock homescreen against user
        # edits
        programs.plasma.configFile."plasma-org.kde.plasma.bigscreen-appletsrc" = {
          "Containments/1" = {
            plugin.value = "org.kde.bigscreen.homescreen";
            lastScreen.value = 0;
            immutability.value = 1;
          };
          "Containments/1/General" = {
            showRecent.value = true;
            showApplications.value = true;
            showGames.value = false;
          };
          "Containments/2" = {
            plugin.value = "org.kde.bigscreen.homescreen";
            lastScreen.value = 1;
            immutability.value = 1;
          };
          "Containments/2/General" = {
            showRecent.value = true;
            showApplications.value = true;
            showGames.value = false;
          };
        };
      };
    }
  ];
}
