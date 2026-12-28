# Python for the tests: the profiles of a machine enforce, its services run
# under them, and none was refused anything (docs/SECURITY.md#apparmor).
''
  def check_apparmor(machine, services):
      """Fails on what a profile refused, and prints what no profile confines."""
      print(machine.succeed(
          "for p in /proc/[0-9]*; do"
          " exe=$(readlink $p/exe) || continue; echo \"$(cat $p/attr/current) $exe\";"
          " done 2>/dev/null | sort | uniq -c"
      ))
      for service in services:
          label = machine.succeed(
              f"cat /proc/$(systemctl show --property MainPID --value {service}.service)/attr/current"
          )
          assert label.strip() == f"{service} (enforce)", (service, label)
      # `unconfined` is the mode of `runc` alone.
      modes = machine.succeed("cat /sys/kernel/security/apparmor/profiles").splitlines()
      other = [mode for mode in modes if not mode.endswith("(enforce)") and mode != "runc (unconfined)"]
      assert other == [], other

      log = machine.succeed(
          "{ journalctl --boot --output cat _TRANSPORT=kernel _TRANSPORT=audit;"
          " cat /var/log/audit/audit.log; } | grep -aE 'apparmor=\"?(ALLOWED|DENIED)' || true"
      )
      # The kernel's log and auditd's start a line differently, and auditd ends
      # it with names of its own after a separator.
      refused = sorted({
          re.sub(r"^.*?(?=apparmor=)|\x1d.*$|\b(pid|ino|peer_pid)=\S+ ?", "", line)
          for line in log.split("\n")
          if line != ""
      })
      print("\n".join(refused))
      assert refused == [], f"{len(refused)} accesses refused"
''
