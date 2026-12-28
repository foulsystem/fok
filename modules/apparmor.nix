# The AppArmor profiles of every node's services
# (docs/SECURITY.md#apparmor). Those of containerd and the kubelet are in
# kubernetes.nix. Each unit names its profile, so that a program started by hand
# is not confined, and a unit whose profile is not loaded does not start.
{ config, lib, ... }:

{
  security.apparmor.enable = true;

  # Needs the container runtime to run under a profile with a name, like `runc`
  # in kubernetes.nix: the kernel stacks the profile of a container started from
  # `unconfined`, and its processes can no longer signal each other
  # (Linux 7.3 security/apparmor/domain.c:882-925).
  boot.kernel.sysctl."kernel.apparmor_restrict_unprivileged_unconfined" = 1;

  # For services that write anywhere: they run programs of the store only, and
  # have no hold on AppArmor, on the kernel's modules or on the secrets of the
  # host.
  security.apparmor.includes."abstractions/fok-privileged" = ''
    include <abstractions/base>

    capability audit_write,
    capability chown,
    capability dac_override,
    capability dac_read_search,
    capability fowner,
    capability fsetid,
    capability kill,
    capability mknod,
    capability net_admin,
    capability net_bind_service,
    capability net_raw,
    capability setgid,
    capability setuid,
    capability sys_admin,
    capability sys_chroot,
    capability sys_nice,
    capability sys_ptrace,
    capability sys_resource,

    dbus,
    mount,
    network,
    ptrace,
    remount,
    signal,
    umount,
    unix,

    / r,
    /** rwlk,
    /nix/store/** mrix,

    audit deny /sys/kernel/security/** w,
  '';

  security.apparmor.policies.sshd = {
    profile = ''
      abi <abi/5.0>,
      include <tunables/global>

      profile sshd flags=(attach_disconnected) {
        include <abstractions/authentication>
        include <abstractions/base>
        include <abstractions/consoles>
        include <abstractions/libpam-systemd>
        include <abstractions/nameservice>
        include <abstractions/wutmp>

        capability audit_control,
        capability audit_write,
        capability chown,
        capability dac_override,
        capability dac_read_search,
        capability fowner,
        capability fsetid,
        capability kill,
        capability net_bind_service,
        capability setgid,
        capability setuid,
        capability sys_chroot,
        capability sys_resource,
        capability sys_tty_config,

        /nix/store/** mr,
        ${config.services.openssh.package}/bin/sshd ix,
        ${config.services.openssh.package}/libexec/{sshd-auth,sshd-session} ix,
        # What a user's session runs is not confined.
        /nix/store/*/bin/{bash,nologin} Ux,

        /dev/ptmx rw,
        /etc/ssh/** r,
        @{HOME}/.ssh/authorized_keys r,
        owner @{PROC}/@{pid}/{loginuid,oom_score_adj} rw,
        owner @{PROC}/@{pid}/{fd/,limits,mounts,uid_map} r,
        @{run}/sshd.pid rw,
        @{run}/systemd/io.systemd.Login rw,
        # pam_limits counts a user's sessions, and skips those it cannot read.
        @{run}/systemd/sessions/{,*} r,
        @{run}/systemd/{notify,journal/dev-log} w,
        # The same two, as the kernel names them from another mount namespace.
        /systemd/{notify,journal/dev-log} w,

        /run/wrappers/wrappers.*/unix_chkpwd cx -> unix_chkpwd,

        profile unix_chkpwd flags=(attach_disconnected) {
          include <abstractions/base>
          include <abstractions/nameservice>

          capability audit_write,
          capability dac_override,
          capability dac_read_search,
          capability setuid,

          /run/wrappers/wrappers.*/unix_chkpwd mr,
          /nix/store/** mr,
          /nix/store/*/bin/unix_chkpwd ix,
          / r,
          /etc/shadow r,
          @{PROC}/sys/kernel/cap_last_cap r,
        }
      }
    '';
  };

  # It runs the user data, whose programs inherit the profile.
  security.apparmor.policies.cloud-init = {
    profile = ''
      abi <abi/5.0>,
      include <tunables/global>

      profile cloud-init flags=(attach_disconnected) {
        include <abstractions/fok-privileged>

        capability sys_tty_config,

        /var/lib/cloud/instances/** mrix,
        /var/tmp/cloud-init/** mrix,
      }
    '';
  };

  systemd.services = lib.mapAttrs (_: profile: { serviceConfig.AppArmorProfile = profile; }) {
    sshd = "sshd";
    cloud-init-local = "cloud-init";
    cloud-init = "cloud-init";
    cloud-config = "cloud-init";
    cloud-final = "cloud-init";
  };
}
