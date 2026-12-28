# What a node records, and for how long (docs/SECURITY.md#audit).
{ lib, pkgs, ... }:

let
  # Names only x86_64 has: arm64 has the calls that replaced them alone.
  x86 = lib.optionals pkgs.stdenv.hostPlatform.isx86_64;

  # Records what login sessions do, under a key to search for.
  record = key: filter: "-a always,exit -F arch=b64 ${filter} -F auid!=unset -k ${key}";
  calls = key: names: record key "-S ${lib.concatStringsSep "," names}";
  # The whole tree: a watch on one file follows an inode number, which the /etc
  # overlay changes at the first write.
  writes = key: directory: record key "-F dir=${directory} -F perm=wa";

  opens = [
    "openat"
    "openat2"
    "open_by_handle_at"
    "truncate"
    "ftruncate"
  ]
  ++ x86 [
    "open"
    "creat"
  ];
in
{
  security.audit = {
    enable = "lock";
    backlogLimit = 8192;
    rules = [
      # A rule that fails leaves the others in place, and the unit failed.
      "-c"
      "--loginuid-immutable"

      # Services and pods, which have no login session (R25). The kernel writes
      # these two types for them all the same, and Cilium causes many.
      "-a task,never -F auid=unset"
      "-a always,exclude -F msgtype=NETFILTER_CFG -F auid=unset"
      "-a always,exclude -F msgtype=BPF -F auid=unset"

      (calls "exec" [
        "execve"
        "execveat"
      ])
      (writes "etc" "/etc")
      (writes "logs" "/var/log")
      (writes "logins" "/run/faillock")
      (writes "logins" "/var/lib/lastlog")
      (record "logins" "-F path=/run/utmp -F perm=wa")
      (calls "time" [
        "adjtimex"
        "clock_adjtime"
        "clock_settime"
        "settimeofday"
      ])
      (calls "hostname" [
        "sethostname"
        "setdomainname"
      ])
      (calls "access" opens + " -F exit=-EACCES")
      (calls "access" opens + " -F exit=-EPERM")
      (calls "permissions" (
        [
          "fchmod"
          "fchmodat"
          "fchmodat2"
          "fchown"
          "fchownat"
          "setxattr"
          "lsetxattr"
          "fsetxattr"
          "setxattrat"
          "removexattr"
          "lremovexattr"
          "fremovexattr"
          "removexattrat"
        ]
        ++ x86 [
          "chmod"
          "chown"
          "lchown"
        ]
      ))
      # util-linux mounts with the calls that replaced `mount`.
      (calls "mounts" [
        "mount"
        "umount2"
        "fsmount"
        "move_mount"
        "open_tree"
        "mount_setattr"
      ])
      (calls "delete" (
        [
          "unlinkat"
          "renameat2"
          "renameat"
        ]
        ++ x86 [
          "unlink"
          "rename"
          "rmdir"
        ]
      ))
      (calls "modules" [
        "init_module"
        "finit_module"
        "delete_module"
      ])
    ];
  };

  # The directories the rules name exist by then.
  systemd.services.audit-rules-nixos = {
    after = [
      "auditd.service"
      "systemd-tmpfiles-setup.service"
    ];
    serviceConfig = {
      CapabilityBoundingSet = "CAP_AUDIT_CONTROL";
      # NixOS removes the rules here, which the lock refuses.
      ExecStopPost = lib.mkForce [ ];
    };
  };
  systemd.tmpfiles.settings.audit."/run/faillock".d = {
    mode = "0755";
    user = "root";
    group = "root";
  };

  # A full log never stops a node (D16).
  security.auditd = {
    enable = true;
    settings = {
      flush = "incremental_async";
      freq = 50;
      max_log_file = 32;
      num_logs = 8;
      max_log_file_action = "rotate";
      space_left = "25%";
      space_left_action = "syslog";
      admin_space_left = "10%";
      admin_space_left_action = "rotate";
      disk_full_action = "rotate";
      disk_error_action = "syslog";
    };
  };

  # What is typed in a login session.
  security.pam.services =
    lib.genAttrs
      [
        "login"
        "sshd"
      ]
      (_: {
        ttyAudit = {
          enable = true;
          enablePattern = "*";
        };
      });

  # auditd has the records: once is enough.
  systemd.sockets.systemd-journald-audit.enable = false;

  services.journald.settings.Journal = {
    Storage = "persistent";
    Compress = true;
    # Half of /var/log (Q5).
    SystemMaxUse = "2G";
  };
}
