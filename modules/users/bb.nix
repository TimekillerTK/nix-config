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
      in {
        users.users.bb.extraGroups = ["networkmanager"];

        # Profile picture (Plasma login manager + lock screen). Force-copy the
        # image into accounts-daemon's icon dir on every rebuild so changing
        # bb.jpg + `nixos-rebuild` updates the avatar.
        system.activationScripts.bb-avatar.text = ''
          ${pkgs.coreutils}/bin/install -Dm0644 ${./bb.jpg} /var/lib/AccountsService/icons/bb
          if [ ! -f /var/lib/AccountsService/users/bb ]; then
            ${pkgs.coreutils}/bin/mkdir -p /var/lib/AccountsService/users
            printf '[User]\nIcon=/var/lib/AccountsService/icons/bb\n' > /var/lib/AccountsService/users/bb
            ${pkgs.coreutils}/bin/chmod 0600 /var/lib/AccountsService/users/bb
          fi
        '';

        # ES-DE's Steam importer only sees .desktop shortcuts, not the library,
        # so regenerate bb's shortcuts from bb's /data/bb library. Run
        # once at boot and again whenever /data/bb/steamapps changes.
        systemd.services.steam-kiosk-shortcuts = {
          description = "Generate Steam .desktop shortcuts for the bb user";
          wantedBy = ["multi-user.target"];
          after = ["systemd-tmpfiles-setup.service"];
          serviceConfig = {
            Type = "oneshot";
            User = "bb"; # bb is in the `steam` group, so it can read /data/bb
            ExecStart = "${steamShortcuts}";
          };
        };

        systemd.paths.steam-kiosk-shortcuts = {
          wantedBy = ["multi-user.target"];
          pathConfig = {
            PathChanged = "/data/bb/steamapps"; # regenerate when games are added/removed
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

      homeManager.bb = {pkgs, ...}: {
        imports = [
          inputs.self.modules.homeManager.system-base
          inputs.plasma-manager6.homeModules.plasma-manager
        ];

        home.username = "bb";
        programs.plasma.enable = true;

        # NOTE: bb's Steam home (~/.local/share/Steam + ~/.steam/steam) is set
        # up by the `steam` factory (modules/features/steam.nix), which points it
        # at /data/bb so bb gets its own client + library, separate from tk/astra.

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
