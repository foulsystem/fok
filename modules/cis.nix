# The CIS controls no other module holds (docs/SECURITY.md#cis-level-2). Their
# statuses are in docs/CIS.md.
{
  config,
  lib,
  ...
}:

let
  # NixOS's `logFailures` checks the count and never adds to it: pam_faillock
  # needs a rule before the password's and one after it.
  faillock = lib.genAttrs [ "auth" "account" ] (_: {
    modulePath = "${config.security.pam.package}/lib/security/pam_faillock.so";
  });
  faillockSettings = {
    audit = true;
    deny = 3;
    even_deny_root = true;
    fail_interval = 900;
    root_unlock_time = 60;
    unlock_time = 900;
  };
  warning = "Authorized use only. Activity on this system is recorded.\n";
  countFailures =
    service:
    let
      inherit (config.security.pam.services.${service}.rules) account auth;
    in
    {
      rules.auth.faillock-preauth = faillock.auth // {
        control = "required";
        order = auth.unix.order - 10;
        settings = faillockSettings // {
          preauth = true;
        };
      };
      rules.auth.faillock-authfail = faillock.auth // {
        control = "[default=die]";
        order = auth.unix.order + 10;
        settings = faillockSettings // {
          authfail = true;
        };
      };
      # Forgets the failures after a success.
      rules.account.faillock = faillock.account // {
        control = "required";
        order = account.unix.order - 10;
      };
    };
in
{
  options.security.pam.services = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        {
          config = lib.mkIf config.useDefaultRules {
            allowNullPassword = lib.mkForce false;
            rules.password.unix.settings.nullok = lib.mkForce false;
          };
        }
      )
    );
  };

  config = {
    services.openssh.settings = {
      Banner = "/etc/issue.net";
      ClientAliveCountMax = 1;
      ClientAliveInterval = 300;
      DisableForwarding = true;
      LogLevel = "VERBOSE";
      LoginGraceTime = 60;
      # OpenSSH's defaults without UMAC and SHA-1.
      Macs = [
        "hmac-sha2-512-etm@openssh.com"
        "hmac-sha2-256-etm@openssh.com"
        "hmac-sha2-512"
        "hmac-sha2-256"
      ];
      MaxAuthTries = 3;
      MaxSessions = 10;
      MaxStartups = "10:30:60";
    };

    security.sudo.extraConfig = ''
      Defaults use_pty
      Defaults timestamp_timeout=0
    '';

    # Before a login, at the console and over SSH.
    environment.etc = {
      issue.text = warning;
      "issue.net".text = warning;
    };

    # Only root can run them: sudo is the way to another account, and no user has
    # a password, a volume to mount or a user namespace to map.
    security.wrappers =
      lib.genAttrs
        [
          "chsh"
          "mount"
          "newgidmap"
          "newgrp"
          "newuidmap"
          "passwd"
          "sg"
          "su"
          "umount"
        ]
        (_: {
          enable = false;
        });

    # A crash is logged, and its memory is not kept.
    systemd.coredump.settings.Coredump = {
      ProcessSizeMax = 0;
      Storage = "none";
    };

    # Not sshd: it takes keys only, and failures at the console must not lock a
    # key out.
    security.pam.services = {
      login = countFailures "login" // {
        failDelay = {
          enable = true;
          delay = 4000000;
        };
      };
      sudo = countFailures "sudo";
    };

    security.pam.loginLimits = [
      {
        domain = "*";
        type = "hard";
        item = "maxlogins";
        value = 10;
      }
      {
        domain = "*";
        type = "hard";
        item = "core";
        value = 0;
      }
    ];

    environment.extraInit = "umask 027";
    environment.interactiveShellInit = "readonly TMOUT=900; export TMOUT";
  };
}
