{inputs, ...}: {
  flake.nixosConfigurations = inputs.self.lib.mkNixos "x86_64-linux" "anya";

  flake.modules.nixos.anya = {
    pkgs,
    config,
    ...
  }: {
    imports = [
      # Filesystems on this host are defined with disko
      inputs.disko.nixosModules.default
      ./_disko.nix

      inputs.self.modules.nixos.system-desktop
      (inputs.self.factory.chromiecraft {
        zip = "/home/tk/Downloads/ChromieCraft_3.3.5a.zip";
        installdir = "/data/chromiecraft";
      })
      inputs.self.modules.nixos.minecraft-server
      inputs.self.modules.nixos.nix-build-machine-settings

      # inputs.self.modules.nixos.tailscale-client
      (inputs.self.factory.home-assistant-remote {
        bunny_user = "tk";
      })
      (inputs.self.factory.mount-cifs {
        shareName = "mediasnek3";
        shareLocalPath = "mediasnek";
        shareUsers = ["tk"];
        shareSecret = "tk";
      })
      (inputs.self.factory.mount-cifs {
        shareName = "important";
        shareLocalPath = "important";
        shareUsers = ["tk"];
        shareSecret = "tk";
      })
      (inputs.self.factory.android-adb {
        username = "tk";
      })

      inputs.self.modules.nixos.home-manager

      (inputs.self.factory.steam {
        users = ["tk" "bb"];
      })

      inputs.self.modules.nixos.tk
      inputs.self.modules.nixos.bb
    ];

    # NOTE: Temporarily disabled for testing
    # # Pin linux-firmware to 20260622: the 20260810 bump ships a broken amdgpu
    # # VCN (video-decode) firmware for this Navi 22 GPU, causing color banding
    # # artifacts in hardware-decoded video (e.g. YouTube in Firefox/Brave).
    # nixpkgs.overlays = [
    #   (final: prev: {
    #     linux-firmware = prev.linux-firmware.overrideAttrs (old: {
    #       version = "20260622";
    #       src = prev.fetchFromGitLab {
    #         owner = "kernel-firmware";
    #         repo = "linux-firmware";
    #         tag = "20260622";
    #         hash = "sha256-nSoJhgI4hAxtNmnj5M6ticzuBSt9uNAYcmc1VR/yXxE=";
    #       };
    #     });
    #   })
    # ];

    home-manager.users.tk = {
      imports = [
        inputs.self.modules.homeManager.plasma-manager
        inputs.self.modules.homeManager.system-desktop
        inputs.self.modules.homeManager.dev-packages
      ];
      # Normal home-manager config stuff goes here
      # Custom packages for this user
      home.packages = with pkgs; [
        # Custom
        local.renamer

        # CLI Tools
        (unstable.fastfetch.override {zfsSupport = true;}) # System info tool (zpool module)

        # Desktop Applications
        unstable.element-desktop # Matrix client
        unstable.makemkv # DVD Ripper
        handbrake # Media Transcoder
        unstable.drawio # Diagram-creating software

        # Games
        unstable.xivlauncher # FFXIV Launcher
        prismlauncher # FOSS Minecraft launcher
        unstable.openrct2 # RollerCoaster Tycoon 2
        openttd # Transport Tycoon Deluxe
        unstable.vintagestory # Vintage Story
        devilutionx # Diablo I & Hellfire (best version)
        # FIXME: syncthingtray 2.1.7's test suite is incompatible with Qt 6.12
        # (the "wrong API key" test expects `nobody:supersecret@` in the HTTP
        # error string, but Qt now redacts the password), causing the build to
        # fail in the check phase. Disable tests until upstream fixes it.
        (syncthingtray.overrideAttrs (old: {doCheck = false;}))

        # Testing
        sl
      ];

      # Use flameshot for the Ctrl+Alt+$ screenshot shortcut (anya only)
      programs.plasma.shortcuts."org.kde.spectacle.desktop"."RectangularRegionScreenShot" = [];
      programs.plasma.hotkeys.commands."flameshot" = {
        name = "Take Screenshot with Flameshot";
        key = "Ctrl+Alt+$";
        command = "${pkgs.unstable.flameshot}/bin/flameshot gui";
      };

      # Syncthing (personal cloud)
      services.syncthing = {
        enable = true;
      };
      home.file = {
        # VS Code Settings files as symlinks
        ".config/Code/User/keybindings.json".source = ../../../dotfiles/vscode/keybindings.json;
        ".config/Code/User/settings.json".source = ../../../dotfiles/vscode/settings.json;

        # Fastfetch config as a symlink
        ".config/fastfetch/config.jsonc".source = ../../../dotfiles/fastfetch/config.jsonc;
      };
    };

    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;
    boot.loader.efi.efiSysMountPoint = "/boot";

    # Install Logseq
    services.flatpak.packages = [
      # Temporarily installed due to
      # https://github.com/logseq/logseq/issues/10851
      "com.logseq.Logseq"
    ];

    # Preserve the existing Sunshine settings now that Nix owns its config.
    services.sunshine.settings = {
      encoder = "vaapi";
      nvenc_twopass = "full_res";
      output_name = "0";
    };

    # Hostname
    networking.hostName = "anya";

    # Enable QMK support (Keychron)
    hardware.keyboard.qmk.enable = true;
    hardware.keyboard.qmk.keychronSupport = true;

    # Docker
    virtualisation.docker.enable = true;
    users.users.tk.extraGroups = ["docker"];

    # TODO: This is for GDM Login Screen settings, should probably be adapted to the KDE plasma
    # module (and Gnome module) as its very specific to those configs.
    systemd.tmpfiles.rules = let
      monitorsXmlContent = builtins.readFile ./anya-monitors.xml;
      monitorsConfig = pkgs.writeText "gdm_monitors.xml" monitorsXmlContent;
    in [
      "L+ /run/gdm/.config/monitors.xml - - - - ${monitorsConfig}"
    ];

    # System Packages
    environment.systemPackages = [
      pkgs.kdePackages.kdialog # pops up dialogs
      pkgs.kdePackages.wallpaper-engine-plugin
      pkgs.pingtunnel
    ];

    # Generated with head -c4 /dev/urandom | od -A none -t x4
    networking.hostId = "7d650d06"; # required for ZFS!
  };

  # Adding this host to the prometheus targets for the grafana host
  flake.modules.nixos.grafana = {
    prometheusTargets = {
      zfs = [
        "anya.cyn.internal:9134"
      ];
      node_systemd = [
        "anya.cyn.internal:9000"
      ];
    };
  };
}
