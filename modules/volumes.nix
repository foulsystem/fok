# The writable volumes of a node, the same on every platform
# (docs/ARCHITECTURE.md#disk-layout).
{ lib }:

{
  # In GiB, provisional (Q5). The one that grows takes what is left.
  volumes = [
    {
      path = "/";
      size = 4;
    }
    {
      path = "/var";
      size = 8;
      grows = true;
    }
    {
      path = "/var/lib/etcd";
      size = 8;
    }
    {
      path = "/var/tmp";
      size = 2;
    }
    {
      path = "/var/log";
      size = 4;
    }
    {
      path = "/var/log/audit";
      size = 1;
    }
    {
      path = "/home";
      size = 1;
    }
  ];

  name =
    path:
    if path == "/" then "root" else lib.replaceStrings [ "/" ] [ "-" ] (lib.removePrefix "/" path);

  # The directories that run programs are bind mounts of their own
  # (docs/HARDENING.md#executable-mounts).
  mountOptions = [
    "nodev"
    "nosuid"
    "noexec"
  ];
}
