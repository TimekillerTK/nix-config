{
  # Convenient factory for giving each of a set of users their own Steam home
  # under /data, instead of a shared /data/steamapps library.
  #
  # For each listed user this:
  #   - pre-creates /data/<user> (mode 0750, owned by the user, group `steam`)
  #     via systemd-tmpfiles;
  #   - adds the user to the `steam` group;
  #   - symlinks ~/.local/share/Steam and ~/.steam/steam to /data/<user>, so
  #     Steam stores its config + game library there.
  config.flake.factory.steam = {users}: {lib, ...}: {
    users.groups.steam.members = users;

    systemd.tmpfiles.rules =
      map (user: "d /data/${user} 0750 ${user} steam -") users;

    home-manager.users = lib.genAttrs users (user: {config, ...}: {
      home.file.".local/share/Steam".source =
        config.lib.file.mkOutOfStoreSymlink "/data/${user}";
      home.file.".steam/steam".source =
        config.lib.file.mkOutOfStoreSymlink "/data/${user}";
    });
  };
}
