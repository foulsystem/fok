# cloud-init's changes to users and /etc work on the perlless system and
# survive a reboot (D35).
{ pkgs, ... }:

let
  inherit (import "${pkgs.path}/nixos/tests/ssh-keys.nix" pkgs)
    snakeOilPrivateKey
    snakeOilPublicKey
    ;

  userData = pkgs.writeText "user-data" ''
    #cloud-config
    users:
      - name: operator
        shell: /run/current-system/sw/bin/bash
        sudo: ALL=(ALL) NOPASSWD:ALL
        ssh_authorized_keys:
          - ${snakeOilPublicKey}
    write_files:
      - path: /etc/kubernetes/seed
        permissions: "0600"
        content: from cloud-init
    runcmd:
      - echo ran >> /var/lib/runcmd
      - cat /proc/self/attr/current > /var/lib/runcmd-profile
  '';

  metaData = pkgs.writeText "meta-data" ''
    instance-id: test-1
    local-hostname: seeded
  '';

  seed = pkgs.runCommand "seed.iso" { nativeBuildInputs = [ pkgs.cdrkit ]; } ''
    cp ${userData} user-data
    cp ${metaData} meta-data
    genisoimage -volid cidata -joliet -rock -o $out user-data meta-data
  '';
in
{
  name = "node";

  nodes.machine = {
    imports = [ ../modules/node.nix ];
    virtualisation.qemu.options = [ "-cdrom ${seed}" ];
    # The test driver gives root an empty password: back to a node's.
    users.users.root.hashedPasswordFile = null;
  };

  testScript = ''
    import datetime
    import re

    ${import ./apparmor.nix}

    # `-n`: the driver talks to the machine over a console, which is the stdin of
    # its commands. An ssh that reads it can lose the driver's next reply, and
    # the test then waits forever.
    ssh = (
        "ssh -n -i /root/key -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
        " operator@localhost "
    )


    def check():
        machine.wait_for_unit("multi-user.target")
        machine.wait_for_unit("cloud-final.service")
        machine.succeed("findmnt --kernel --type overlay /etc")
        machine.succeed("grep -qx 'from cloud-init' /etc/kubernetes/seed")
        machine.succeed("stat --format %a /etc/kubernetes/seed | grep -qx 600")
        machine.succeed("hostname | grep -qx seeded")
        machine.wait_for_open_port(22)
        machine.succeed("install -m 600 ${snakeOilPrivateKey} /root/key")
        machine.succeed(ssh + "sudo -n id -u | grep -qx 0")
        # `/proc` shows a user its own processes only.
        users = machine.succeed(ssh + "ps -e -o user= | sort -u")
        assert users.split() == ["operator"], users
        # Once per instance, not once per boot.
        machine.succeed("grep -c ran /var/lib/runcmd | grep -qx 1")
        served = machine.succeed("ssh-keyscan -t ed25519 localhost | cut -d ' ' -f 2,3")
        assert served.strip(), "no host key"
        # A type only cloud-init makes: the host keys are sshd-keygen's alone.
        machine.fail("test -e /etc/ssh/ssh_host_ecdsa_key")
        failed = machine.succeed("systemctl --failed --no-legend --plain").strip()
        assert failed == "", failed
        machine.succeed("grep -qxF 'cloud-init (enforce)' /var/lib/runcmd-profile")
        check_apparmor(machine, ["sshd"])
        return served

    with subtest("first boot"):
        host_key = check()
        uid = machine.succeed("id -u operator")

    with subtest("sshd's settings"):
        lines = machine.succeed("sshd -T -f /etc/ssh/sshd_config").splitlines()
        settings = dict(line.lower().split(" ", 1) for line in lines if " " in line)
        expected = {
            "banner": "/etc/issue.net",
            "clientalivecountmax": "1",
            "clientaliveinterval": "300",
            "disableforwarding": "yes",
            "gssapiauthentication": "no",
            "hostbasedauthentication": "no",
            "ignorerhosts": "yes",
            "kbdinteractiveauthentication": "no",
            "logingracetime": "60",
            "loglevel": "verbose",
            "macs": "hmac-sha2-512-etm@openssh.com,hmac-sha2-256-etm@openssh.com,hmac-sha2-512,hmac-sha2-256",
            "maxauthtries": "3",
            "maxsessions": "10",
            "maxstartups": "10:30:60",
            "passwordauthentication": "no",
            "permitemptypasswords": "no",
            "permitrootlogin": "no",
            "permituserenvironment": "no",
            "usepam": "yes",
        }
        # An option this sshd was built without is not in the list.
        found = {key: settings.get(key, "no") for key in expected}
        assert found == expected, found
        weak = [
            name
            for key in ["ciphers", "kexalgorithms"]
            for name in settings[key].split(",")
            if re.search(r"cbc|3des|arcfour|sha1$", name)
        ]
        assert weak == [], weak
        assert "mlkem768x25519-sha256" in settings["kexalgorithms"], settings["kexalgorithms"]
        machine.succeed(ssh + "true 2>&1 | grep -q 'Authorized use only'")
        keys = machine.succeed("stat --format '%a %U %G' /etc/ssh/ssh_host_*_key")
        assert set(keys.splitlines()) == {"600 root root"}, keys
        keys = machine.succeed("stat --format '%a %U %G' /etc/ssh/ssh_host_*_key.pub")
        assert set(keys.splitlines()) == {"644 root root"}, keys
        config = machine.succeed("stat --dereference --format '%a %U %G' /etc/ssh/sshd_config")
        assert config.strip() == "444 root root", config
        machine.fail("test -e /etc/ssh/sshd_config.d")

    with subtest("accounts"):
        passwd = [line.split(":") for line in machine.succeed("cat /etc/passwd").splitlines()]
        shadow = dict(line.split(":")[:2] for line in machine.succeed("cat /etc/shadow").splitlines())
        groups = [line.split(":") for line in machine.succeed("cat /etc/group").splitlines()]
        assert [user[0] for user in passwd if user[2] == "0"] == ["root"], passwd
        assert [user[0] for user in passwd if user[3] == "0"] == ["root"], passwd
        assert [group[0] for group in groups if group[2] == "0"] == ["root"], groups
        for entries in [passwd, groups]:
            for field in [0, 2]:
                assert len({entry[field] for entry in entries}) == len(entries), entries
        assert {user[1] for user in passwd} == {"x"}, passwd
        assert {user[3] for user in passwd} <= {group[2] for group in groups}, (passwd, groups)
        assert [group[3] for group in groups if group[0] == "shadow"] in [[], [""]], groups
        shells = [user[0] for user in passwd if not user[6].endswith("/nologin")]
        assert sorted(shells) == ["operator", "root"], shells
        unlocked = [name for name, password in shadow.items() if not password.startswith(("!", "*"))]
        assert unlocked == [], unlocked
        machine.fail("grep nologin /etc/shells")
        machine.fail("grep -r nullok /etc/pam.d/")

    with subtest("sudo and PAM"):
        machine.succeed("grep -qx 'Defaults use_pty' /etc/sudoers")
        machine.succeed("grep -qx 'Defaults timestamp_timeout=0' /etc/sudoers")
        machine.fail("grep -rF '!authenticate' /etc/sudoers /etc/sudoers.d")
        machine.fail("grep -r remember= /etc/pam.d/")
        for service in ["login", "sudo"]:
            rules = machine.succeed(f"grep pam_faillock.so /etc/pam.d/{service}")
            for setting in ["deny=3", "even_deny_root", "fail_interval=900", "root_unlock_time=60", "unlock_time=900"]:
                assert len(re.findall(rf" {setting}\b", rules)) == 2, (service, setting, rules)
        machine.succeed("grep -q 'pam_faildelay.so delay=4000000' /etc/pam.d/login")
        for service in ["login", "sshd"]:
            limits = machine.succeed(
                f"cat $(grep -o 'conf=[^ ]*limits.conf' /etc/pam.d/{service} | cut -d = -f 2)"
            )
            assert [line.split() for line in limits.splitlines()] == [
                ["*", "hard", "maxlogins", "10"],
                ["*", "hard", "core", "0"],
            ], limits
        machine.succeed("grep -Eqx 'UMASK +077' /etc/login.defs")
        machine.succeed("grep -Eqx 'ENCRYPT_METHOD +YESCRYPT' /etc/login.defs")
        consoles = machine.succeed("systemctl cat getty@tty1.service serial-getty@ttyS0.service")
        assert "agetty" in consoles, consoles
        assert "--autologin" not in consoles, consoles

    with subtest("shells"):
        # The directories root's commands come from are root's alone to write.
        path = machine.succeed(ssh + "'sudo -n -i printenv PATH'").strip().split(":")
        assert all(directory.startswith("/") for directory in path), path
        writable = machine.succeed(
            f"find -L {' '.join(path)} -maxdepth 0 '(' ! -user root -o -perm /022 ')' 2>/dev/null || true"
        )
        assert writable == "", writable
        for command in ["bash -lc umask", "sudo -n -i umask"]:
            mask = machine.succeed(ssh + f"'{command}'").strip()
            assert mask == "0027", (command, mask)
        machine.succeed(ssh + "'bash -lic \"echo timeout \\$TMOUT\"' | grep -qx 'timeout 900'")
        machine.fail(ssh + "'bash -lic \"TMOUT=0 && echo changed\"' | grep -qx changed")
        machine.fail("test -e /run/wrappers/bin/su")

    with subtest("the warning comes before a login"):
        for path in ["/etc/issue", "/etc/issue.net"]:
            text = machine.succeed(f"cat {path}")
            assert text == "Authorized use only. Activity on this system is recorded.\n", (path, text)
            mode = machine.succeed(f"stat --dereference --format '%a %U %G' {path}").strip()
            assert mode == "444 root root", (path, mode)
        machine.fail("test -e /etc/motd")
        machine.fail("grep -r pam_motd /etc/pam.d/")

    with subtest("a crash leaves no memory behind"):
        settings = machine.succeed("cat /etc/systemd/coredump.conf").splitlines()
        assert {"Storage=none", "ProcessSizeMax=0"} <= set(settings), settings
        machine.succeed(ssh + "'ulimit -Hc' | grep -qx 0")
        machine.execute("bash -c 'kill -SEGV $$'")
        machine.wait_until_succeeds(
            "journalctl --boot --identifier systemd-coredump | grep -q bash",
            timeout=datetime.timedelta(minutes=1),
        )
        dumps = machine.succeed("find /var/lib/systemd/coredump -type f")
        assert dumps == "", dumps

    with subtest("time"):
        machine.succeed("systemctl is-active chronyd")
        machine.fail("systemctl is-active systemd-timesyncd")
        users = machine.succeed("ps -C chronyd -o user=")
        assert set(users.split()) == {"chrony"}, users
        config = machine.succeed("cat $(systemctl cat chronyd | grep -o '/nix/store/[^ ]*chrony.conf')")
        assert re.search(r"^(pool|server) \S+", config, re.M), config
        assert re.search(r"^makestep ", config, re.M), config

    with subtest("the release is supported"):
        end = machine.succeed(". /etc/os-release && echo $SUPPORT_END").strip()
        assert datetime.date.today() < datetime.date.fromisoformat(end), end

    with subtest("a node listens for SSH and its DHCP lease only"):
        sockets = [
            line.split()
            for line in machine.succeed("ss --no-header --listening --tcp --udp --numeric").splitlines()
        ]
        reachable = {
            (socket[0], socket[4].rsplit(":", 1)[1])
            for socket in sockets
            if not socket[4].startswith("127.")
        }
        assert ("tcp", "22") in reachable, sockets
        assert reachable <= {("tcp", "22"), ("udp", "68")}, sockets

    with subtest("files"):
        def find(tests):
            # Not the store, which the test shares with its host, nor what the
            # kernel shows as files.
            shown = " -o ".join(
                f"-fstype {fstype}" for fstype in ["9p", "virtiofs", "proc", "sysfs", "cgroup2", "devtmpfs"]
            )
            return machine.succeed(
                f"find / '(' -path /nix -o {shown} ')' -prune -o {tests} -print"
            ).splitlines()

        setuid = find("-type f -perm /6000")
        assert sorted(path.rsplit("/", 1)[1] for path in setuid) == ["sudo", "sudoedit", "unix_chkpwd"], setuid
        capable = machine.succeed("getcap -r /run/wrappers")
        assert capable == "", capable
        writable = find("'(' -type f -perm -0002 -o -type d -perm -0002 ! -perm -1000 ')'")
        assert writable == [], writable
        unowned = find("'(' -nouser -o -nogroup ')'")
        assert unowned == [], unowned

        for name in ["passwd", "group", "shadow", "gshadow"]:
            for path in [f"/etc/{name}", f"/etc/{name}-"]:
                if machine.execute(f"test -e {path}")[0] != 0:
                    continue
                mode, owner = machine.succeed(f"stat --format '%a %U' {path}").split()
                allowed = 0o640 if "shadow" in name else 0o644
                assert int(mode, 8) & ~allowed == 0 and owner == "root", (path, mode, owner)
        shells = machine.succeed("stat --dereference --format '%a %U %G' /etc/shells").strip()
        assert shells == "444 root root", shells
        machine.fail("ls -d /etc/security/opasswd /etc/crontab /etc/cron* /etc/at.*")
        audit = "find -L /etc/audit /etc/systemd/system/audit*.service"
        wrong = machine.succeed(audit + " '(' ! -user root -o ! -group root -o -perm /022 ')'")
        assert wrong == "", wrong

        for home in ["/root", "/home/operator"]:
            mode, owner = machine.succeed(f"stat --format '%a %U' {home}").split()
            assert int(mode, 8) & ~0o750 == 0, (home, mode)
            assert owner == home.rsplit("/", 1)[1], (home, owner)
        loose = machine.succeed("find /root /home -name '.*' -perm /022")
        assert loose == "", loose
        trusting = machine.succeed("find /root /home -name .rhosts -o -name .forward -o -name .netrc")
        assert trusting == "", trusting

    with subtest("audit"):
        def recorded(key, text):
            machine.wait_until_succeeds(
                f"ausearch --input-logs --interpret --key {key} | grep -qF -- '{text}'",
                timeout=datetime.timedelta(minutes=1),
            )

        status = machine.succeed("auditctl -s")
        for setting in ["enabled 2", "failure 1", "backlog_limit 8192", "loginuid_immutable 1"]:
            assert setting in status, status
        assert re.search(r"^lost 0$", status, re.M), status
        print(machine.succeed("auditctl -l"))
        machine.fail("auditctl -D")
        machine.succeed("grep -qw audit=1 /proc/cmdline")
        machine.succeed("grep -qw audit_backlog_limit=8192 /proc/cmdline")

        # Files of the image are links to the store, and are replaced. The second
        # time, the file is no longer the one that was there at boot.
        for name, path in [("first", "/etc/issue"), ("second", "/etc/issue"), ("third", "/etc/hosts")]:
            machine.succeed(ssh + f"'cp {path} {name} && sudo -n install --mode 644 {name} {path}'")
            recorded("etc", f"proctitle=install --mode 644 {name} {path}")
        for path in ["/etc/passwd", "/etc/shadow", "/etc/sudoers.d/audited", "/etc/pam.d/audited"]:
            machine.succeed(ssh + f"sudo -n touch {path}")
            recorded("etc", f"name={path}")
        machine.succeed("rm /etc/sudoers.d/audited /etc/pam.d/audited")
        for path in ["/var/log/wtmp", "/var/log/audit/audit.log"]:
            machine.succeed(ssh + f"sudo -n touch {path}")
            recorded("logs", f"name={path}")
        for path in ["/run/faillock/operator", "/run/utmp", "/var/lib/lastlog/lastlog2.db"]:
            machine.succeed(ssh + f"sudo -n touch {path}")
            recorded("logins", f"name={path}")

        machine.fail(ssh + "cat /etc/shadow")
        recorded("access", "name=/etc/shadow")
        machine.succeed(ssh + "'touch owned && chmod 600 owned && sudo -n chown root owned'")
        recorded("permissions", "comm=chmod")
        recorded("permissions", "comm=chown")
        machine.succeed(ssh + "'touch deleted && mv deleted renamed && rm renamed'")
        recorded("delete", "comm=mv")
        recorded("delete", "comm=rm")
        machine.succeed(ssh + "'mkdir mounted && sudo -n mount -t tmpfs none mounted && sudo -n umount mounted'")
        recorded("mounts", "comm=mount")
        recorded("mounts", "comm=umount")
        machine.succeed(ssh + "'sudo -n date --set \"$(date)\"'")
        recorded("time", "comm=date")
        machine.succeed(ssh + "sudo -n hostname seeded")
        recorded("hostname", "comm=hostname")
        machine.succeed(ssh + "sudo -n modprobe dummy")
        recorded("modules", "comm=modprobe")
        recorded("exec", "a0=sudo a1=-n a2=modprobe a3=dummy")

        # What is typed at a prompt, whether or not it runs a command.
        machine.succeed(f"(sleep 5; echo ': typed-here'; sleep 2; echo exit) | {ssh.replace('ssh -n ', 'ssh -tt ', 1)}")
        machine.wait_until_succeeds("aureport --input-logs --tty | grep -q typed-here", timeout=datetime.timedelta(minutes=1))

        # Services and pods are not recorded (R25).
        machine.succeed("touch /etc/by-a-service && rm /etc/by-a-service")
        machine.fail("grep -F by-a-service /var/log/audit/audit.log")

        logs = machine.succeed("stat --format '%a %U %G' /var/log/audit /var/log/audit/audit.log")
        assert logs.splitlines() == ["700 root root", "600 root root"], logs
        settings = machine.succeed("cat /etc/audit/auditd.conf").splitlines()
        for setting in [
            "max_log_file = 32",
            "num_logs = 8",
            "max_log_file_action = rotate",
            "space_left = 25%",
            "space_left_action = syslog",
            "admin_space_left = 10%",
            "admin_space_left_action = rotate",
            "disk_full_action = rotate",
            "disk_error_action = syslog",
        ]:
            assert setting in settings, (setting, settings)
        config = machine.succeed("stat --dereference --format '%a %U %G' /etc/audit/auditd.conf")
        assert config.strip() == "444 root root", config
        tools = machine.succeed(
            "for tool in auditctl aureport ausearch auditd;"
            " do stat --dereference --format '%a %U %G' $(type -P $tool); done"
        )
        assert set(tools.splitlines()) == {"555 root root"}, tools

    with subtest("the journal"):
        machine.succeed("systemctl is-active systemd-journald")
        machine.fail("systemctl is-active systemd-journald-audit.socket")
        machine.fail("test -e /etc/systemd/system/systemd-journal-remote.socket")
        journal = machine.succeed("stat --format '%a %U %G' /var/log/journal /var/log/journal/*/system.journal")
        assert journal.splitlines() == ["2755 root systemd-journal", "640 root systemd-journal"], journal
        settings = machine.succeed("cat /etc/systemd/journald.conf").splitlines()
        for setting in ["Storage=persistent", "Compress=true", "SystemMaxUse=2G"]:
            assert setting in settings, (setting, settings)
        # 640 at most, but for the records of logins.
        wider = machine.succeed("find /var/log -type f -perm /137 -printf '%m %u %g %p\\n' | sort -k 4")
        assert wider.splitlines() == [
            "660 root utmp /var/log/btmp",
            "664 root utmp /var/log/lastlog.migrated",
            "664 root utmp /var/log/wtmp",
        ], wider
        machine.fail("ss --listening --udp --tcp --numeric | grep -E ':(514|6514|19532) '")

    with subtest("a user has a limited number of sessions"):
        sessions = ssh.replace("ssh ", "ssh -f ", 1) + "sleep 600 >/dev/null 2>&1"
        machine.succeed(f"for _ in $(seq 10); do {sessions} || true; done")
        machine.fail(ssh + "true")
        machine.succeed("journalctl --boot | grep -q 'Too many logins (max 10) for operator'")
        machine.succeed("pkill -u operator sleep")
        machine.wait_until_succeeds(ssh + "true")

    with subtest("three wrong passwords lock an account"):
        def sudo(password):
            return f"echo {password} | runuser -u guessed -- /run/wrappers/bin/sudo -S true"

        machine.succeed("useradd --groups wheel guessed && echo guessed:right | chpasswd")
        machine.succeed("grep -q '^guessed:\$y\$' /etc/shadow")
        # sudo asks again after a wrong password, and the end of its input would
        # count as one more.
        machine.succeed("echo 'Defaults:guessed passwd_tries=1' > /etc/sudoers.d/guessed")
        machine.succeed(sudo("right"))
        for _ in range(3):
            machine.fail(sudo("wrong"))
        machine.fail(sudo("right"))
        machine.succeed("faillock --user guessed --reset")
        # A success forgets the failures before it.
        for password in ["wrong", "wrong", "right", "wrong", "wrong"]:
            machine.execute(sudo(password))
        machine.succeed(sudo("right"))
        machine.succeed("userdel guessed && rm /etc/sudoers.d/guessed")

    with subtest("after a reboot"):
        machine.shutdown()
        machine.start()
        assert check() == host_key, "the SSH host key changed"
        assert machine.succeed("id -u operator") == uid
  '';
}
