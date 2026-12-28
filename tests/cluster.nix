# Two nodes, booted from their disk images, form a cluster from Cluster API's
# own user data, with Cilium in place of kube-proxy, and without reaching a
# registry. The checkers then find on them what their lists say
# (docs/SECURITY.md#checks).
{ lib, pkgs, ... }:

let
  fromImage = import ./from-image.nix;

  minor = "1.36";
  inherit (import ../kubernetes { inherit lib pkgs minor; }) release;
  cilium = lib.findFirst (image: image.name == "quay.io/cilium/cilium") null release.images;

  addresses = {
    control = "192.168.1.1";
    worker = "192.168.1.2";
  };

  # User data of each node, in the files `control` and `worker`.
  userData =
    pkgs.runCommand "user-data" { nativeBuildInputs = [ (pkgs.callPackage ./bootstrap-data { }) ]; }
      ''
        mkdir $out
        bootstrap-data $out ${release.version} ${addresses.control} ${addresses.worker}
      '';

  chart = pkgs.fetchurl {
    url = "https://helm.cilium.io/cilium-${lib.removePrefix "v" cilium.tag}.tgz";
    hash = "sha256-9wOQctxbeOA4qmMn3rN/bnT5oKZZuaIRPpYWqrdQ1Go=";
  };
  values = (pkgs.formats.json { }).generate "values.json" {
    kubeProxyReplacement = true;
    k8sServiceHost = addresses.control;
    k8sServicePort = 6443;
    devices = "eth1";
    ipam.operator.clusterPoolIPv4PodCIDRList = [ "10.244.0.0/16" ];
    cgroup = {
      autoMount.enabled = false;
      hostRoot = "/sys/fs/cgroup";
    };
    # The images imported from an archive have no repository digest.
    image.useDigest = false;
    operator = {
      image.useDigest = false;
      replicas = 1;
      # It deletes a CoreDNS pod whose endpoint is not back after a reboot, and
      # the new one can start on the worker
      # (operator/unmanagedpods/controller.go:136-202, v1.20.6).
      unmanagedPodWatcher.restart = false;
    };
    # The system sets what its init container would write to the node's
    # /etc/sysctl.d (docs/HARDENING.md#reverse-path-filtering).
    sysctlfix.enabled = false;
    # Neither is in the system's images.
    envoy.enabled = false;
    l7Proxy = false;
    hubble.enabled = false;
  };
  manifest = pkgs.runCommand "cilium.yaml" { nativeBuildInputs = [ pkgs.kubernetes-helm ]; } ''
    helm template cilium ${chart} --namespace kube-system \
      --kube-version ${release.version} --values ${values} > $out
  '';

  # What the test's pods run: a shell, and liburing's examples.
  probe = pkgs.dockerTools.buildImage {
    name = "fok.test/probe";
    tag = "test";
    copyToRoot = [
      pkgs.busybox
      pkgs.liburing.bin
    ];
    config.Volumes."/image-volume" = { };
  };

  container = user: script: {
    name = "probe";
    image = "fok.test/probe:test";
    command = [
      "sh"
      "-c"
      script
    ];
    securityContext.runAsUser = user;
  };

  # Whether a user gets an io_uring instance.
  ioUring =
    phase: spec:
    {
      inherit phase;
      containers = [ (container 1000 "io_uring-cp /bin/busybox /dev/null") ];
    }
    // spec;
  # The group `kernel.io_uring_group` names, as a cluster's pods write it.
  member.supplementalGroups = [ 390 ];
  unconfined.seccompProfile.type = "Unconfined";

  # The specification of each pod of the test, and the phase it ends in.
  pods = {
    # A second user of a pod writes to the file of the first in a volume on
    # disk, and not in a volume in memory, whose directory is sticky
    # (`fs.protected_regular`, docs/HARDENING.md#sysctls).
    volumes =
      let
        volumeMounts = [
          {
            name = "disk";
            mountPath = "/disk";
          }
          {
            name = "memory";
            mountPath = "/memory";
          }
        ];
      in
      {
        phase = "Succeeded";
        securityContext.fsGroup = 3000;
        volumes = [
          {
            name = "disk";
            emptyDir = { };
          }
          {
            name = "memory";
            emptyDir.medium = "Memory";
          }
        ];
        initContainers = [
          (
            container 1000 ''
              for file in /disk/file /memory/file; do
                echo first > $file && chmod 666 $file || exit
              done
            ''
            // {
              name = "first";
              inherit volumeMounts;
            }
          )
        ];
        containers = [
          (
            container 2000 "echo second >> /disk/file && ! echo second >> /memory/file"
            // {
              inherit volumeMounts;
            }
          )
        ];
      };

    # Programs run from the volumes of a pod and from those of its image
    # (docs/HARDENING.md#executable-mounts).
    programs = {
      phase = "Succeeded";
      volumes = [
        {
          name = "pod";
          emptyDir = { };
        }
      ];
      containers = [
        (
          container 0 ''
            for volume in /pod-volume /image-volume; do
              cp /bin/busybox $volume/ && $volume/busybox true || exit
            done
          ''
          // {
            volumeMounts = [
              {
                name = "pod";
                mountPath = "/pod-volume";
              }
            ];
          }
        )
      ];
    };

    # A container that asks for nothing runs under containerd's AppArmor
    # profile (docs/SECURITY.md#apparmor).
    apparmor = {
      phase = "Succeeded";
      containers = [
        (container 0 "grep -qxF 'cri-containerd.apparmor.d (enforce)' /proc/self/attr/current")
      ];
    };

    # io_uring is for the members of its group whose seccomp profile allows
    # it, outside a user namespace (docs/HARDENING.md#sysctls).
    io-uring = ioUring "Succeeded" { securityContext = member // unconfined; };
    io-uring-default-profile = ioUring "Failed" { securityContext = member; };
    io-uring-no-group = ioUring "Failed" { securityContext = unconfined; };
    io-uring-user-namespace = ioUring "Failed" {
      hostUsers = false;
      securityContext = member // unconfined;
    };
  };
  podsManifest = (pkgs.formats.json { }).generate "pods.json" {
    apiVersion = "v1";
    kind = "List";
    items = lib.mapAttrsToList (name: pod: {
      apiVersion = "v1";
      kind = "Pod";
      metadata = { inherit name; };
      spec = {
        nodeName = "worker";
        restartPolicy = "Never";
      }
      // removeAttrs pod [ "phase" ];
    }) pods;
  };

  # Benchmark of `bpf_jit_harden` (Q7), to drop.
  bench = pkgs.dockerTools.buildImage {
    name = "fok.test/bench";
    tag = "test";
    copyToRoot = [ pkgs.netperf ];
    extraCommands = "mkdir -m 1777 tmp";
  };
  benchManifest = (pkgs.formats.json { }).generate "bench.json" {
    apiVersion = "v1";
    kind = "List";
    items =
      lib.mapAttrsToList
        (name: nodeName: {
          apiVersion = "v1";
          kind = "Pod";
          metadata = { inherit name; };
          spec = {
            inherit nodeName;
            containers = [
              {
                name = "bench";
                image = "fok.test/bench:test";
                command = [
                  "/bin/netserver"
                  "-D"
                ];
              }
            ];
          };
        })
        {
          bench-client = "worker";
          bench-local = "worker";
          bench-remote = "control";
        };
  };

  # What OpenStack attaches to a virtual machine.
  configDrive =
    name:
    pkgs.runCommand "config-drive-${name}.iso" { nativeBuildInputs = [ pkgs.cdrkit ]; } ''
      mkdir -p drive/openstack/latest
      cp ${userData}/${name} drive/openstack/latest/user_data
      echo '${
        builtins.toJSON {
          uuid = name;
          hostname = name;
        }
      }' > drive/openstack/latest/meta_data.json
      genisoimage -volid config-2 -joliet -rock -o $out drive
    '';

  # What the checkers call, and the released system need not have.
  tools = pkgs.buildEnv {
    name = "checker-tools";
    paths = [
      pkgs.bash
      pkgs.coreutils
      pkgs.findutils
      pkgs.gawk
      pkgs.gnugrep
      pkgs.gnused
      pkgs.jq
      pkgs.procps
      pkgs.util-linux
    ];
    pathsToLink = [ "/bin" ];
  };

  # kube-bench and its checks call `/bin/ps` and its like, which NixOS does
  # not have: the tools are its `/bin`, in a mount namespace of its own. Its
  # argument is the targets to check.
  kubeBench = pkgs.writeShellScript "kube-bench" ''
    exec ${tools}/bin/unshare --mount -- ${tools}/bin/sh -c '
      ${tools}/bin/mount --bind ${tools}/bin /bin &&
        exec ${pkgs.kube-bench}/bin/kube-bench run --benchmark cis-1.12 --json \
          --config-dir ${pkgs.kube-bench}/share/kube-bench/cfg --targets "$1"
    ' kube-bench "$1"
  '';

  # Prints Lynis's report file, which ends with the hardening index when the
  # run finished; what Lynis prints goes to the console.
  lynis = pkgs.writeShellScript "lynis" ''
    PATH=${tools}/bin:$PATH ${pkgs.lynis}/bin/lynis audit system --quick --no-colors \
      --report-file /tmp/lynis-report.dat --logfile /tmp/lynis.log >&2
    cat /tmp/lynis-report.dat
  '';

  # What a system sets, as NixOS writes it for systemd-sysctl
  # (nixos/modules/config/sysctl.nix).
  sysctls =
    config:
    pkgs.writeText "sysctls.json" (
      builtins.toJSON (
        lib.mapAttrs (_: value: if value == false then "0" else toString value) (
          lib.filterAttrs (_: value: value != null) config.boot.kernel.sysctl
        )
      )
    );

  node = name: {
    imports = [
      fromImage.module
      ../modules/node.nix
      ../modules/kubernetes.nix
    ];
    fok.kubernetes = { inherit minor; };
    # The nodes see their own store only, not the host's.
    system.extraDependencies = [
      manifest
      bench
      benchManifest
      pkgs.bpftools
      podsManifest
      probe
      pkgs.curl
      kubeBench
      lynis
      tools
    ];
    networking.interfaces.eth1.ipv4.addresses = lib.mkForce [
      {
        address = addresses.${name};
        prefixLength = 24;
      }
    ];
    virtualisation = {
      cores = 2;
      memorySize = 2048;
      qemu.options = [ "-cdrom ${configDrive name}" ];
    };
  };
in
{
  name = "cluster";
  # Without KVM, everything is emulated.
  globalTimeout = 3 * 60 * 60;

  nodes = lib.mapAttrs (name: _: node name) addresses;

  testScript = { nodes, ... }: ''
    import fnmatch
    import json
    import re
    import subprocess
    from datetime import timedelta

    ${fromImage.createDisk "control" nodes.control}
    ${fromImage.createDisk "worker" nodes.worker}
    ${fromImage.mounts}
    ${import ./apparmor.nix}

    SLOW = timedelta(hours=1)
    KUBECTL = "kubectl --kubeconfig /etc/kubernetes/admin.conf "

    def bootstrapped(machine):
        machine.wait_for_unit("multi-user.target", timeout=SLOW)
        machine.wait_for_unit("cloud-final.service", timeout=SLOW)
        machine.succeed("test -e /run/cluster-api/bootstrap-success.complete")

    with subtest("control plane"):
        control.start()
        bootstrapped(control)
        control.succeed(KUBECTL + "apply --server-side -f ${manifest}")

    with subtest("worker"):
        worker.start()
        bootstrapped(worker)

    def ready():
        for check in [
            "wait --for=condition=Ready node/control node/worker --timeout=60s",
            "--namespace kube-system rollout status daemonset/cilium --timeout=60s",
            "--namespace kube-system rollout status deployment/coredns --timeout=60s",
        ]:
            control.wait_until_succeeds(KUBECTL + check, timeout=SLOW)
        # CoreDNS runs on the control plane node only: the worker reaches it
        # through its Service, without kube-proxy.
        address = control.succeed(
            KUBECTL + "--namespace kube-system get service kube-dns --output jsonpath={.spec.clusterIP}"
        )
        nodes = control.succeed(
            KUBECTL + "--namespace kube-system get pods --selector k8s-app=kube-dns"
            " --output jsonpath='{.items[*].spec.nodeName}'"
        )
        assert set(nodes.split()) == {"control"}, nodes
        worker.wait_until_succeeds(
            f"${lib.getExe pkgs.curl} --fail --silent --max-time 20 http://{address}:9153/metrics"
            " | grep -q coredns_build_info",
            timeout=SLOW,
        )
        print(control.succeed(KUBECTL + "get nodes,pods --all-namespaces --output wide"))

    with subtest("both nodes are ready"):
        ready()
        daemonsets = control.succeed(
            KUBECTL + "--namespace kube-system get daemonsets --output name"
        )
        assert daemonsets.split() == ["daemonset.apps/cilium"], daemonsets

    with subtest("benchmark"):
        BPFTOOL = "${pkgs.bpftools}/bin/bpftool"
        for machine in [control, worker]:
            machine.succeed("ctr --namespace k8s.io images import ${bench}")
            print("BENCH-CPU " + machine.succeed(
                "grep -m1 'model name' /proc/cpuinfo; cat /sys/devices/system/cpu/vulnerabilities/spectre_v2"
            ))
        # `acpi_pm`, which the nodes run on, leaves the virtual machine at each
        # read: it would be most of what is measured.
        for machine in [control, worker]:
            clock = "/sys/devices/system/clocksource/clocksource0"
            print("BENCH-CLOCK " + machine.succeed(f"cat {clock}/available_clocksource {clock}/current_clocksource"))
            machine.succeed(f"echo kvm-clock > {clock}/current_clocksource")
            now = machine.succeed(f"cat {clock}/current_clocksource").strip()
            assert now == "kvm-clock", now
        control.succeed(KUBECTL + "apply -f ${benchManifest}")
        control.succeed(
            KUBECTL + "wait --for=condition=Ready pod/bench-client pod/bench-local pod/bench-remote --timeout=300s"
        )
        servers = {
            path: control.succeed(KUBECTL + f"get pod bench-{path} --output jsonpath={{.status.podIP}}").strip()
            for path in ["local", "remote"]
        }

        def programs(machine):
            """Cilium's programs of a node, by identifier."""
            shown = json.loads(machine.succeed(f"{BPFTOOL} --json prog show"))
            return {program["id"]: program for program in shown if program["type"] == "sched_cls"}

        def switch(value):
            """Sets the value, and has Cilium load all its programs again."""
            old = {machine.name: set(programs(machine)) for machine in [control, worker]}
            for machine in [control, worker]:
                machine.succeed(f"echo {value} > /proc/sys/net/core/bpf_jit_harden")
            control.succeed(KUBECTL + "--namespace kube-system rollout restart daemonset/cilium")
            control.succeed(KUBECTL + "--namespace kube-system rollout status daemonset/cilium --timeout=600s")
            for machine in [control, worker]:
                left = {}
                for _ in range(60):
                    now = programs(machine)
                    left = {i: now[i].get("name") for i in now if i in old[machine.name]}
                    if now and not left:
                        break
                    machine.sleep(5)
                assert left == {}, (machine.name, left)

        def netperf(path, test, seconds):
            """Transactions per second, or megabits per second."""
            status, output = control.execute(
                KUBECTL + f"exec bench-client -- /bin/netperf -H {servers[path]} -t {test}"
                f" -l {seconds} -P 0 -- -o THROUGHPUT 2>&1"
            )
            last = output.strip().splitlines()[-1] if output.strip() else ""
            if status != 0 or not re.fullmatch(r"[0-9.]+", last):
                print(f"BENCH-FAILED {path} {test} {output!r}")
                return None
            return float(last)

        for number, value in enumerate([2, 0, 0, 2, 2, 0, 0, 2, 2, 0]):
            switch(value)
            jited = sum(program["bytes_jited"] for program in programs(worker).values())
            row = {"round": number, "harden": value, "programs": len(programs(worker)), "jited": jited}
            for path in servers:
                netperf(path, "TCP_RR", 3)
                row[f"{path}_rr"] = netperf(path, "TCP_RR", 10)
                row[f"{path}_crr"] = netperf(path, "TCP_CRR", 5)
                row[f"{path}_stream"] = netperf(path, "TCP_STREAM", 10)
                # The time the worker spends in the programs, for each request.
                worker.succeed("echo 1 > /proc/sys/kernel/bpf_stats_enabled")
                before = programs(worker)
                rate = netperf(path, "TCP_RR", 8)
                after = programs(worker)
                worker.succeed("echo 0 > /proc/sys/kernel/bpf_stats_enabled")
                spent = sum(
                    program.get("run_time_ns", 0) - before.get(i, {}).get("run_time_ns", 0)
                    for i, program in after.items()
                )
                runs = sum(
                    program.get("run_cnt", 0) - before.get(i, {}).get("run_cnt", 0)
                    for i, program in after.items()
                )
                if rate:
                    row[f"{path}_ns_per_request"] = round(spent / (rate * 8), 1)
                    row[f"{path}_ns_per_run"] = round(spent / max(runs, 1), 1)
            assert worker.succeed("cat /proc/sys/net/core/bpf_jit_harden").strip() == str(value)
            print("BENCH " + json.dumps(row))
        # A job that passed is not run again, and this one must be.
        raise AssertionError("benchmark done")

    with subtest("the kubelet runs with the system's settings"):
        control.succeed("systemctl is-enabled kubelet.service")
        control.succeed(
            KUBECTL + "get --raw /api/v1/nodes/worker/proxy/configz"
            " | grep -q '\"protectKernelDefaults\":true'"
        )

    with subtest("what kubeadm wrote survives a reboot"):
        boot = "get node control --output jsonpath={.status.nodeInfo.bootID}"
        before = control.succeed(KUBECTL + boot)
        control.shutdown()
        control.start()
        control.wait_for_unit("multi-user.target", timeout=SLOW)
        # The API server answers with the node's old status until the kubelet
        # reports again.
        control.wait_until_succeeds(
            f"test $({KUBECTL}{boot}) != {before}", timeout=SLOW
        )
        ready()

    with subtest("pods end as the system's settings say"):
        worker.succeed("ctr --namespace k8s.io images import ${probe}")
        control.succeed(KUBECTL + "apply -f ${podsManifest}")
        # A pod keeps the phase `Running` for a while after its container ends.
        control.wait_until_succeeds(
            "running=$(" + KUBECTL + "get pods --output name"
            " --field-selector status.phase!=Succeeded,status.phase!=Failed)"
            ' && test -z "$running"',
            timeout=SLOW,
        )
        ends = ${builtins.toJSON (lib.mapAttrs (_: pod: pod.phase) pods)}
        for name, phase in ends.items():
            logs = control.succeed(KUBECTL + f"logs pod/{name}")
            # A pod that fails is one the kernel refuses an io_uring instance.
            assert (phase == "Failed") == ("queue_init: Operation not permitted" in logs), (name, logs)
        ended = json.loads(control.succeed(KUBECTL + "get pods --output json"))
        phases = {pod["metadata"]["name"]: pod["status"]["phase"] for pod in ended["items"]}
        assert phases == ends, phases

    with subtest("a program runs from the exceptions only"):
        exceptions = {
            "/opt/cni/bin",
            "/run/wrappers",
            "/var/lib/cloud/instances",
            "/var/lib/containerd",
            "/var/lib/kubelet",
            "/var/tmp/cloud-init",
        }
        for machine in [control, worker]:
            check_mounts(machine, exceptions, containers=["/run/containerd"])
            check_programs(machine, runs=exceptions, refused=["/root", "/run", "/var", "/var/tmp"])

    with subtest("AppArmor confines the services"):
        for machine in [control, worker]:
            check_apparmor(machine, ["containerd", "kubelet", "sshd"])
            # Their directories hold programs that containers run, and they do
            # not.
            for service in ["containerd", "kubelet"]:
                planted = f"/var/lib/{service}/planted"
                machine.succeed(f"install -m 755 ${lib.getExe pkgs.bash} {planted}")
                machine.succeed(f"{planted} -c true")
                run = (
                    f"systemd-run --quiet --collect --wait --property AppArmorProfile={service}"
                    " ${lib.getExe pkgs.bash} -c "
                )
                machine.succeed(run + "'${lib.getExe pkgs.bash} -c true; true'")
                machine.fail(run + f"'{planted} -c true; exit $?'")
                machine.succeed(f"rm {planted}")

    def report(machine, name, command):
        """What a command prints on a node, as a file of the test's output."""
        path = machine.out_dir / name
        path.write_text(machine.succeed(command))
        return str(path)

    # A test stops at its first failing subtest, and one run must show what
    # every checker found: they all run, then they are all compared.
    with subtest("the checkers run"):
        # The sysctls are read once Cilium has set its own. `sysctl` fails on
        # the keys that cannot be read.
        sysctls = report(worker, "sysctls", "${tools}/bin/sysctl -a || true")
        kernel = str(worker.out_dir / "kernel-hardening-checker.json")
        with open(kernel, "w") as file:
            subprocess.run(
                ["${pkgs.kernel-hardening-checker}/bin/kernel-hardening-checker", "-m", "json", "-s", sysctls],
                stdout=file,
                check=True,
            )
        kube_bench = [
            report(control, "kube-bench-control.json", "${kubeBench} master,etcd,node"),
            report(worker, "kube-bench-worker.json", "${kubeBench} node"),
        ]
        lynis = report(worker, "lynis-report.dat", "${lynis}")
        # Read by people, in the log: nothing compares it
        # (docs/HARDENING.md#services).
        print(control.succeed("systemd-analyze security --no-pager"))

    with subtest("the checkers find what their lists say"):
        results = [
            subprocess.run(["${pkgs.nushell}/bin/nu", "${../scripts/checkers.nu}", *arguments]).returncode
            for arguments in [
                ["kernel", "${./checkers/kernel.toml}", kernel],
                ["kube-bench", "${./checkers/kube-bench.toml}", *kube_bench],
                ["lynis", "${./checkers/lynis.toml}", lynis],
            ]
        ]
        assert results == [0, 0, 0], results

    with subtest("the worker has the sysctls the system sets"):
        with open(sysctls) as file:
            found = {
                key: value
                for key, _, value in (line.partition(" = ") for line in file.read().splitlines())
            }
        with open("${sysctls nodes.worker}") as file:
            wanted = json.load(file)
        # A name can be a pattern, of several interfaces. Of the names that
        # match a key, the last sets it, as with systemd-sysctl: the names are
        # in their order, and a pattern comes before the keys it matches.
        expected = {}
        for name, value in wanted.items():
            keys = fnmatch.filter(found, name)
            if name.startswith("net.ipv6."):
                # IPv6 is off (D15): NixOS sets keys that do not exist.
                assert keys == [], keys
                continue
            assert keys != [], name
            expected.update(dict.fromkeys(keys, value))
        # NixOS sets the first field of `kernel.printk`, which has four.
        wrong = {
            key: (value, found[key])
            for key, value in expected.items()
            if found[key].split()[: len(value.split())] != value.split()
        }
        assert wrong == {}, wrong
  '';
}
