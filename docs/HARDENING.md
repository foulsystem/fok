# Hardening

Kernel options, command line, sysctls, `/proc`, module loading,
mount options and services of every node. Values
taken one by one from the Kernel Self Protection Project (KSPP),
`kernel-hardening-checker`, the DISA Anduril NixOS STIG, nix-mineral, the
NixOS wiki, Cilium's requirements and our Fedora CoreOS node image, each
with its source in the tables below; none of them imported as a
module (D24, [RESEARCH](RESEARCH.md#hardening-sources)). How the kernel is
built and its modules signed: [BUILD](BUILD.md#kernel). The other
controls (Secure Boot, disk encryption, AppArmor, CIS, audit):
[SECURITY](SECURITY.md).

Values known to break a node are listed with the reason they are not
used (risk R15). When adding a value, name its source in the table.

Built so far: the kernel options, the command line but for the rows of M3
and M6, the sysctls, `rp_filter`, the options of `/proc`, IPE in `lsm=`
without a policy, the [mounts](#executable-mounts), the
[services](#services) and the [checks](#checks). IPE's policy comes with
M3.

## Kernel options

Set through `structuredExtraConfig` on nixpkgs' kernel. Besides these,
what a node never needs is not built (`removed` in `modules/kernel.nix`):

- hardware: sound, media, infrared, wireless, most graphics,
  accelerators, joysticks, Thunderbolt, FireWire, Bluetooth, USB storage,
  and the node as a USB device;
- every filesystem but the system's own (ext4, XFS, vfat, EROFS), the
  config drive's (ISO 9660), and those volumes come on: overlay, FUSE with
  virtiofs, the NFS client, Ceph and 9P. Btrfs, SquashFS, CIFS and the NFS
  server are among those gone, with all that CIS lists
  ([SECURITY](SECURITY.md#cis-level-2)). The ext4 driver mounts ext2;
- protocols: SCTP, RDS, TIPC, ATM, CAN, X.25, Phonet, IEEE 802.15.4, NFC,
  LLC2, KCM, SMC and RxRPC. Any process makes the kernel load the module
  of a socket family by opening a socket of it (Linux 7.3.10
  `net/socket.c:1656-1657`);
- links and networks: PPP with PPPoE and PPTP, SLIP, L2TP, HSR, BATMAN and
  Fibre Channel over Ethernet. VSOCK (virtual machines), Open vSwitch
  (other CNIs), InfiniBand (RDMA) and Fibre Channel stay;
- the ways into the kernel of the table's last rows.

modprobe refuses one module that is built, `qrtr`: Wi-Fi drivers of the
arm64 configuration select it before we turn them off. It also refuses
the modules CIS names, which are not built: the benchmark's checks read
modprobe's lines, not the kernel.

`tests/kernel.nix` holds the filesystems and the socket families the
kernel can mount or load: one more, after an update of nixpkgs, fails it.

| Option | Value | Why |
|---|---|---|
| `BPF_JIT_ALWAYS_ON` | y | nixpkgs leaves it off (`pkgs/os-specific/linux/kernel/common-config.nix:298`); Cilium needs the JIT anyway, and no interpreter means no interpreter gadgets |
| `HIBERNATION`, `PROC_KCORE` | n | KSPP. Lockdown `integrity` blocks hibernation; `/proc/kcore` only under `confidentiality`. Off removes the code. `LEGACY_TIOCSTI` is already n in nixpkgs since 6.2 (`pkgs/os-specific/linux/kernel/common-config.nix:1482`) |
| `KEXEC`, `KEXEC_FILE` | n | KSPP. No kdump on nodes: a crashed node is replaced, and its panic log is kept in pstore (D36). Removes `kernel.kexec_load_disabled` with it, so `security.protectKernelImage` is not used |
| `PSTORE`, `EFI_VARS_PSTORE` | y | nixpkgs' default (`pkgs/os-specific/linux/kernel/common-config.nix:1277-1278`); the panic log of D36 (in EFI variables under OVMF and OVHcloud firmware: to verify, M3, M6) |
| `IA32_EMULATION` (amd64), `COMPAT` | n | KSPP. Breaks 32-bit container images (`linux/386`, `linux/arm`): none expected |
| `INIT_ON_FREE_DEFAULT_ON`, `SLAB_MERGE_DEFAULT=n`, `DEFAULT_MMAP_MIN_ADDR=65536`, `RANDOMIZE_KSTACK_OFFSET_DEFAULT`, `MODULE_SIG_FORCE`, `LSM`, `X86_INTEL_TSX_MODE_OFF` (amd64) | | KSPP, same as the cmdline, so that the default is safe. `LSM` is `lockdown` then the list of `lsm=` |
| `UBSAN`, `UBSAN_BOUNDS`, `UBSAN_TRAP` | y | KSPP. An index outside its array stops the kernel, where it would have read or written beside the array. The kubelet asks `kernel.panic_on_oops=1`, so the node then reboots. The bounds only: `UBSAN_BOOL` and `UBSAN_ENUM`, on by default with `UBSAN`, are off |
| `KSTACK_ERASE` | y | KSPP. The kernel wipes its stack at the end of each system call; its help gives 1% on a kernel build (Linux 7.3.10 `security/Kconfig.hardening:88-107`) |
| `ZERO_CALL_USED_REGS`, `PAGE_TABLE_CHECK`, `PAGE_TABLE_CHECK_ENFORCED`, `DEBUG_NOTIFIERS`, `DEBUG_SG`, `DEBUG_WX` | y | KSPP |
| `ARCH_MMAP_RND_BITS` | 32 (amd64), 33 (arm64) | KSPP: the most the architecture has. Programs built with the sanitizers of an old LLVM do not start under it: MemorySanitizer runs itself again without randomisation only since `llvm/llvm-project` `58f7251820b`, March 2024 |
| `RESET_ATTACK_MITIGATION` | y | KSPP. The kernel asks the firmware to wipe the memory at the next boot (Linux 7.3.10 `drivers/firmware/efi/libstub/tpm.c:29`). Nothing on the node withdraws the request at shutdown, so the firmware wipes at every boot, which may add time to a server's boot (to verify, M6) |
| `ARM64_SW_TTBR0_PAN`, `SHADOW_CALL_STACK` (arm64) | y | kernel-hardening-checker |
| `DEBUG_FS` | n (arm64) | KSPP. On amd64 it stays built for `RAS_CEC`, which takes memory pages with corrected errors out of use and depends on it (Linux 7.3.10 `drivers/ras/Kconfig:36`); `DEBUG_FS_ALLOW_NONE` then refuses every file and mount (`fs/debugfs/inode.c:38,368,907`) |
| `CGROUP_FAVOR_DYNMODS` | y | Our Fedora CoreOS node image: container starts otherwise serialize on a cgroup lock |
| `USER_NS`, `IO_URING`, `INET_DIAG`, `KPROBES`, `FTRACE`, `KALLSYMS`, `MODULES`, `BPF_SYSCALL` | kept | Kubernetes user namespaces, workloads (Q6), Cilium's socket load balancer, eBPF tracing (Cilium, Tetragon), module loading after boot |
| `WIREGUARD`, `DM_VERITY`, `EROFS_FS` | kept, as modules | Cilium's encryption between nodes ([ARCHITECTURE](ARCHITECTURE.md#network)); the store image ([SECURITY](SECURITY.md#store-integrity)) |
| `XFS_FS`, `NFS_FS`, `ISCSI_TCP`, `BLK_DEV_RBD`, `BLK_DEV_NBD`, `DM_CRYPT` | kept, as modules | Storage drivers (CSI) mount network volumes with them (D37) |
| `NETFILTER_XTABLES_LEGACY` | n | nixpkgs' default on 7.3. Legacy iptables, ebtables and arptables tables are not built; `xt_*` and `NFT_COMPAT` stay for `iptables-nft` and Cilium |
| `STATIC_USERMODEHELPER` | kept off | Needs a helper binary we do not have; waived |
| `CFI_CLANG`, `ARM64_BTI_KERNEL` | not set | Need a Clang-built kernel; nixpkgs builds with GCC |
| `RANDSTRUCT` | not set | BTF, which Cilium's programs need, cannot be built with it (Linux 7.3.10 `lib/Kconfig.debug:401`) |
| `DEVMEM`, `DEVPORT`, `X86_MSR`, `X86_CPUID`, `X86_IOPL_IOPERM`, `MODIFY_LDT_SYSCALL`, `X86_VSYSCALL_EMULATION`, `ACPI_TABLE_UPGRADE`, `ACPI_CONFIGFS`, `EFI_CUSTOM_SSDT_OVERLAYS`, `LDISC_AUTOLOAD`, `LEGACY_PTYS`, `N_GSM`, `STAGING`, `STACK_TRACER`, `HWPOISON_INJECT`, `MTD_PHRAM`, `MTD_SLRAM`, `SECURITY_SELINUX`, `SUNRPC_DEBUG`, `BLK_DEV_IO_TRACE`, `BLK_DEV_FD`, `PROVIDE_OHCI1394_DMA_INIT`, `PUNIT_ATOM_DEBUG`, `CORESIGHT` | n | kernel-hardening-checker, and what selects debugfs. Lockdown already refuses several to a process; off removes the code. Without `X86_MSR`, tools that read a processor's registers from a pod (`turbostat`, `rdmsr`) do not work |
| `BINFMT_MISC`, `KSM`, `MPTCP`, `CHECKPOINT_RESTORE`, `BLK_DEV_UBLK`, `CACHESTAT_SYSCALL`, `ANDROID_BINDER_IPC` | n | kernel-hardening-checker. What workloads lose: images of another architecture run through QEMU, memory shared between virtual machines (KubeVirt), Multipath TCP, the checkpoint of a container, block devices served from user space |

What the checker asks and we keep, each with its reason:
`tests/checkers/kernel.toml` ([Checks](#checks)).

kubeadm's preflight checks a list of options (`system-validators`):
every one of them stays.

## Command line

In the signed unified kernel image (D7). What happens when a boot entry
or iPXE passes another one: [ARCHITECTURE](ARCHITECTURE.md#boot).

| Argument | Why | Note |
|---|---|---|
| `lockdown=integrity` | No unsigned modules or kexec, no `/dev/mem`, no hibernation | Not `confidentiality`: it also blocks kprobes, tracefs and BPF reads of kernel memory (Tetragon, Falco, bpftrace); on our Fedora CoreOS image it stopped systemd's `RestrictFileSystems=` and `systemd-nsresourced`. Cilium runs under `integrity` (`tests/cluster.nix`) |
| `module.sig_enforce=1` | D17 | |
| `audit=1 audit_backlog_limit=8192` | CIS, STIG | |
| `ipv6.disable=1` | D15 | |
| `init_on_free=1 page_alloc.shuffle=1 slab_nomerge randomize_kstack_offset=on` | KSPP | `init_on_alloc` is nixpkgs' default. Cost of `init_on_free`: [RESEARCH](RESEARCH.md#cost-of-init_on_free) |
| `tsx=off` (amd64) | kernel-hardening-checker | nixpkgs builds `X86_INTEL_TSX_MODE_AUTO` (`pkgs/os-specific/linux/kernel/common-config.nix:1613-1614`), which leaves Intel's transactional memory on where the processor is not known to be vulnerable. No workload is expected to need it |
| `debugfs=off` (amd64), `hash_pointers=always` | KSPP | Cilium runs without debugfs (`tests/cluster.nix`). arm64 does not build debugfs ([Kernel options](#kernel-options)) |
| `lsm=ipe,landlock,yama,apparmor,bpf` | D5, D40 | Written by NixOS from `security.lsm`, which `security.apparmor` and `modules/hardening.nix` fill (`nixos/modules/security/default.nix:11-45`); the list the kernel reports is asserted (`tests/kernel.nix`). Lockdown is an early security module, active whatever this list. IPE allows everything until it has a policy (Linux 7.3.10 `security/ipe/eval.c:332-336`) |
| `usrhash=<root hash>`, `systemd.verity_usr_data=`, `systemd.verity_usr_hash=`, `systemd.verity_usr_options=panic-on-corruption` | D26, D36 | nixpkgs adds the hash when it builds the unified kernel image from the store image ([SECURITY](SECURITY.md#store-integrity)); the device paths on bare metal only |
| `proc_mem.force_override=ptrace` | KSPP asks `never` | `ptrace` keeps debuggers working in debug containers |
| `boot.panic_on_fail` | D36 | A failure in the initrd panics, so `panic=10` reboots the machine |
| `systemd.tpm2_measured_os=1` | [SECURITY](SECURITY.md#disk-encryption) | Bare metal, M3 |
| `panic=10` | D36 | Applies in the initrd too, before sysctls do. Same value as kubelet's `kernel.panic` |
| `efi=disable_early_pci_dma iommu=force iommu.strict=1 iommu.passthrough=0 intel_iommu=on amd_iommu=force_isolation` | DMA from a device only where the IOMMU allows it, from the first instruction | Bare metal only (OVHcloud's virtual machines have no virtual IOMMU). Strict mode slows fast network cards: measured on a 25 Gb/s card before adopting (to verify, M6) |
| `mitigations=auto` (default), SMT on | | `nosmt` halves the threads; revisit for untrusted multi-tenant workloads |

Not set, though kernel-hardening-checker asks:

- `bdev_allow_write_mounted=0`, and `BLK_DEV_WRITE_MOUNTED=n` with it:
  no process could open a mounted block device for writing (Linux 7.3.10
  `block/bdev.c:907-917`). `resize2fs` does, even to grow a mounted
  filesystem (e2fsprogs 1.47.4 `resize/main.c:259,370`), and it is what
  the kubelet runs to grow an ext4 volume (Kubernetes v1.36.8
  `staging/src/k8s.io/mount-utils/resizefs_linux.go:71`). Run on our
  kernel with the argument: "Device or resource busy while opening
  /dev/vda".
- `pti=on`, `rodata=full`, `cfi=kcfi`: each with its reason in
  `tests/checkers/kernel.toml`.

## sysctls

Every node:

| sysctl | Value | Source | Note |
|---|---|---|---|
| `net.core.bpf_jit_enable` | 1 | Cilium requires the JIT | Fixed by `BPF_JIT_ALWAYS_ON=y`; Cilium writes 1 itself |
| `kernel.unprivileged_bpf_disabled` | 1 | KSPP | Kernel default is 2; 1 cannot be undone until reboot. No pod needs unprivileged BPF |
| `net.core.bpf_jit_harden` | 2 | KSPP | 2 also blinds Cilium's programs: more time in them, twice the size ([RESEARCH](RESEARCH.md#cost-of-bpf_jit_harden)), and no JIT symbols in traces. 1 protects nothing here, since only privileged code loads programs. 0 would be a waiver |
| `kernel.kptr_restrict` | 2 | KSPP (STIG and nixpkgs: 1) | Root's tools (bpftool, perf, Tetragon) lose kernel symbols |
| `kernel.dmesg_restrict` | 1 | CIS, KSPP | |
| `kernel.yama.ptrace_scope` | 2 | KSPP asks 3 | 3 forbids root too, permanently: no debugger in debug containers, no CRIU |
| `kernel.apparmor_restrict_unprivileged_unconfined` | 1 | CIS | Needs containers started from a profile with a name ([SECURITY](SECURITY.md#apparmor)) |
| `kernel.io_uring_disabled`, `kernel.io_uring_group` | 1, 390: our `io_uring` group | kernel-hardening-checker asks 2 | Q6: only members of that group (or `CAP_SYS_ADMIN`) create io_uring instances; what a pod needs for it is [below](#what-two-of-them-ask-of-pods). nixpkgs keeps the numbers below 400 for fixed groups, and its own end at 327 (`nixos/modules/misc/ids.nix`) |
| `kernel.perf_event_paranoid` | 3 | KSPP | Privileged agents (Cilium, Hubble) unaffected |
| `kernel.sysrq` | 0 | kernel-hardening-checker | systemd's default is 16 |
| `kernel.warn_limit` | 100 | kernel-hardening-checker | KSPP's 1 would let one driver warning reboot a node. `oops_limit` is left alone: `panic_on_oops=1` already panics on the first oops |
| `kernel.panic` 10, `kernel.panic_on_oops` 1, `vm.overcommit_memory` 1, `vm.panic_on_oom` 0, `kernel.keys.root_maxkeys` 1000000, `kernel.keys.root_maxbytes` 25000000 | exact | kubelet `protectKernelDefaults` (CIS Kubernetes) | kubelet refuses to start with other values (`pkg/kubelet/cm/container_manager_linux.go:497-504`) |
| `vm.unprivileged_userfaultfd` | 0 | KSPP | Kernel default |
| `vm.mmap_rnd_bits` | the architecture's maximum: 32 on amd64, 33 on arm64 | KSPP | NixOS sets it (`nixos/modules/config/sysctl.nix:70-96`). `vm.mmap_rnd_compat_bits` exists only with `COMPAT`, which is off |
| `vm.mmap_min_addr` | 65536 | KSPP | |
| `dev.tty.ldisc_autoload` | 0 | KSPP | No loading of line discipline modules on demand |
| `dev.tty.legacy_tiocsti` | 0 | KSPP | No keystroke injection into a parent terminal (`TIOCSTI`); nixpkgs builds `LEGACY_TIOCSTI=n` since 6.2 (`pkgs/os-specific/linux/kernel/common-config.nix:1482`) |
| `fs.protected_fifos`, `fs.protected_regular` | 2 | KSPP | systemd sets 1. In the volumes of a pod: [below](#what-two-of-them-ask-of-pods) |
| `fs.protected_symlinks`, `fs.protected_hardlinks` | 1 | CIS, KSPP | |
| `fs.suid_dumpable` | 0 | CIS | No core dumps |
| `kernel.randomize_va_space` | 2 | CIS, STIG | |
| `user.max_user_namespaces` | default | | 0 breaks pods with `hostUsers: false`. containerd's default seccomp profile allows `unshare` and `clone` of namespaces only with `CAP_SYS_ADMIN`, and kubelet `seccompDefault: true` applies it to every pod |
| `kernel.modules_disabled` | 0 | | Cilium and containerd make the kernel load modules after boot (`vxlan`, `cls_bpf`, `xt_*`, `overlay`); `security.lockKernelModules` locks before Cilium runs. Integrity comes from signatures (D17). Lock later, once those are built in, behind a Cilium test |
| `net.ipv4.ip_forward` | 1 | kubeadm preflight | CIS waiver |
| `net.ipv4.conf.*`: `accept_redirects`, `secure_redirects`, `send_redirects`, `accept_source_route`, `route_localnet` 0; `log_martians` 1 | every interface | CIS, which asks for `all` and `default` | An interface that exists before systemd-sysctl runs keeps the kernel's values whatever `default` says, and the kernel sends redirects when either `all` or the interface says so. systemd applies a pattern to each interface, as it appears (`rules.d/99-systemd.rules.in:68-69`, v262.2) |
| `net.ipv4.icmp_echo_ignore_broadcasts`, `net.ipv4.icmp_ignore_bogus_error_responses`, `net.ipv4.tcp_syncookies` | 1 | CIS | Kernel defaults |
| `rp_filter` | per interface (below) | | |

Not set, though some of our sources do: `drop_gratuitous_arp` (breaks
address failover and Cilium's L2 announcements), `tcp_sack=0`
(throughput), `bpf_jit_enable=0` (Cilium), `ip_forward=0` (Kubernetes),
`kernel.kexec_load_disabled` (no kexec in the kernel).

The values are in `modules/hardening.nix`, kubelet's in
`modules/kubernetes.nix`, AppArmor's in `modules/apparmor.nix`. The cluster test reads every sysctl the system
sets back from the worker, once Cilium runs (`tests/cluster.nix`).

### What two of them ask of pods

Each case below is a pod of the cluster test (`tests/cluster.nix`).

- **`io_uring`**: a pod that needs it (PostgreSQL's
  `io_method=io_uring`) adds 390 to `securityContext.supplementalGroups`,
  and takes a seccomp profile that allows `io_uring_setup`,
  `io_uring_enter` and `io_uring_register`. containerd's default profile
  refuses them since 2.0 (`a48ddf4a2`; v2.4.1
  `contrib/seccomp/seccomp_default_test.go:9-15`), and kubelet
  `seccompDefault: true` gives that profile to every pod. With the group
  and without such a profile, or with the profile and without the group,
  the pod gets "Operation not permitted".
- **`io_uring` with `hostUsers: false`**: refused, whatever the pod's
  groups. The kernel reads the group in the initial user namespace (Linux
  7.3.10 `io_uring/io_uring.c:3224-3244`), and the kubelet gives such a
  pod 65536 identifiers of its own (Kubernetes v1.36.8
  `pkg/kubelet/userns/userns_manager.go:50`): the pod's 390 is another
  group on the host.
- **`fs.protected_regular`**: in a sticky directory that others can
  write, a process opens with `O_CREAT` only its own files and those of
  the directory's owner (Linux 7.3.10 `fs/namei.c:1416-1457`). An
  `emptyDir` on disk is not sticky (mode 0777, Kubernetes v1.36.8
  `pkg/volume/emptydir/empty_dir.go:51`): a second user of the pod appends
  to the file of the first. An `emptyDir` in memory is: its tmpfs keeps
  the kernel's default mode, 1777 (`empty_dir.go:318-341`, Linux 7.3.10
  `mm/shmem.c:5381`), and there the second user gets "Permission denied".
  systemd's value, 1, already refuses it, since everyone can write that
  directory; 2 adds the sticky directories only a group can write.

## Reverse path filtering

The kernel uses the higher of `conf.all` and
the interface's value, and Cilium sets `conf.all` to 0 at start and every
10 minutes after (`pkg/datapath/loader/base.go:301`,
`pkg/datapath/linux/sysctl/cell.go:65-69`, v1.20.6), and 0 on its own
interfaces.

| Interfaces | `rp_filter` | Why |
|---|---|---|
| `all` | 0 | Cilium forces it; anything higher overrides the per-interface values |
| `default`, uplinks | 2 (loose) | Spoofed sources dropped; asymmetric routes allowed (several interfaces, NodePort replies) |
| `lxc*`, `cilium_*` | 0 | Cilium's datapath redirects packets a check would drop |

- The system writes 2 for the pattern of every interface, then 0 for
  `lxc*` and `cilium_*`: of the patterns that match an interface,
  systemd-sysctl applies the last (systemd v262.2
  `src/sysctl/sysctl.c:215-236`), and NixOS writes them in the order of
  their names. udev runs it again for each new interface
  (`rules.d/99-systemd.rules.in:68-69`), so a pod's interface gets its 0
  when it appears. `all` and `default` are written in full, which no
  pattern changes.
- Cilium's Helm chart writes the 0 of `all`, `lxc*` and `cilium_*` into
  the host's `/etc/sysctl.d` from a privileged init container
  (`sysctlfix`, `tools/sysctlfix/main.go:27-49`). The system holds them,
  so a cluster sets `sysctlfix.enabled=false`.
- Read back from the worker of the cluster test, with Cilium running and
  `sysctlfix` off: 0 on `all`, `cilium_host`, `cilium_net`,
  `cilium_vxlan` and `lxc_health`; 2 on `default`, `eth0`, `eth1` and
  `lo`.
- NixOS's firewall would add its own reverse path check on every
  interface, pods' included (`networking.firewall.checkReversePath`,
  default `loose`): the firewall is off on nodes (D29), the sysctls
  above do the job.
- CIS asks for 1 on `all` and `default`: waived, like forwarding.

## `/proc`

Mounted `hidepid=invisible` with a `proc` group of fixed number, 391
(`boot.specialFileSystems."/proc".options`), so an unprivileged host user
sees only its own processes, their arguments and environment included.
The others are shown to a member of the group and to whoever may trace
them, root among them (Linux 7.3.10 `fs/proc/base.c:726-743`). Since
Linux 5.8 each `/proc` mount has its own options, so containers' `/proc`
is unaffected, and a pod with `hostUsers: false` still mounts its own
(`tests/cluster.nix`).

NixOS removed its `security.hideProcessInformation` module because "the
underlying machinery is broken when using cgroups-v2"
(`nixos/modules/rename.nix:143-146`). Not seen with systemd 262.2. Run
once on a node: logind opens the session of a user who logs in over SSH,
and that user's service manager starts. The node test keeps the rest: a
user added by cloud-init lists its own processes only, and no unit fails
(`tests/node.nix`). The cluster test forms its cluster as before.

No service of the system needs the group: one that reads other processes
would join it. Agents of the cluster reading the host's `/proc` add it to
`supplementalGroups` ([ARCHITECTURE](ARCHITECTURE.md#observability)).

## Module loading policy

D40, on top of module signatures (D17). IPE is in nixpkgs' kernel from
6.12 (`SECURITY_IPE`, `pkgs/os-specific/linux/kernel/common-config.nix:825`).
The policy, as chalkos writes it
(`chalkos-dev/chalkos` `modules/node/base/module-policy.nix:32-38`):

```
policy_name=fok policy_version=<year>.<month and day>.<release of the day>
DEFAULT action=ALLOW
DEFAULT op=KMODULE action=DENY
op=KMODULE boot_verified=TRUE action=ALLOW
op=KMODULE dmverity_roothash=sha256:<usrhash> action=ALLOW
```

- `policy_version` has three numbers of 16 bits (Linux 7.3.10
  `security/ipe/policy_parser.c:93-105`), so the release's date is split:
  `2026.1211.0` for `20261211`.
- `boot_verified=TRUE` allows modules from the initrd, part of the unified
  kernel image; the root hash allows the store
  image of this release only. A module signed by nixpkgs but taken from
  another release, or written to `/var`, is refused.
- Only kernel modules: executables are not restricted, since containers
  run programs from container images, outside the store.
- The root hash is known only once the store image is built, like
  `usrhash=`: the policy goes into the unified kernel image as an extra
  initrd, then is signed in CI with our node key (D40). chalkos
  reserves a fixed size for it in the archive, so that the signed policy
  replaces the text in place.
- The kernel checks that signature against its built-in and secondary
  keyrings, then the platform keyring, which holds the firmware's `db`
  (7.3.10 `security/ipe/policy.c:177-190`). chalkos relies on `db`, so it
  loads no policy without Secure Boot. We embed our node certificate in
  the kernel image, with the modules' own ([BUILD](BUILD.md#kernel)), so
  the policy loads everywhere, virtual machines included (to verify, M3).
  The price: the kernel would also accept a module signed with our node
  key; the policy still refuses it by origin.
- IPE is already in `lsm=`, next to AppArmor, without a policy
  ([Command line](#command-line)). To verify, M3:
  who can switch IPE to permissive (`CAP_MAC_ADMIN`) under
  `lockdown=integrity`, and the audit record that shows it; modules
  loaded as files (`finit_module` with in-kernel decompression of
  nixpkgs' compressed modules), since one passed through `init_module`
  has no file and the policy refuses it.

## Executable mounts

D41. A program runs from the store, or from the paths containers need.
chalkos mounts `/`, `/run`, `/dev` and `/dev/shm` `noexec`, and lets each
flavour declare the paths that run programs
(`chalkos-dev/chalkos` `modules/node/base/appliance.nix:21-72`).

| Mount | Options | Why |
|---|---|---|
| `/`, `/var`, `/home` | `nosuid,nodev,noexec` | Writable volumes ([ARCHITECTURE](ARCHITECTURE.md#disk-layout)); the store is mounted on its own, from the verified image |
| `/etc`, `/run`, `/dev`, `/dev/shm` | `nosuid,noexec` (and `nodev`, but on `/dev`) | The initrd and systemd mount them before `/etc/fstab` is read: `systemd-remount-fs.service` remounts them (`modules/hardening.nix`). NixOS cannot hold them in `fileSystems`: every volume's device is below `/dev`, which would have to be mounted before `/` |
| `/run/user/<uid>`, `/run/keys`, `/dev/hugepages` | `nosuid,nodev,noexec` | Each is a mount of its own, which the options of `/run` and `/dev` do not reach |
| `/var/lib/containerd` | exec, `suid` | Container images run programs, some set-user-ID |
| `/var/lib/cloud/instances` | exec | cloud-init runs only executable files, from `scripts` below it, Cluster API's `kubeadm` commands among them. Not `/var/lib/cloud/instance/scripts`: `instance` is a link cloud-init makes on first boot, and a mount below it would put a directory in its place |
| `/var/tmp/cloud-init` | exec | cloud-init's temporary programs. Without it `growpart` fails, and the user data's commands never run; udhcpc, the first DHCP client of nixpkgs' patch, runs a script from there (`cloudinit/net/dhcp.py:1013-1031`, 26.2). The mount makes it root's alone, where cloud-init would let every user write (`cloudinit/temp_utils.py:45-47`) |
| `/var/lib/kubelet` | exec, `dev` | Volumes of pods, `emptyDir` included, are bind mounts of this directory: a `noexec` here applies inside containers too. Block volumes need `dev` |
| `/opt/cni/bin` | exec | Cilium installs its plugin there ([ARCHITECTURE](ARCHITECTURE.md#kubernetes)) |
| `/run/wrappers` | exec, `suid` | NixOS's `sudo` and other set-user-ID wrappers (D28); NixOS mounts it as its own tmpfs |

Each other exception is a bind mount of the directory on itself with its own
options. `tests/disk-image.nix` and `tests/cluster.nix` compare the writable
mounts programs can run from with this list, and try a program in each
exception and in the directories around them. The root filesystems of
running containers, below `/run/containerd`, are not in it: containerd
mounts them. `noexec` does not stop a script given to an interpreter of the
store.

## Services

D42. Every systemd service our modules define or change names the
capabilities it can hold (`CapabilityBoundingSet=`), or is listed with the
reason it can hold them all. The check `service-capabilities`
(`tests/services.nix`) holds that list. It finds the services by the file
that defines them, and fails on one that is neither bounded nor listed, on
one that only names what it drops (`~`), and on a listed one that no
longer needs to be. Test services that break the rule prove the check
works. As chalkos does (`chalkos-dev/chalkos` `5d607e1b`
`nix/checks/hardening.nix:374-414`).

- Listed: containerd, the kubelet, sshd and cloud-init's four services.
  AppArmor confines them instead ([SECURITY](SECURITY.md#apparmor)).
- `fok-images`, the one other service of our own, holds no capability, and
  has the usual `ProtectSystem=`, `PrivateNetwork=` and system call
  filter.
- `systemd-remount-fs` and `user-runtime-dir@`, systemd's own, which we
  change, hold only what mounting and deleting a user's files take.

The services we do not touch keep what systemd and NixOS give them. The
cluster test prints `systemd-analyze security` in its log, to be read by
people: nothing compares it. It leaves out `Type=oneshot` services, such as
`fok-images` (systemd v262.2 `src/analyze/analyze-security.c:2410`).

## Checks

`kernel-hardening-checker` (`a13xp0p0v/kernel-hardening-checker`, in
nixpkgs) runs twice:

- at build, on the kernel's configuration and the system's command line,
  for both architectures (the check `kernel-hardening`). It judges the
  command line only next to a configuration
  (`kernel_hardening_checker/__init__.py:500`, v0.6.17.1);
- in the cluster test, on the sysctls of the worker once Cilium has run
  (Cilium writes some). CI boots no arm64 machine
  ([BUILD](BUILD.md#github-actions)): the sysctls are checked on amd64
  only.

`tests/checkers/kernel.toml` lists every check that fails, with the
architectures it fails on: `open`, neither fixed nor waived yet, or
`waived`, with its reason. A failure not listed, or a listed check that no
longer fails, breaks the build. `scripts/checkers.nu` compares the two
from the checker's JSON, since the checker exits 0 whatever it finds
(`kernel_hardening_checker/__init__.py:497-498`, `:510-511`). `open` is
empty, as M2 asks: a new failure is fixed or waived in the change that
brings it.

On amd64, seventeen of the waived entries are one parameter: the checker
wants `mitigations=auto,nosmt` (`kernel_hardening_checker/checks.py:742`),
or each of sixteen mitigations named (`:629-675`). We keep SMT on
([Command line](#command-line)).

What the checker does not cover is asserted by the tests themselves: the
lockdown mode and the security modules (`tests/kernel.nix`), every sysctl
the system sets ([sysctls](#sysctls)), `rp_filter` and the options of
`/proc` (`tests/cluster.nix`).
