# Checks that a host's disk layout (hosts/<host>/disko.nix) can only reach the
# one disk the installer is given, and lists the partition labels disko will
# find its partitions by. Evaluated by installer/install.sh without a store or
# nixpkgs: the layout file is plain data.
#
# Allowed: exactly one disk, whose device is the `device` argument; no device
# path (/dev/...) anywhere else in the layout; a GPT table whose partitions hold
# only filesystems, btrfs or swap. LVM, RAID, ZFS and encryption are refused:
# they can join or affect other disks. Labels must be usable as they are in
# /dev/disk/by-partlabel (disko escapes other characters, and hashes labels
# longer than 36 characters).
{ file }:
let
  inherit (builtins)
    attrNames
    elem
    filter
    head
    length
    match
    toJSON
    ;
  sentinel = "@install-target@";
  devices = (import file { device = sentinel; }).disko.devices;
  used = filter (type: devices.${type} != { }) (attrNames devices);
  disks = devices.disk or { };
  single = used == [ "disk" ] && length (attrNames disks) == 1;
  name = head (attrNames disks);
  disk = disks.${name};
  content = disk.content or { };
  isGpt = content.type or null == "gpt";
  partitions = if isGpt then content.partitions or { } else { };
  # disko's default label: "<parent type>-<disk name>-<partition name>".
  labelOf = part: partitions.${part}.label or "disk-${name}-${part}";
  labels = map labelOf (attrNames partitions);
  contentTypes = [
    "filesystem"
    "btrfs"
    "swap"
  ];
  badContent = filter (
    part: partitions.${part} ? content && !(elem partitions.${part}.content.type contentTypes)
  ) (attrNames partitions);
  badLabels = filter (label: match "[A-Za-z0-9_-]{1,36}" label == null) labels;
in
{
  labels = if single then labels else [ ];
  problems =
    if !single then
      [
        "it must define exactly one disk and nothing else (defines: ${toString used}; disks: ${toString (attrNames disks)})"
      ]
    else
      (
        if disk.device or null != sentinel then
          [ "the disk's device must be the `device` argument, not a fixed path" ]
        else
          [ ]
      )
      ++ (
        if match ".*/dev/.*" (toJSON devices) != null then
          [ "it names a device path (/dev/...) itself" ]
        else
          [ ]
      )
      ++ (if isGpt then [ ] else [ "the disk must hold a GPT partition table" ])
      ++ map (
        part:
        "partition ${part} holds ${
          partitions.${part}.content.type
        }; only ${toString contentTypes} are allowed"
      ) badContent
      ++ map (
        label: "partition label ${label} must be 1-36 characters of A-Z, a-z, 0-9, _ and -"
      ) badLabels;
}
