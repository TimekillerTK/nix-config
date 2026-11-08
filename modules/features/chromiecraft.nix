{
  # World of Warcraft 3.3.5a client for the ChromieCraft.
  #
  # To use:
  # - put the 3.3.5a client zip somewhere (your desktop or your NAS).
  # - in the imports statement of your host, add the following:
  #
  # (inputs.self.factory.chromiecraft {
  #   zip = "/path/to/ChromieCraft_3.3.5a.zip";
  #   installdir = "/path/to/whereyouwantit/folder";
  # })
  #
  # Then just run `chromiecraft` in cli or run the ChromieCraft desktop
  # entry.
  #
  # NOTE: The client deliberately does NOT live in /nix/store: WoW writes to its own
  # directory (WTF/, Interface/AddOns/, Cache/, Screenshots/) and the Wine
  # prefix must be writable as well.
  #
  # The client zip is only read once, on the first launch.
  config.flake.factory.chromiecraft = {
    zip,
    installdir,
  }: {
    pkgs,
    lib,
    ...
  }: let
    # Runs inside a private user+mount namespace (see `launch` below). It
    # overmounts /etc/hosts with the file given as $1, THEN starts the game.
    inner = pkgs.writeShellApplication {
      name = "chromiecraft-inner";
      runtimeInputs = [
        pkgs.unstable.wineWow64Packages.stagingFull
        pkgs.util-linux
      ];
      text = ''
        mount --bind "$1" /etc/hosts

        # nscd answers host lookups from outside this namespace using the real
        # /etc/hosts, bypassing the overmount above. Hide its socket so glibc
        # falls back to reading /etc/hosts directly (i.e. our overmount).
        if [ -d /run/nscd ]; then
          mount -t tmpfs tmpfs /run/nscd
        fi

        shift
        exec wine Wow.exe "$@"
      '';
    };

    launch = pkgs.writeShellApplication {
      name = "chromiecraft";
      runtimeInputs = [
        pkgs.unstable.wineWow64Packages.stagingFull
        pkgs.libarchive
        pkgs.local.wow-large-address-aware
        pkgs.util-linux
      ];
      text = ''
        zip=${zip}
        installdir=${installdir}
        gamedir=$installdir/ChromieCraft_3.3.5a

        wtf=$gamedir/WTF/Config.wtf

        export WINEPREFIX=$installdir/wineprefix
        export WINEDEBUG=-all

        if [ ! -f "$gamedir/Wow.exe" ]; then
          echo "ChromieCraft client not found, extracting $zip to $installdir"
          echo "This only happens once and can take a few minutes."
          mkdir -p "$installdir"
          bsdtar -xvf "$zip" -C "$installdir"

          # Enable Large Address Aware so the 32-bit client can use >2GB RAM.
          wow-large-address-aware "$gamedir/Wow.exe"
        fi

        # NOTE: WoW's default true-fullscreen mode is broken under Wine on Wayland
        # (renders into only part of the window); seed windowed defaults.
        if [ ! -f "$wtf" ]; then
          mkdir -p "$gamedir/WTF"
          printf 'SET gxWindow "1"\n' > "$wtf"
        fi

        cd "$gamedir"

        # ===================== Hang on quit fix ==============================
        # The 3.3.5a client contacts these long-dead Blizzard services on quit;
        # their IPs drop SYNs without sending RST, so the sockets sit in
        # SYN-SENT and the client hangs on exit.
        #
        # Overmount /etc/hosts in a private mount namespace so ONLY this client
        # resolves the domains to 127.0.0.1 (instant connection refused) —
        # system-wide DNS resolution is unaffected.
        hosts=$(mktemp)
        trap 'rm -f "$hosts"' EXIT
        cat /etc/hosts > "$hosts"
        printf '127.0.0.1\tlauncher.worldofwarcraft.com us.scan.worldofwarcraft.com\n' >> "$hosts"

        unshare --user --map-root-user --mount ${lib.getExe inner} "$hosts" "$@"
        # =====================================================================
      '';
    };
  in {
    environment.systemPackages = [
      pkgs.unstable.wineWow64Packages.stagingFull
      pkgs.unstable.winetricks
      pkgs.local.wow-large-address-aware
      launch
      (pkgs.makeDesktopItem {
        name = "chromiecraft";
        desktopName = "ChromieCraft (WoW 3.3.5a)";
        comment = "World of Warcraft 3.3.5a client for ChromieCraft";
        exec = "${launch}/bin/chromiecraft";
        icon = "${./chromiecraft.png}";
        categories = ["Game"];
      })
    ];
  };
}
