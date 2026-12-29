# Architecture

## Goal and constraints

- A minimal Linux distribution for Kubernetes nodes only.
- Secure by default: the controls of CIS Level 2 and of the CIS Kubernetes
  benchmark, every adaptation and waiver written down (D6).
- Built with NixOS (D1). No Kairos (D2).
- Standard enough to debug like any Linux: shell, SSH, systemd, glibc. The
  file layout is NixOS's (`/nix/store`, `/run/current-system`), not the
  usual `/usr`.
- Machine replacement only (D12): what reaches a machine is a whole system,
  never an update.
- Any provider, bare metal or virtual, whose machines boot by UEFI (D43).
  What is specific to one stays in its Cluster API provider, the
  installer's input or one platform module. First targets:
  - Bare metal: OVHcloud dedicated servers, Scale range first, TPM 2.0
    (to verify, M0), software RAID only, driven through the OVHcloud API
    by a Cluster API infrastructure provider in Go, in its own repository
    (not written yet).
  - Virtual machines, first: OVHcloud Public Cloud, with the Cluster API
    OpenStack provider.
  - The management cluster runs Fedora CoreOS on OVHcloud Public Cloud; it
    is not a fok target.

## Systems

One flake, in this repository. Its outputs, per architecture; only `checks`
exists today, the others come with the milestone named:

| Output | What it is |
|---|---|
| `nodeMetal-1_38`, `nodeMetal-1_37`, `nodeMetal-1_36` | bare metal node systems, one per Kubernetes minor (M6) |
| `nodeOpenstack-1_37`, ... | virtual machine node systems; their disk images (M4) |
| `installer` | the PXE installer for bare metal (M6) |
| `checks` | what `nix flake check` runs: NixOS virtual machine tests (boot, Cluster API, CIS controls), the service capability check (D42), the kernel options check, script lint and tests |

A node system is a NixOS configuration built into one store path (its
"toplevel"). The same hash means the same files, so the hash is the
release's identity. A release is, per system, the store image, its hash
tree and the signed ESP content (D26). Shared modules, in `modules/`:

- `node.nix`: the minimal and `perlless` profiles (D35), `nix.enable =
  false` and `system.switch.enable = false` (as NixOS's
  `profiles/image-based-appliance.nix` does), systemd in the initrd,
  systemd-networkd and systemd-resolved, chrony, OpenSSH, auditd,
  AppArmor, hardening; `system.forbiddenDependenciesRegexes` for `perl`,
  `nix` and `gcc`
  (`nixos/modules/system/activation/top-level.nix:359-368`), in place of
  the profile's `perl`, which also matches a text file of AppArmor;
  `system.image.id` set to `fok` and `system.image.version` to the
  release tag (M5), read back as `IMAGE_ID` and `IMAGE_VERSION` in
  `/etc/os-release`. `ID` stays `nixos`, so tools still recognise the
  distribution underneath.
- `hardening.nix`: the sysctls, the `io_uring` group
  ([HARDENING](HARDENING.md#sysctls)).
- `apparmor.nix`: AppArmor, the profiles of sshd and cloud-init
  ([SECURITY](SECURITY.md#apparmor)).
- `kernel.nix`: our kernel, its options, cmdline and module certificates
  ([HARDENING](HARDENING.md#kernel-options)).
- `kubernetes.nix`: containerd, runc, `kubelet`, `kubeadm`,
  `kubectl`, `cri-tools`, the kubelet unit, the AppArmor profiles of
  containerd and the kubelet, sysctls, modules, images imported for the
  version.
- `image.nix`: the store image, its unified kernel image and the serial
  console, on every platform; `volumes.nix`: the volumes, their sizes and
  mount options.
- `disk-image.nix`: the virtual machines' image layout, first-boot
  partitioning, config drive and metadata service datasources.
- `metal.nix`: disko layout, mdadm, LUKS2 unlock with the TPM, NoCloud
  datasource.
- `openstack.nix` (M4): what is OpenStack's own.
- `cis.nix`: the CIS controls no other module holds
  ([SECURITY](SECURITY.md#cis-level-2)).

`/etc` (D35): the `perlless` profile mounts it as an overlay whose lower
layer is an EROFS image in the store, so dm-verity covers it, and whose
upper layer, writable (`system.etc.overlay.mutable`, default `true`,
`nixos/modules/system/etc/etc.nix:110-112`), holds what
kubeadm (`/etc/kubernetes`) and cloud-init (users, SSH keys) write. Users
come from `userborn` with mutable users, so cloud-init still adds Cluster
API's users (`nixos/modules/services/system/userborn.nix:101,226`). What
cloud-init and kubeadm write works and survives a reboot
(`tests/node.nix`, `tests/cluster.nix`).

## Boot

UEFI only, no boot loader (D7): the firmware, or the provider's network
boot, starts one **unified kernel image**, a single EFI file holding
systemd's stub, the kernel, the initrd and the cmdline. It is signed with
our node key, so the signature covers the kernel, the initrd and the
cmdline at once. The installer checks it, and so does the firmware where
Secure Boot is on.

```
 firmware -> (provider's iPXE) -> unified kernel image (signed)
   -> /nix/store (dm-verity)
```

- **Built by nixpkgs**: `image.repart.verityStore` builds the store
  image first, then the unified kernel image with `ukify`, its cmdline
  ending in the store's `usrhash=`, and checks that the two match
  (`nixos/modules/image/repart-verity-store.nix:147-177,200-209`). The
  cmdline is `boot.kernelParams`, so the bare metal arguments of D26 go
  there too. chalkos builds its image the same way
  ([RESEARCH](RESEARCH.md#chalkos)).
- **Signed in CI, not on the machine** (D7): the publishing job signs
  the unified kernel image with `systemd-sbsign` and our node key
  ([BUILD](BUILD.md#signing)).
- **No boot loader**: the release's ESP content is the image
  alone, at the removable path (`/EFI/BOOT/BOOTX64.EFI` on amd64), which
  firmware boots from any disk without a boot entry. nixpkgs' own test
  boots it there (`nixos/tests/appliance-repart-image-verity-store.nix:34-35`:
  `image.repart.verityStore.ukiPath`). systemd's stub sets
  `LoaderDevicePartUUID` (`src/boot/export-vars.c:17-20`) itself. It
  also gives the kernel a random seed from the ESP, which it creates on
  the first boot and replaces on each one (`src/boot/random-seed.c:240-277`,
  systemd v262.2; `tests/metal.nix`). Where the firmware has no random
  number generator, there is no such file and no seed.
- Not the kernel's own EFI stub without the unified kernel image: its
  initrd and cmdline would come from outside the signed file.
- The installer copies the image to every disk's ESP. Neither it nor a
  node writes firmware boot entries: OVHcloud's network boot must stay
  first in the boot order, and starts the file named by the server's
  `efiBootloaderPath` ([RESEARCH](RESEARCH.md#ovhcloud-dedicated-servers)),
  which our provider sets to the removable path (to verify, M0).
- **Secure Boot** with our own keys, enrolled by the installer, only
  where the firmware accepts them ([Installation](#installation)); which
  keys and why: [SECURITY](SECURITY.md#secure-boot).
- Virtual machines boot the same unified kernel image from the disk image
  nixpkgs builds; nothing checks its signature: their firmware has no
  Secure Boot of ours
  ([RESEARCH](RESEARCH.md#ovhcloud-public-cloud-machines), R17).
- **Cmdline**, in the signed image: `init=` the system's store path and
  a serial console for the BMC and QEMU; every other argument is in
  [HARDENING](HARDENING.md#command-line). A cmdline passed by a boot
  entry or by iPXE is ignored under Secure Boot
  ([SECURITY](SECURITY.md#secure-boot)). Without it, it replaces ours: on
  bare metal the disk then stays closed (PCR 9, D8); in virtual machines
  nothing stops it (R17).
- **Microcode and firmware**: `hardware.cpu.amd.updateMicrocode` and
  `hardware.cpu.intel.updateMicrocode` (off by default in NixOS) put the
  microcode first in the initrd; `hardware.firmware = [ pkgs.linux-firmware ]`
  rather than `hardware.enableRedistributableFirmware`, which adds
  desktop firmware. BIOS and BMC firmware are OVHcloud's to update; no
  fwupd on nodes. Their effect on the disk key:
  [SECURITY](SECURITY.md#disk-encryption).
- A node that does not boot is replaced (D12): no fallback system.

## Disk layout

**Bare metal** (D9), declared with disko (`nix-community/disko`), on every
server:

```
 every disk, identical GPT:
   ESP, vfat, 1 GiB      same signed files on each disk, not in the RAID
   rest                  member of the RAID
                    |
 mdadm RAID10 over all members (with 2 disks, mdadm's RAID10 is a mirror)
                    |
 LUKS2, key sealed in the TPM (D8)
                    |
 LVM volume group
   store           EROFS  /nix/store, the release's image, read only
   store-verity           its dm-verity hash tree
   /               ext4   nodev,nosuid,noexec (/etc's upper layer, /root, /nix/var)
   /var            ext4   nodev,nosuid,noexec (exceptions: D41)
   /var/lib/etcd   ext4   nodev,nosuid,noexec (D37)
   /var/tmp        ext4   nodev,nosuid,noexec
   /var/log        ext4   nodev,nosuid,noexec
   /var/log/audit  ext4   nodev,nosuid,noexec
   /home           ext4   nodev,nosuid,noexec
 /tmp: tmpfs, nodev,nosuid,noexec
```

- The ESPs are not mirrored with mdadm: the installer copies the same files
  to each. After the install only systemd's stub writes to one, its random
  seed ([Boot](#boot)), and no node mounts them.
- RAID, LUKS and LVM are assembled in the initrd by systemd
  (`boot.swraid`, `boot.initrd.luks`, `boot.initrd.services.lvm.enable`;
  `tests/metal.nix`).
- A node whose first disk is gone boots from the other one's ESP, and opens
  its disk where iPXE starts first ([SECURITY](SECURITY.md#disk-encryption),
  PCR 4). mdadm waits 30 seconds for the missing disk before it starts the
  array without it (`tests/metal.nix`).
- systemd mounts nothing it finds by partition type: with one disk left in
  the array, it would search that disk, outside of LUKS
  (`src/gpt-auto-generator/gpt-auto-generator.c:1220-1228`, systemd v262.2).
- `boot.swraid.mdadmConf` sets `PROGRAM`, run on every array event: it
  logs the event to the journal. Without `MAILADDR` or `PROGRAM`, nixpkgs
  warns that the `mdmon` service crashes
  (`nixos/modules/tasks/swraid.nix:15-16,59-63`). A degraded array
  replaces the machine (D30, Q3, [Observability](#observability)).
- kubeadm refuses an etcd directory that is not empty
  (`cmd/kubeadm/app/preflight/checks.go:278-298,1051`, v1.36.8), and
  `mkfs.ext4` leaves `lost+found` in it: systemd-tmpfiles removes it at
  boot (`modules/kubernetes.nix`).
- The etcd volume exists on every machine, since one system serves both
  roles; small on workers. Volume sizes: Q5.

**Virtual machines**: a disk image built with NixOS's `image.repart`
module (`nixos/modules/image/repart.nix`): an ESP, the store image and its
hash tree as two partitions, and the root partition. `seed` is set to our
own fixed value, so partition identifiers are not those of every other
NixOS image (`nixos/modules/image/repart-image.nix:179-181`). On first
boot, `systemd-repart` in the initrd grows the root and creates the
`/var`, `/var/lib/etcd`, `/var/tmp`, `/var/log`, `/var/log/audit` and
`/home` partitions, with the bare metal mount options and `/tmp` as tmpfs, in
the remaining space (`boot.initrd.systemd.repart`). They are mounted from
`/dev/disk/fok/`, where a udev rule of ours links the partitions of the boot
disk only: a label is looked up on every attached volume, and the last disk
found wins (R29). A node with a copy of its boot disk attached, such as
another node's disk, panics in the initrd and names both disks in its log.
Their mounts wait for these links, and `systemd-repart` formats
a partition before it writes it to the partition table
(`src/repart/repart.c:8743,8764`, systemd v262.2), so none is mounted too
early (`tests/disk-image.nix`). The smallest disk is 32 GiB: the minimum
sizes in `modules/volumes.nix` add up to 28 GiB, and the ESP and the
store take 3 more. Unencrypted: no virtual TPM on OVHcloud Public Cloud
([SECURITY](SECURITY.md#disk-encryption)).

The store image and its hash tree for bare metal come from the same
build: `image.repart.split = true`, with `SplitName=` on the two
partitions, writes each to its own file (`nixos/modules/image/repart.nix:185-193`).

## Installation

What was tested is what is installed (D10): the installer writes the
release's store image, checked against the hash in the release's signed
unified kernel image (D26). Options considered:
[RESEARCH](RESEARCH.md#installation-options).

| | Bare metal | Virtual machines |
|---|---|---|
| Platform | OVHcloud dedicated servers, OVHcloud API | OVHcloud Public Cloud, OpenStack |
| Cluster API provider | ours, not written yet | OpenStack provider (CAPO) |
| Install | PXE into our installer: disko, TPM enrollment, store image written | disk image uploaded to Glance, booted as is |
| Encryption | LUKS2, TPM | none |
| Bootstrap data | NoCloud seed written by the installer, inside LUKS | config drive or metadata service |

**Bare metal**, driven by our provider through the OVHcloud API:

1. Set the server's custom iPXE script to ours (`bootScript`,
   `PUT /dedicated/server/{serviceName}`) and reboot it; a server with no
   public interface gets it from our boot service
   ([Network boot](#network-boot)). The script names the release and
   carries a one-time token.
2. iPXE loads our installer: a NixOS netboot system
   (`nixos/modules/installer/netboot/`) packed as one unified kernel image,
   its whole root in the initrd, signed with our installer key. Nothing
   checks that signature without Secure Boot
   ([SECURITY](SECURITY.md#network-boot-integrity)). iPXE passes the
   file's name as cmdline, which replaces the built-in one without Secure
   Boot, so the script repeats the installer's whole cmdline (to verify,
   M6). Its version and revocation: Q12.
3. The installer fetches the bootstrap data from our provider with the
   token, over HTTPS.
4. It runs disko: partitions every disk, builds the RAID10, formats LUKS2
   with a fresh random key, creates the LVM volumes and filesystems. On a
   reinstall the array already exists: the installer assembles it
   (`mdadm --assemble --scan`) and wipes its start (`wipefs -a`), which
   destroys the old LUKS header and so the old data; disko then skips the
   array, which it creates only when `/dev/md/<name>` is missing
   (`lib/types/mdadm.nix:64`). It adds a TPM key slot bound to no PCR
   (`systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=`) and wipes the
   random key's slot: the key never leaves the installer's memory.
5. It downloads the release (store image, hash tree, signed ESP content)
   from our object storage, checks the unified kernel image's signature
   against our node certificate (`sbverify`), writes the image and the
   tree to the `store` and `store-verity` volumes, and checks them with
   `veritysetup verify` against the `usrhash=` in its cmdline
   ([SECURITY](SECURITY.md#store-integrity)).
6. It copies the release's signed unified kernel image to every ESP, with
   the same `/loader/boot-secret-mixin` on each: systemd's stub derives
   from it a secret it adds to the initrd, so ESPs that differ would give
   PCR 9 a different value per disk ([SECURITY](SECURITY.md#disk-encryption)).
7. It writes the bootstrap data as a NoCloud seed
   (`/var/lib/cloud/seed/nocloud/`: `meta-data`, `user-data`, and
   `network-config` for the network of Q11), inside the encrypted disk.
8. **Only where the provider declares that the firmware takes our keys**,
   on the first install: the firmware is in Setup Mode (no platform key).
   The installer enrolls our `PK`, `KEK` and `db` from authenticated
   variables prepared offline and signed by our keys, which turns Secure
   Boot on (tool: to verify, M6); done when `SetupMode` reads 0. A
   reinstall that finds our `PK` skips this step; any other `PK` fails
   the install. Elsewhere this step is skipped.
9. It posts its journal to our provider with the token, on success or
   failure, so a failed install can be read without the console
   (proposed).
10. The provider points the server back at its disks, and the installer
    reboots. On its first boot, the node replaces the TPM slot with one
    bound to this boot's PCRs 4 and 9 and to PCR 15 being zero, once,
    with a marker file, before cloud-init (`fok-seal-disk-key` in
    `modules/metal.nix`).
    Where the installer enrolled Secure Boot keys: PCRs 7, 9 and 15, and
    only when the `SecureBoot` EFI variable reads 1. From then on only
    this machine booting this release opens the disk (D8). Between the
    install and that first boot, the TPM releases the key to any OS: a
    window of one reboot, under our provider's control.

Fallback when PXE is not available: the same installer steps run over
SSH from OVHcloud's rescue mode, after a kexec into our installer, as
`nixos-anywhere` does. Where Secure Boot is on, it needs it off or that
system signed (to verify, M6).

### Network boot

| Server | Where iPXE comes from |
|---|---|
| Has a public interface | OVHcloud's network boot, at every boot |
| Private interfaces only (every link aggregated) | Our own DHCP, TFTP and HTTP service in the private network: OVHcloud's is out of reach ([RESEARCH](RESEARCH.md#ovhcloud-dedicated-servers)) |

Our boot service is shared with the Cluster API provider (D44): this
project publishes, with each release, the iPXE build, the script template
and the installer; the provider serves them and decides per machine
between the installer and the disk (this split: proposed). It serves
every boot of those servers, not only installs, so it must be up when
they reboot.

The disk key is bound to the iPXE that ran (PCR 4): changing iPXE on
either path closes the disks of installed machines at their next boot
(R28). Ours changes only with a roll.

**Virtual machines**: the image is uploaded to Glance with
`hw_firmware_type=uefi`; CAPO boots it; cloud-init reads the config drive
or the metadata service.

## Bootstrap data

It holds secrets: the join token, and for control plane machines the
cluster certificate authority keys. cloud-init is NixOS's module
(`nixos/modules/services/system/cloud-init.nix`) running the upstream
cloud-init, patched for NixOS (D4).

- `datasource_list`: `[NoCloud]` on bare metal, `[ConfigDrive,
  OpenStack]` on virtual machines, so that an attached volume labelled
  `cidata` cannot supply a virtual machine's data.
- **Bare metal**: the installer writes the seed (step 7 above). NoCloud
  reads that directory with no network. The secrets never touch a
  plaintext disk. Our provider serves the data once, during the install
  window only.
- **Virtual machines**: config drive (label `config-2`) or metadata service
  (`169.254.169.254`). cloud-init keeps a copy under `/var/lib/cloud`,
  unencrypted like the rest of the disk. The metadata service serves it for
  the machine's whole life anyway; root on the node is already trusted with
  its keys.
- cloud-init renders `## template: jinja` user data, runs `runcmd` once per
  instance after the network and the clock ([Time](#time)) from
  `/var/lib/cloud/instance/scripts`, under an exception to D41's `noexec` `/var`
  ([HARDENING](HARDENING.md#executable-mounts)), and writes
  network configuration for systemd-networkd (`renderers = [ "networkd" ]`,
  `nixos/modules/services/system/cloud-init.nix:122-123`).
- Cluster API's `ntp` key is ignored: the time servers are the system's
  (D34). Its `users[].sudo` lines are honoured
  ([SECURITY](SECURITY.md#access)).

## Kubernetes

The kubeadm bootstrap provider renders cloud-init user data per Machine;
the infrastructure provider hands it to a machine running a prebuilt
system (D3). What that data holds:
[RESEARCH](RESEARCH.md#cluster-api-bootstrap-data).

- **One system per Kubernetes version**: kubelet, kubeadm and kubectl at
  the exact `Machine.spec.version`; containerd, runc, crictl and the CNI
  plugins at the versions tested with it.
- **Built from source** with nixpkgs' `kubernetes` package
  (`pkgs/by-name/ku/kubernetes/package.nix`, which builds `cmd/kubeadm`
  among its components), version and source hash overridden for each
  supported minor.
- **Our kubelet unit**: NixOS's own Kubernetes module does not use kubeadm.
  The unit follows kubeadm's standard drop-in: reads
  `/var/lib/kubelet/kubeadm-flags.env`, `--config=/var/lib/kubelet/config.yaml`,
  `--bootstrap-kubeconfig=/etc/kubernetes/bootstrap-kubelet.conf`,
  `--kubeconfig=/etc/kubernetes/kubelet.conf`, `Restart=always`, after
  the clock is synchronised (M4, [Time](#time)). Enabled from boot, it restarts until kubeadm
  writes its configuration. kubeadm starts and restarts the kubelet
  through `systemctl`
  (`cmd/kubeadm/app/util/initsystem/initsystem_unix.go`, which knows only
  systemd and OpenRC).
- **The PATH cloud-init's `runcmd` sees**: `kubeadm`, `kubectl` and
  `crictl`, added to what NixOS's cloud-init module sets. kubeadm's
  preflight wants `losetup`, `mount` and `cp` there, and `conntrack` only
  before 1.32 (`cmd/kubeadm/app/preflight/checks_linux.go`,
  `addExecChecks`, v1.36.8). The kubelet's unit has its own PATH.
- **cgroups version 2 only**, systemd cgroup driver in containerd and
  kubelet; kernel modules `overlay` and `br_netfilter`; image-builder's
  conventions (`kubernetes-sigs/image-builder`) otherwise.
- **Kubelet configuration has three owners.** Files in kubelet's
  `--config-dir` override `/var/lib/kubelet/config.yaml`, which kubeadm
  writes from the `KubeadmConfig`; so the system's drop-in holds only what
  the system guarantees, and everything else is left to the templates:

  | Owner | Settings |
  |---|---|
  | System drop-in, in `--config-dir` | `cgroupDriver: systemd`, `resolvConf: /run/systemd/resolve/resolv.conf`, `protectKernelDefaults: true`, `seccompDefault: true`, `podPidsLimit: 4096` (as OpenShift, `openshift/machine-config-operator` `8dbf77f50`, `templates/worker/01-worker-kubelet/_base/files/kubelet.yaml:23`), `tlsCipherSuites` (CIS Kubernetes 4.2.12), `serializeImagePulls: false`, `runtimeRequestTimeout`, `shutdownGracePeriod` and `shutdownGracePeriodCriticalPods`, `containerLogMaxSize` and `containerLogMaxFiles`, image garbage collection thresholds sized to `/var` |
  | Our published templates | `serverTLSBootstrap: true` (D31), `evictionHard`, `systemReserved` and `kubeReserved` in `kube.slice` with `enforceNodeAllocatable`, `nodeDrainTimeout` and `nodeVolumeDetachTimeout` on Machines |
  | The cluster's operator | `maxPods`, labels and taints, anything else |

  (proposed; values from our Fedora CoreOS node image, as below)
- **Node settings**, ported from our Fedora CoreOS node image, where each
  fixed a problem seen in production (values and reasons there, copied
  with a comment each):
  - sysctls: kubelet's `protectKernelDefaults` values
    ([HARDENING](HARDENING.md#sysctls)), `bridge-nf-call-iptables`,
    conntrack table size and timeouts, inotify, `fs.aio-max-nr`,
    `kernel.pid_max`, `vm.max_map_count`, neighbour table thresholds,
    `net.core.bpf_jit_limit` (Cilium), BBR with `fq`; on bare metal
    `net.core.rmem_default` (Cilium's netlink buffers),
    `kernel.numa_balancing=0`, and network budget settings on large
    machines.
  - kubelet and containerd in a `kube.slice`, no swap. containerd:
    `oom_score -999`, parallel downloads, the pause image pinned, metrics
    on localhost only, open files limit for containers, registry
    configuration in one directory, `/etc/containerd/certs.d`. AppArmor
    stays on in containerd.
  - Control plane: a daily etcd defragmentation timer with its safety
    checks (skip an unhealthy or small member, move the leader first).
  - OpenStack: `/dev/disk/by-tag` udev rules for volumes tagged by the
    provider.
- **Images for the version**: control plane images and Cilium fetched at
  build time by digest (`dockerTools.pullImage`), imported into
  containerd's `k8s.io` namespace by a unit on first boot.
- **CNI**: Cilium installs its plugin into `/opt/cni/bin` and its
  configuration into `/etc/cni/net.d`. containerd's CNI directory is set to
  `/opt/cni/bin`, not the store path NixOS's containerd module uses by
  default.
- **Kubernetes CIS defaults** in the `KubeadmConfigTemplate` and
  `KubeadmControlPlane` templates we publish: API server audit policy,
  its log at `/var/log/kubernetes/audit/audit.log` with
  `--audit-log-maxage`, `--audit-log-maxbackup` and
  `--audit-log-maxsize`, secrets encryption, restricted Pod Security
  Admission.
- **Kubelet serving certificates signed by the cluster** (D31):
  `serverTLSBootstrap: true`, and the API server checks the kubelet's
  certificate (`--kubelet-certificate-authority`), as the CIS Kubernetes
  benchmark asks. Otherwise each kubelet serves a self-signed certificate
  that nothing checks, and `kubectl exec`, `logs` and the metrics server
  talk to it blind. kubeadm does not approve these requests: the cluster
  runs an approver that checks the node name and addresses
  (`postfinance/kubelet-csr-approver`, proposed). Until a request is
  approved, `kubectl logs` and `exec` fail on that node.
- **Image mirror and image checks** (D32): Spéculaire, once it is ready
  (0.x today). Until then nodes pull from the registries. What the
  system sets when it is adopted (`docs/install.md` of Spéculaire):
  containerd's NRI on, `discard_unpacked_layers = false` (more space on
  `/var`), its mirror first in each registry's `hosts.toml`; under
  `enforce`, `required_plugins = ["speculaire"]` (R22). It runs as a unit
  or as its Helm chart: Q9.

No prior art found for Cluster API's kubeadm providers on NixOS (risk R9).

## Network

- **Cilium replaces kube-proxy** (D15): `skipPhases: [addon/kube-proxy]`
  in our kubeadm templates; Cilium `kubeProxyReplacement=true` with
  `k8sServiceHost` and `k8sServicePort` set to the control plane endpoint.
  containerd and the kubelet may still call `iptables` or `nftables`: keep
  the binaries, with the `nft` backend
  ([HARDENING](HARDENING.md#kernel-options)).
- **IPv4 only**: `ipv6.disable=1`, sshd `AddressFamily inet`, Cilium
  `ipv6.enabled=false`.
- Kernel: Cilium's eBPF requirements in our kernel options; BPF filesystem
  at `/sys/fs/bpf`.
- `rp_filter`: [HARDENING](HARDENING.md#reverse-path-filtering).
- systemd-networkd leaves Cilium's routes, rules and links alone:
  `ManageForeignRoutes=no`, `ManageForeignRoutingPolicyRules=no`,
  `ManageForeignNextHops=no`, and `lxc*`, `cilium_*`, `veth*`, `tmp*`
  unmanaged (the links: M4).
- **DNS**: systemd-resolved with the network's servers and no fallback
  servers (`services.resolved.settings.Resolve.FallbackDNS` empty,
  proposed), so systemd's built-in public resolvers are never used. kubelet reads
  `/run/systemd/resolve/resolv.conf`, the upstream servers, not the stub
  at `127.0.0.53`, which would loop through CoreDNS.
- **Bare metal network**: written by the installer as NoCloud
  `network-config`, from what the provider declares per machine. It must
  cover OVHcloud's vRack, link aggregation (bonding), VLANs, jumbo frames
  and static addresses, all in use (Q11). Most servers have two Mellanox
  cards of two ports each, bonded; some keep a public interface. The
  installer brings up the same network itself, to download the release.
- **MTU**: Cilium detects the uplink's MTU and subtracts WireGuard's
  overhead; the uplink's own MTU comes with the machine's network.
- IP forwarding on: waived in CIS ([SECURITY](SECURITY.md#cis-level-2)).
- **Traffic between nodes is encrypted by Cilium with WireGuard** (D27):
  `encryption.enabled=true`, `encryption.type=wireguard`. Cilium manages
  the keys and the `cilium_wg0` interface; the kernel's `WIREGUARD`
  module is in our kernel, UDP 51871 between nodes. Pod traffic is
  covered; traffic of host processes (kubelet to API server, etcd peers)
  is not by default, and stays on TLS. Strict mode, which drops
  unencrypted pod traffic, and node encryption: to verify, M4.
- **Firewall: Cilium's host firewall, no NixOS firewall** (D29):
  `networking.firewall.enable = false`, `nftables` kept for the tools that
  call it. The host firewall is Cilium's (`hostFirewall.enabled=true`);
  its policies (`CiliumClusterwideNetworkPolicy` with a `nodeSelector`),
  a default deny included, are the cluster's. With WireGuard and the
  kube-proxy replacement: to verify, M4. Until Cilium runs and policies
  exist, every port a node listens on is reachable: SSH, the kubelet,
  and on control plane nodes the API server and etcd, all authenticated
  (R20).

## Time

chrony with Network Time Security (D34): `services.chrony.enable`,
`enableNTS = true` (every server gets `nts`; NTS cookies kept in
`/var/lib/chrony`, chrony's `ntsdumpdir`), which replaces
systemd-timesyncd.

- Servers: `time.cloudflare.com`, `nts.netnod.se`, `ptbtime1.ptb.de`,
  `ptbtime2.ptb.de`, with `minsources 2`. OVHcloud's servers do not
  announce NTS (to verify, M4).
- NTS checks the servers' TLS certificates, which needs a roughly correct
  clock at boot: servers keep theirs in the hardware clock. Reaching the
  servers from OVHcloud (TCP 4460 for key exchange) and starting with a
  wrong hardware clock: to verify, M4.
Built so far: chrony with NixOS's default servers. NTS, our servers and
the wait below come with M4.

- A unit running `chronyc waitsync` orders `time-sync.target`;
  cloud-init's `runcmd` and kubelet start after it, since joining a
  cluster checks certificates. A node that never synchronises never
  joins, and is replaced.

## Observability

The node keeps its logs and states its health in files; agents of the
cluster, run as DaemonSets, ship and scrape them (D30). No agent is in
the system: they follow the cluster's versions, not the node's.

**What the system guarantees to the cluster's agents**: the paths below,
their rotation, and read access. Agents reading the host's `/proc` add
the `proc` group, whose number is fixed by the system
([HARDENING](HARDENING.md#proc)), to `supplementalGroups`. That they can
read under AppArmor and `hidepid`: to verify, M4.

**Logs**: Vector, as a DaemonSet of the cluster.

- It reads the journal (`/var/log/journal`, persistent), the audit log
  (`/var/log/audit`) and the API server's audit log
  (`/var/log/kubernetes/audit`) through read-only host mounts, and keeps
  its position in a host directory (`/var/lib/vector`), so that logs
  written before it starts, at boot or while it restarts, are shipped
  once it runs.
- journald: compressed, `SystemMaxUse` 2 GiB, half of `/var/log`'s size
  (Q5), `RateLimitBurst` at systemd's default. Container logs: by
  kubelet's `containerLogMaxSize` and `containerLogMaxFiles`
  ([Kubernetes](#kubernetes)).
- A kernel panic's log is saved in EFI variables (pstore) and read into
  the journal at the next boot by `systemd-pstore`, which NixOS enables
  (`nixos/modules/system/boot/systemd.nix:854`; D36).
- Lost: what is written after Vector's last read when a node dies, and
  between drain and deletion if Vector is stopped first (R19).
  DaemonSets are not evicted by a drain, so Vector runs until the
  machine is deleted.
- CIS's remote logging control is met by the cluster, not by the node
  ([SECURITY](SECURITY.md#cis-level-2)).

**Health**: Prometheus' node exporter, as a DaemonSet of the cluster
(that the clusters run it: to verify, M4).

- RAID: its `mdadm` collector reads `/proc/mdstat`.
- What only the node knows, written by a system unit at boot and every
  minute into `/var/lib/node-exporter/fok.prom`, read by the node
  exporter's textfile collector:

  | Metric | Source |
  |---|---|
  | `fok_release_info{release, kubernetes}` | `IMAGE_VERSION` in `/etc/os-release` |
  | `fok_secure_boot_enabled` | the `SecureBoot` EFI variable (where our keys are enrolled) |
  | `fok_pcr15_measured` | the initrd's PCR 15 check (bare metal, [SECURITY](SECURITY.md#disk-encryption)) |
  | `fok_tpm_present` | `/sys/class/tpm/tpm0` (bare metal) |

- Alerts on these are the cluster's. Secure Boot off on a machine that
  has our keys is a security event, not only a failure. A corrupted store
  panics the machine (D36); the panic's log is shipped if a later boot works,
  and stays in the EFI variables if none does.
- **Replacement on failure** (D30): node-problem-detector sets
  node conditions from the kernel log and the journal (`RaidDegraded`
  from the mdadm `PROGRAM` lines), and the `MachineHealthCheck` lists them
  in `unhealthyNodeConditions`, so Cluster API replaces the machine. This
  project publishes node-problem-detector's rules for those conditions
  with each release; the metrics above are for alerts, the conditions for
  replacement.

## Lifecycle

### Node data

Data on a node lives as long as the machine (D37): at most a week, since
every release replaces every machine, on bare metal by a reinstall that
wipes the array. Workloads keep their data on network storage through a
CSI driver; no local persistent volumes, and `emptyDir` is scratch.
etcd's data is rebuilt by each roll from the other members; snapshots off
the node and a tested restore are M8's.

### Updates

Machine replacement only (D12): every OS fix and Kubernetes patch is a new
release. Point the infrastructure machine template at it, and Cluster API
rolls the machines (control plane through the `KubeadmControlPlane`,
workers through `MachineDeployment`s). Our templates set
`nodeDrainTimeout` and `nodeVolumeDetachTimeout`; kubelet's graceful
shutdown covers reboots from the OVHcloud API. The cluster's operator
provides disruption budgets and `MachineHealthCheck`s.

Order of a roll: control plane first when the Kubernetes version changes
(version skew policy), then a canary `MachineDeployment`, then the other
workers. For an OS-only change, the canary goes first.

### Weekly release

- Every week: update `flake.lock` to the head of the NixOS stable branch
  (`nixos-26.11`), Kubernetes patch versions (automated pull requests),
  build, the nixpkgs tests of R24, vulnerability scan, NixOS tests (boot,
  CIS controls), the reproducibility check ([BUILD](BUILD.md#signing)),
  Cluster API end-to-end tests (create, reboot, join, roll, roll back,
  PXE install with a software TPM), closure size report, sign, publish.
  Out-of-band release for a critical advisory, within D38's targets.
- Each new NixOS release (May and November) is adopted within its first
  month: the previous one stops getting fixes one month after (R5).
- One system per supported Kubernetes minor and platform (bare metal,
  OpenStack): 6 amd64 systems a week with three minors, plus arm64 for
  development. A minor
  is supported once a stable Cilium is tested with it. That is 1.36 today:
  Cilium v1.20.6 tests 1.33 to 1.36, its main branch 1.37
  (`Documentation/network/kubernetes/compatibility.rst`). 1.37 and 1.38
  follow. The installer is built with the release.
- One tag per Kubernetes minor: `YYYYMMDD-v1.37.4k8s`. A second release
  the same day: `20261211.1-v1.37.4k8s`.

### Rollback

A rollback is a roll to an earlier release, with the same mechanism as an
update: point the machine template back, Cluster API replaces the machines.

- **Retention**: keep the last 4 weekly releases per Kubernetes minor and
  platform, in Glance and in object storage (store images, hash trees and
  signed ESP content), and never delete a release that a machine template
  still references. The number follows the support window (Q1).
- **What can be rolled back**:
  - An OS-only change (same Kubernetes version): always.
  - A Kubernetes patch version: kubeadm does not document downgrades;
    tested in CI before we rely on it (to verify, M5).
  - A Kubernetes minor version: not supported by kubeadm. Recovery is an
    etcd restore from the snapshots of M8.
- **Bare metal**: a rollback is a PXE reinstall with the earlier release,
  as long as a forward roll (R11).
- The decision to roll back belongs to the cluster operator; failing
  `MachineHealthCheck`s on the canary stop the roll.
