# Hardening

Kernel options, command line, sysctls and `/proc` of every node. Values
taken one by one from the Kernel Self Protection Project (KSPP),
`kernel-hardening-checker`, the DISA Anduril NixOS STIG, nix-mineral, the
NixOS wiki, Cilium's requirements and our Fedora CoreOS node image, each
with its source in a comment in our modules; none of them imported as a
module (D24, [RESEARCH](RESEARCH.md#hardening-sources)). How the kernel is
built and its modules signed: [BUILD](BUILD.md#kernel). The other
controls (Secure Boot, disk encryption, AppArmor, CIS, audit):
[SECURITY](SECURITY.md). Decision numbers (D1, D2, ...) refer to
[DECISIONS.md](DECISIONS.md), risks and questions (R, Q) to
[RISKS.md](RISKS.md).

Values known to break a node are listed with the reason they are not
used (risk R15).

## Kernel options

Set through `structuredExtraConfig` on nixpkgs' kernel. Besides these,
what a node never needs is not built: sound, wireless, most graphics,
most file systems, Thunderbolt, FireWire, Bluetooth.

| Option | Value | Why |
|---|---|---|
| `BPF_JIT_ALWAYS_ON` | y | nixpkgs leaves it off (`common-config.nix:298`); Cilium needs the JIT anyway, and no interpreter means no interpreter gadgets |
| `HIBERNATION`, `PROC_KCORE` | n | KSPP. Lockdown `integrity` blocks hibernation; `/proc/kcore` only under `confidentiality`. Off removes the code. `LEGACY_TIOCSTI` is already n in nixpkgs since 6.2 (`common-config.nix:1485`) |
| `KEXEC`, `KEXEC_FILE` | n | KSPP. No kdump on nodes: a crashed node is replaced. Removes `kernel.kexec_load_disabled` with it, so `security.protectKernelImage` is not used |
| `IA32_EMULATION`, `COMPAT` | n | KSPP. Breaks 32-bit container images (`linux/386`): none expected |
| `INIT_ON_FREE_DEFAULT_ON`, `SLAB_MERGE_DEFAULT=n`, `DEFAULT_MMAP_MIN_ADDR=65536`, `RANDOMIZE_KSTACK_OFFSET_DEFAULT` | | KSPP, same as the cmdline, so that the default is safe |
| `CGROUP_FAVOR_DYNMODS` | y | Our Fedora CoreOS node image: container starts otherwise serialize on a cgroup lock |
| `USER_NS`, `IO_URING`, `INET_DIAG`, `KPROBES`, `FTRACE`, `KALLSYMS`, `MODULES`, `BPF_SYSCALL` | kept | Kubernetes user namespaces, workloads (Q6), Cilium's socket load balancer, eBPF tracing (Cilium, Tetragon), module loading after boot |
| `WIREGUARD`, `DM_VERITY`, `EROFS_FS` | kept, as modules | Cilium's encryption between nodes ([ARCHITECTURE](ARCHITECTURE.md#network)); the store image ([SECURITY](SECURITY.md#store-integrity)) |
| `STATIC_USERMODEHELPER` | kept off | Needs a helper binary we do not have; waived |
| `CFI_CLANG`, `RANDSTRUCT` | later | Need a Clang-built kernel; nixpkgs builds with GCC |

kubeadm's preflight checks a list of options (`system-validators`):
every one of them stays.

## Command line

In the signed stub, so that nothing on the machine changes it:

| Argument | Why | Note |
|---|---|---|
| `lockdown=integrity` | No unsigned modules or kexec, no `/dev/mem`, no hibernation | Not `confidentiality`: it also blocks kprobes, tracefs and BPF reads of kernel memory (Tetragon, Falco, bpftrace); on our Fedora CoreOS image it stopped systemd's `RestrictFileSystems=` and `systemd-nsresourced`. Cilium's datapath uses none of what `integrity` blocks: boot test |
| `module.sig_enforce=1` | D17 | |
| `audit=1 audit_backlog_limit=8192` | CIS, STIG | |
| `ipv6.disable=1` | D15 | |
| `init_on_free=1 page_alloc.shuffle=1 slab_nomerge randomize_kstack_offset=on` | KSPP | `init_on_alloc` is nixpkgs' default. Memory bandwidth cost: to measure |
| `vsyscall=none` (amd64) | KSPP | |
| `debugfs=off`, `hash_pointers=always` | KSPP | Cilium uses no debugfs (to verify with our tools); `hash_pointers=` on 6.18: to verify |
| `lsm=` with AppArmor | D5 | Written by NixOS from `security.lsm`, which `security.apparmor` fills; the exact list asserted on the built system |
| `storehash=<root hash>` | D26 | Added by the publishing job after the store image is built ([SECURITY](SECURITY.md#store-integrity)) |
| `proc_mem.force_override=ptrace` | KSPP asks `never` | `ptrace` keeps debuggers working in debug containers |
| `systemd.tpm2_measured_os=1`, `boot.panic_on_fail` | [SECURITY](SECURITY.md#disk-encryption) | Bare metal |
| `efi=disable_early_pci_dma iommu=force iommu.strict=1 iommu.passthrough=0 intel_iommu=on amd_iommu=force_isolation` | DMA from a device only where the IOMMU allows it, from the first instruction | Bare metal only (OVHcloud's virtual machines have no virtual IOMMU). Strict mode slows fast network cards: measure on a 25 Gb/s card before adopting; NVIDIA to check later |
| `mitigations=auto` (default), SMT on | | `nosmt` halves the threads; revisit for untrusted multi-tenant workloads |
| No `panic=` | | kubelet requires `kernel.panic=10` (sysctl below) |

## sysctls

Every node:

| sysctl | Value | Source | Note |
|---|---|---|---|
| `net.core.bpf_jit_enable` | 1 | Cilium requires the JIT | Fixed by `BPF_JIT_ALWAYS_ON=y`; Cilium writes 1 itself |
| `kernel.unprivileged_bpf_disabled` | 1 | KSPP | Kernel default is 2; 1 cannot be undone until reboot. No pod needs unprivileged BPF |
| `net.core.bpf_jit_harden` | 2, or 0 | KSPP: 2 | 2 also blinds Cilium's programs (CPU, program size, no JIT symbols in traces). 1 protects nothing here, since only privileged code loads programs. Q7; 0 is a waiver |
| `kernel.kptr_restrict` | 2 | KSPP (STIG and nixpkgs: 1) | Root's tools (bpftool, perf, Tetragon) lose kernel symbols |
| `kernel.dmesg_restrict` | 1 | CIS, KSPP | |
| `kernel.yama.ptrace_scope` | 2 | KSPP asks 3 | 3 forbids root too, permanently: no debugger in debug containers, no CRIU |
| `kernel.io_uring_disabled`, `kernel.io_uring_group` | 1, the number of an `io_uring` group fixed in our system | kernel-hardening-checker asks 2 | Q6: only members of that group (or `CAP_SYS_ADMIN`) create io_uring instances; a pod that needs it (PostgreSQL's `io_method=io_uring`) adds the group to `securityContext.supplementalGroups`. With `hostUsers: false` the group must map into the pod's user namespace: to verify |
| `kernel.perf_event_paranoid` | 3 | KSPP | Privileged agents (Cilium, Hubble) unaffected |
| `kernel.sysrq` | 0 | kernel-hardening-checker | systemd's default is 16 |
| `kernel.warn_limit`, `kernel.oops_limit` | 100 | kernel-hardening-checker | KSPP's 1 would let one driver warning reboot a node |
| `kernel.panic` 10, `kernel.panic_on_oops` 1, `vm.overcommit_memory` 1, `vm.panic_on_oom` 0, `kernel.keys.root_maxkeys` 1000000, `kernel.keys.root_maxbytes` 25000000 | exact | kubelet `protectKernelDefaults` (CIS Kubernetes) | kubelet refuses to start with other values (`pkg/kubelet/cm/container_manager_linux.go:497-504`) |
| `vm.unprivileged_userfaultfd` | 0 | KSPP | Kernel default; asserted |
| `vm.mmap_rnd_bits`, `vm.mmap_rnd_compat_bits` | the architecture's maximum: 32 and 16 on amd64 | KSPP | NixOS sets them (`nixos/modules/config/sysctl.nix:70-96`); asserted |
| `vm.mmap_min_addr` | 65536 | KSPP | |
| `dev.tty.ldisc_autoload` | 0 | KSPP | No loading of line discipline modules on demand |
| `dev.tty.legacy_tiocsti` | 0 | KSPP | No keystroke injection into a parent terminal (`TIOCSTI`); nixpkgs builds `LEGACY_TIOCSTI=n` since 6.2 (`common-config.nix:1485`) |
| `fs.protected_fifos`, `fs.protected_regular` | 2 | KSPP | systemd sets 1. Test with kubelet volume directories |
| `fs.protected_symlinks`, `fs.protected_hardlinks` | 1 | CIS, KSPP | |
| `fs.suid_dumpable` | 0 | CIS | No core dumps |
| `kernel.randomize_va_space` | 2 | CIS, STIG | |
| `user.max_user_namespaces` | default | | 0 breaks pods with `hostUsers: false`. containerd's default seccomp profile allows `unshare` and `clone` of namespaces only with `CAP_SYS_ADMIN`, and kubelet `seccompDefault: true` applies it to every pod |
| `kernel.modules_disabled` | 0 | | Cilium and containerd make the kernel load modules after boot (`vxlan`, `cls_bpf`, `xt_*`, `overlay`); `security.lockKernelModules` locks before Cilium runs. Integrity comes from signatures (D17). Lock later, once those are built in, behind a Cilium test |
| `net.ipv4.ip_forward` | 1 | kubeadm preflight | CIS waiver |
| `accept_redirects`, `secure_redirects`, `send_redirects`, `accept_source_route` 0; `log_martians`, `icmp_echo_ignore_broadcasts`, `icmp_ignore_bogus_error_responses`, `tcp_syncookies` 1 | | CIS | |
| `rp_filter` | per interface (below) | | |

Not set, though some of our sources do: `drop_gratuitous_arp` (breaks
address failover and Cilium's L2 announcements), `tcp_sack=0`
(throughput), `bpf_jit_enable=0` (Cilium), `ip_forward=0` (Kubernetes),
`kernel.kexec_load_disabled` (no kexec in the kernel).

## Reverse path filtering

The kernel uses the higher of `conf.all` and
the interface's value, and Cilium sets `conf.all` to 0 at start and every
10 minutes after (`pkg/datapath/linux/sysctl/cell.go:65-69`; Cilium
commit to pin, to verify), and 0 on
its own interfaces.

| Interfaces | `rp_filter` | Why |
|---|---|---|
| `all` | 0 | Cilium forces it; anything higher overrides the per-interface values |
| `default`, uplinks | 2 (loose) | Spoofed sources dropped; asymmetric routes allowed (several interfaces, NodePort replies) |
| `lxc*`, `cilium_*` | 0 | Cilium's datapath redirects packets a check would drop |

- Cilium's Helm chart writes these lines into the host's `/etc/sysctl.d`
  from a privileged, unconfined init container (`sysctlfix`). We ship
  the same file in the system and set `sysctlfix.enabled=false`.
- NixOS's firewall would add its own reverse path check on every
  interface, pods' included (`networking.firewall.checkReversePath`,
  default `loose`): the firewall is off on nodes (D29), the sysctls
  above do the job.
- CIS asks for 1 on `all` and `default`: waived, like forwarding.

## `/proc`

Mounted `hidepid=invisible` with a `proc` group of fixed
number (`boot.specialFileSystems."/proc".options`), so an unprivileged
host user sees only its own processes, their arguments and environment
included. Since Linux 5.8 each `/proc` mount has its own options, so
containers' `/proc` is unaffected. NixOS removed its
`security.hideProcessInformation` module because "the underlying
machinery is broken when using cgroups-v2"
(`nixos/modules/rename.nix:143-146`): a boot test decides; host services that read other
processes join the group, and a monitoring agent reading the host's
`/proc` needs it too.

## Checks

`kernel-hardening-checker` (`a13xp0p0v/kernel-hardening-checker`, in
nixpkgs) reads the kernel configuration at build time, and the command
line and sysctls of a booted test node after Cilium has run (Cilium
writes some), as JSON. Every failed check is either fixed or listed with
its reason in `kernel-waivers.toml`; a failure not listed, or a waiver
that no longer fails, breaks the build. Its exit code does not reflect
failures (to verify), hence the JSON. The same test asserts the values above that it
does not cover (`rp_filter`, `/proc` options, lockdown mode in
`/sys/kernel/security/lockdown`).
