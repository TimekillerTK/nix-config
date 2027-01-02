{inputs, ...}: {
  # Exposes information about the latest, running and booted NixOS generation
  # as prometheus metrics, through the textfile collector of the node exporter.
  # See prom-latest-generation.sh for the metrics which are written.
  #
  # NOTE: This is imported by prometheus-node-server and prometheus-node-desktop,
  # so there is no need to import it on its own.
  flake.modules.nixos.prom-latest-generation = {
    pkgs,
    lib,
    config,
    ...
  }: let
    textfileDir = "/var/lib/node-exporter-textfile";

    exporter = pkgs.writeShellApplication {
      name = "prom-latest-generation";
      runtimeInputs = [pkgs.coreutils pkgs.jq];
      text = builtins.readFile ./prom-latest-generation.sh;
    };

    # A clean checkout carries its full git SHA; a dirty checkout is prefixed
    # with "pending-" (matching the 7-char short SHA length used in dashboards)
    # while still keeping the full SHA after the prefix for future use.
    revision =
      if inputs.self.rev or null != null
      then inputs.self.rev
      else if inputs.self.dirtyRev or null != null
      then "pending-" + lib.removeSuffix "-dirty" inputs.self.dirtyRev
      else "unknown";
  in {
    services.prometheus.exporters.node = {
      enabledCollectors = ["textfile"];
      extraFlags = ["--collector.textfile.directory=${textfileDir}"];
    };

    # NOTE: Other modules writing to the textfile directory can change the owner
    # with the same attribute name, e.g. user = "someuser";
    systemd.tmpfiles.settings."10-node-exporter-textfile".${textfileDir}.d = {
      mode = lib.mkDefault "0755";
      user = lib.mkDefault "root";
      group = lib.mkDefault "root";
    };

    # Every generation carries information about the config it was built from,
    # which the exporter reads for the latest, running and booted generation.
    environment.etc."nixos-generation-info.json".text = builtins.toJSON {
      inherit revision;
      commit_timestamp = inputs.self.lastModified or null;
      nixpkgs_timestamp = inputs.nixpkgs.lastModified or null;
      nixos_version = config.system.nixos.version;
    };

    # Oneshot services without RemainAfterExit which are wanted by multi-user.target
    # are started again on every `nixos-rebuild switch`, the timer covers
    # `nixos-rebuild boot` where nothing is activated.
    systemd.services.prom-latest-generation = {
      description = "Export NixOS generation information for the node exporter";
      wantedBy = ["multi-user.target"];
      after = ["systemd-tmpfiles-setup.service"];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${lib.getExe exporter} ${textfileDir}/nixos_generation.prom";
      };
    };

    systemd.timers.prom-latest-generation = {
      description = "Update NixOS generation information every 5 minutes";
      wantedBy = ["timers.target"];
      timerConfig = {
        OnBootSec = "1min";
        OnUnitActiveSec = "5min";
      };
    };
  };
}
