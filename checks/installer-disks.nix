# VM test of installer/install.sh's disk handling: it erases and installs on
# the chosen disk only, and only after it is confirmed by name. The VM has its
# root disk (vda, in use) and two empty disks: vdb, holding an old install to
# replace, and vdc, holding data that must survive. disko is a stub that checks
# its arguments and runs disko's real format-and-mount script for vdb, built
# here (the VM has no network to build it); nixos-install and friends are stubs
# that only record their arguments. Needs KVM.
{ pkgs, diskoCli }:
let
  layout = ./installer-disks-layout.nix;

  formatMount = diskoCli {
    inherit pkgs;
    mode = "format,mount";
    diskoFile = layout;
    device = "/dev/vdb";
  };

  stubDisko = pkgs.writeShellScriptBin "disko" ''
    set -eu
    echo "$*" >> /tmp/disko-calls
    [ "$*" = "--mode format,mount --argstr device /dev/vdb hosts/foo/disko.nix" ] ||
      { echo "stub disko: unexpected arguments: $*" >&2; exit 1; }
    cmp hosts/foo/disko.nix ${layout}
    exec ${formatMount}/bin/disko-format-mount
  '';

  stubInstallTools = pkgs.symlinkJoin {
    name = "stub-nixos-install-tools";
    paths = [
      (pkgs.writeShellScriptBin "nixos-generate-config" ''echo "# generated for $*"; echo "{ }"'')
      (pkgs.writeShellScriptBin "nixos-install" ''echo "$*" > /tmp/nixos-install-args'')
      (pkgs.writeShellScriptBin "nixos-enter" ''echo "$*" > /tmp/nixos-enter-args'')
    ];
  };

  installer = import ../installer {
    inherit pkgs;
    disko = stubDisko;
    nixosInstallTools = stubInstallTools;
  };
in
pkgs.testers.runNixOSTest {
  name = "installer-disks";
  nodes.machine = {
    virtualisation.emptyDiskImages = [
      2048
      2048
    ];
    environment.systemPackages = [
      installer
      pkgs.age
      pkgs.git
      pkgs.gptfdisk
      pkgs.e2fsprogs
    ];
  };
  testScript = ''
    machine.wait_for_unit("multi-user.target")
    machine.succeed("mkdir -p /mnt /media")

    # A repository with host foo, and the master key its secrets are encrypted to.
    machine.succeed(
        "age-keygen -o /root/key.txt 2>/dev/null",
        "mkdir -p /root/repo/hosts/foo",
        "printf 'creation_rules:\\n  - path_regex: (^|/)secrets/\\n    age: %s\\n' "
        + "\"$(age-keygen -y /root/key.txt)\" > /root/repo/.sops.yaml",
        "echo '{ }' > /root/repo/hosts/foo/default.nix",
        "cp ${layout} /root/repo/hosts/foo/disko.nix",
        "cd /root/repo && git init -q && git add -A && git -c user.name=t -c user.email=t@t commit -qm fixture",
    )

    # vdb: an old install, with a partition labelled like the new layout's.
    # vdc: another disk whose data must survive.
    machine.succeed(
        "sgdisk -n1:0:+100M -c1:disk-main-root /dev/vdb",
        "udevadm settle",
        "mkfs.ext4 -q -L old /dev/vdb1",
        "sgdisk -n1:0:+100M -c1:data /dev/vdc",
        "udevadm settle",
        "mkfs.ext4 -q -L keep /dev/vdc1",
        "mount /dev/vdc1 /media && echo precious > /media/file && umount /media",
    )

    key = machine.succeed("grep '^AGE-SECRET-KEY-' /root/key.txt").strip()

    def install(answers):
        """Runs the installer with the key, then `answers` (one per line), on stdin."""
        status, out = machine.execute(
            "{ grep '^AGE-SECRET-KEY-' /root/key.txt; printf '"
            + "\\n".join(answers)
            + "\\n'; } | install foo --repo /root/repo 2>&1"
        )
        print(out)
        assert key not in out, "the master key was printed"
        return status, out

    def checksum(disk):
        return machine.succeed(f"sha256sum /dev/{disk}").split()[0]

    def unchanged(vdb, vdc):
        assert checksum("vdb") == vdb, "vdb was changed"
        assert checksum("vdc") == vdc, "vdc was changed"
        machine.fail("test -e /tmp/disko-calls")
        machine.fail("mountpoint -q /mnt")

    vdb, vdc = checksum("vdb"), checksum("vdc")

    with subtest("the disk in use is listed but can't be chosen; the details are shown"):
        status, out = install(["1", "no"])
        assert status != 0
        assert "/dev/vda: can't be chosen, in use: mounted or swap" in out, "vda not refused"
        assert "1) /dev/vdb" in out and "2) /dev/vdc" in out, "vdb and vdc not offered"
        for detail in ["=== /dev/vdb ===", "Model:", "Serial:", "Size:", "bytes)",
                       "Stable names", "Current contents", "disk-main-root", "Signatures on the disk itself"]:
            assert detail in out, f"details lack {detail!r}"

    with subtest("anything but the disk's name cancels"):
        for answer in ["no", "yes", "VDB", "/dev/vdb", ""]:
            status, out = install(["1", answer])
            assert status != 0 and "cancelled: nothing was changed" in out, f"{answer!r} didn't cancel"
        unchanged(vdb, vdc)

    with subtest("a number that isn't offered, then end of input, chooses nothing"):
        status, out = install(["7"])
        assert status != 0 and "no disk chosen" in out
        unchanged(vdb, vdc)

    with subtest("another disk with one of the new layout's labels is refused"):
        machine.succeed("sgdisk -c1:disk-main-swap /dev/vdc && udevadm settle")
        vdc_relabelled = checksum("vdc")
        status, out = install(["1", "vdb"])
        assert status != 0
        assert "/dev/vdc1 (on another disk) has the partition label disk-main-swap" in out
        unchanged(vdb, vdc_relabelled)
        machine.succeed("sgdisk -c1:data /dev/vdc && udevadm settle")
        vdc = checksum("vdc")

    with subtest("a mounted disk can't be chosen"):
        # Read-only, without the journal: the test itself mustn't change vdc.
        machine.succeed("mount -o ro,noload /dev/vdc1 /media")
        status, out = install(["2", "vdc"])
        assert "/dev/vdc: can't be chosen, in use: mounted or swap (/media)" in out
        assert "1) /dev/vdb" in out and "2) /dev/vdc" not in out
        machine.succeed("umount /media")
        unchanged(vdb, vdc)

    with subtest("confirmed by name, only the chosen disk is erased and installed on"):
        status, out = install(["1", "vdb"])
        assert status == 0, "installer failed"
        assert checksum("vdc") == vdc, "vdc was changed"
        machine.succeed("mount -o ro,noload /dev/vdc1 /media && grep -qx precious /media/file && umount /media")
        machine.succeed("test \"$(wc -l < /tmp/disko-calls)\" -eq 1")
        # The old install is gone and the new layout is on vdb.
        machine.fail("blkid -t LABEL=old")
        for label in ["disk-main-ESP", "disk-main-swap", "disk-main-root"]:
            machine.succeed(f"test \"$(lsblk -dno PKNAME /dev/disk/by-partlabel/{label})\" = vdb")
        machine.succeed("findmnt -R -rn -o SOURCE /mnt | sed 's/\\[.*//' | xargs -n1 lsblk -dno PKNAME | sort -u | grep -qx vdb")
        machine.succeed("test \"$(findmnt -R -rn -o SOURCE /mnt | sed 's/\\[.*//' | xargs -n1 lsblk -dno PKNAME | sort -u)\" = vdb")
        # The key, the repository and the install.
        machine.succeed("test \"$(stat -c %a /mnt/persist/sops/age/keys.txt)\" = 600")
        machine.succeed("cmp <(grep '^AGE-SECRET-KEY-' /root/key.txt) /mnt/persist/sops/age/keys.txt")
        machine.succeed("git -C /mnt/home/user/repos/system-setup ls-files --error-unmatch hosts/foo/hardware-configuration.nix")
        machine.succeed("grep -q -- '--flake /mnt/home/user/repos/system-setup#foo --no-root-passwd' /tmp/nixos-install-args")
        machine.succeed("test -e /tmp/nixos-enter-args")
  '';
}
