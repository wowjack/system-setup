# Checks run by `nix flake check` (which additionally evaluates nixosConfigurations).
{
  pkgs,
  self,
  installer,
  hmLib,
  diskoLib,
  diskoCli,
  sopsModule,
  homeManagerModule,
  # Every host's full system, evaluated against ./stub-hardware.nix: { <host> = nixosSystem; }.
  systems,
  # Stand-in hosts with no optional feature and with all of them (./feature-host.nix).
  featureSystems,
}:
let
  inherit (pkgs) lib;

  # The real hosts and the stand-ins.
  allSystems = systems // featureSystems;
  homeOf = system: system.config.home-manager.users.user;

  # One check named "<prefix>-<system name>" for each system where `enabled system`.
  # Each is built with that system's own packages.
  perSystem =
    prefix: enabled: mkCheck:
    lib.mapAttrs' (name: system: lib.nameValuePair "${prefix}-${name}" (mkCheck system)) (
      lib.filterAttrs (_: enabled) allSystems
    );
  withDesktop = system: system.config.local.desktop.enable;
  withHyprland = system: system.config.local.desktop.hyprland.enable;

  # A derivation that fails with `message` unless `ok`.
  assertCheck =
    name: ok: message:
    pkgs.runCommand name { } (
      if ok then
        "touch $out"
      else
        ''
          echo ${lib.escapeShellArg message} >&2
          exit 1
        ''
    );
in
# Evaluate each host's whole system (every module, assertion and package
# derivation) without building it. Catches option typos, type errors, and
# disallowed unfree packages before the host's real hardware-configuration.nix
# exists. Also instantiates disko's partitioning script for hosts/<host>/disko.nix,
# both through the NixOS module and exactly as the installer (installer/install.sh)
# builds it with the disko CLI, and checks that the installer accepts the layout
# (installer/layout.nix) and knows the partition labels disko really uses. And
# checks the hostname matches the directory name, which `nh os switch` relies
# on to pick the host's configuration.
lib.mapAttrs' (
  host: system:
  lib.nameValuePair "nixos-eval-${host}" (
    let
      inherit (system.config.system.build) toplevel diskoScript;
      diskoCliScript = diskoCli {
        inherit pkgs;
        mode = "format,mount";
        diskoFile = ../hosts/${host}/disko.nix;
        device = "/dev/disk/by-id/check";
      };
      inherit (system.config.networking) hostName;
      layout = import ../installer/layout.nix { file = ../hosts/${host}/disko.nix; };
      diskoLabels = lib.concatMap (
        disk: map (partition: partition.label) (lib.attrValues disk.content.partitions)
      ) (lib.attrValues system.config.disko.devices.disk);
    in
    assert lib.assertMsg (
      hostName == host
    ) "hosts/${host}: networking.hostName is \"${hostName}\", must be \"${host}\"";
    assert lib.assertMsg (layout.problems == [ ])
      "hosts/${host}/disko.nix is refused by the installer: ${lib.concatStringsSep "; " layout.problems}";
    assert lib.assertMsg (lib.sort lib.lessThan layout.labels == lib.sort lib.lessThan diskoLabels)
      "hosts/${host}/disko.nix: installer/layout.nix expects the labels ${toString layout.labels}, disko uses ${toString diskoLabels}";
    builtins.deepSeq [ toplevel.drvPath diskoScript.drvPath diskoCliScript.drvPath ] (
      pkgs.runCommand "nixos-eval-${host}" { } "touch $out"
    )
  )
) systems
# The same for the stand-in hosts (without disk layout or hostname: they have none).
// lib.mapAttrs' (
  name: system:
  lib.nameValuePair "nixos-eval-${name}" (
    builtins.deepSeq system.config.system.build.toplevel.drvPath (
      pkgs.runCommand "nixos-eval-${name}" { } "touch $out"
    )
  )
) featureSystems
# Every dconf key exists and has the type its GSettings schema expects.
// perSystem "dconf" withDesktop (
  system:
  import ./dconf.nix {
    inherit (system) pkgs;
    inherit hmLib;
    inherit ((homeOf system).dconf) settings;
  }
)
# The generated hyprland.lua loads without errors, in the system's Hyprland version.
// perSystem "hyprland-config" withHyprland (
  system:
  system.pkgs.runCommand "check-hyprland-config" { nativeBuildInputs = [ system.pkgs.hyprland ]; } ''
    export HOME="$TMPDIR" XDG_RUNTIME_DIR="$TMPDIR/runtime"
    mkdir -m 700 "$XDG_RUNTIME_DIR"
    args=()
    # Hyprland refuses to start as root. Nix builds run as root when Nix has no
    # build users (single-user Nix, e.g. inside a container).
    if [ "$(id -u)" -eq 0 ]; then args+=(--i-am-really-stupid); fi
    Hyprland --verify-config --config ${
      (homeOf system).xdg.configFile."hypr/hyprland.lua".source
    } "''${args[@]}"
    touch $out
  ''
)
# Hyprland's helpers (bar, idle/lock, notifications, ...) never start in GNOME:
# every user service started by hyprland-session.target is started by nothing else.
// perSystem "hyprland-session-services" withHyprland (
  system:
  let
    target = "hyprland-session.target";
    helpers = lib.filterAttrs (
      _: service: builtins.elem target (service.Install.WantedBy or [ ])
    ) (homeOf system).systemd.user.services;
    shared = lib.attrNames (
      lib.filterAttrs (_: service: service.Install.WantedBy != [ target ]) helpers
    );
  in
  assertCheck "hyprland-session-services" (helpers != { } && shared == [ ])
    "Hyprland helpers also wanted by other targets (they would start in GNOME too): ${lib.concatStringsSep ", " shared}"
)
// {
  # The disk layout formats, mounts and boots (VM test; needs KVM).
  disko-layout = import ./disko-layout.nix { inherit pkgs diskoLib; };

  # Secrets are decrypted and installed: login password, SSH keys, WireGuard
  # profiles (VM test; needs KVM).
  secrets = import ./secrets.nix { inherit pkgs sopsModule homeManagerModule; };

  # Login shells become fish, and tmux loads its configuration and restores sessions.
  shell = import ./shell.nix {
    pkgs = featureSystems.all-features.pkgs;
    home = homeOf featureSystems.all-features;
    checkout = featureSystems.all-features.config.programs.nh.flake;
  };

  # Every file under secrets/ is sops-encrypted (modules/core/secrets.nix).
  secrets-encrypted = featureSystems.minimal.config.system.build.secretsEncrypted;

  # The WireGuard profile converter (modules/core/wireguard/nm_profile.py).
  wireguard-profile = import ./wireguard-profile.nix { inherit pkgs; };

  # utils/factorio-setup-symlinks.sh moves data and links it, and refuses conflicts.
  factorio-symlinks = import ./factorio-symlinks.nix { inherit pkgs; };

  # installer/install.sh refuses bad hosts, layouts and master keys before touching a disk.
  installer = import ./installer.nix { inherit pkgs installer; };

  # installer/install.sh erases and installs on the chosen disk only, after a
  # confirmation (VM test; needs KVM).
  installer-disks = import ./installer-disks.nix { inherit pkgs diskoCli; };

  lint =
    let
      # Written by nixos-generate-config on each machine (by the installer):
      # their formatting and unused arguments are the generator's.
      generated = "hosts/*/hardware-configuration.nix";
    in
    pkgs.runCommand "lint"
      {
        nativeBuildInputs = with pkgs; [
          nixfmt
          statix
          deadnix
          ruff
          shellcheck
        ];
      }
      ''
        cd ${self}
        find . -name '*.nix' -not -path './${generated}' -print0 | xargs -0 nixfmt --check
        statix check --ignore '${generated}' .
        # --exclude takes file names (expanded by the shell) and any number of
        # them, so `--` ends the list; otherwise it swallows `.` and checks nothing.
        deadnix --fail --exclude ${generated} -- .
        ruff check --no-cache .
        ruff format --check --no-cache .
        find . -name '*.sh' -print0 | xargs -0 -r shellcheck
        touch $out
      '';
}
