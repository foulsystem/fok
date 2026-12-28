# Our kernel: nixpkgs' longterm package with our options, and the certificates
# of this system's modules in its image, so that it loads no other (D17).
# Each value and its source: docs/HARDENING.md#kernel-options.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (lib.kernel)
    freeform
    no
    unset
    yes
    ;
  inherit (pkgs.stdenv.hostPlatform) isAarch64 isx86_64;
  inherit (config.boot.kernelPackages) kernel rebuildImage;

  hardening = {
    ARCH_MMAP_RND_BITS = freeform (if isAarch64 then "33" else "32");
    BPF_JIT_ALWAYS_ON = yes;
    CGROUP_FAVOR_DYNMODS = yes;
    DEBUG_NOTIFIERS = yes;
    DEBUG_SG = yes;
    DEBUG_WX = yes;
    DEFAULT_MMAP_MIN_ADDR = freeform "65536";
    HIBERNATION = no;
    INIT_ON_FREE_DEFAULT_ON = yes;
    KEXEC = no;
    KEXEC_FILE = no;
    KSTACK_ERASE = yes;
    # The kernel's own list, for a boot without `lsm=`. Lockdown is not in
    # `security.lsm`: the kernel starts it before it reads the command line.
    LSM = freeform (lib.concatStringsSep "," ([ "lockdown" ] ++ config.security.lsm));
    MODULE_SIG_FORCE = yes;
    # Legacy iptables tables; iptables-nft and Cilium do without.
    NETFILTER_XTABLES_LEGACY = no;
    PAGE_TABLE_CHECK = yes;
    PAGE_TABLE_CHECK_ENFORCED = yes;
    PROC_KCORE = no;
    RANDOMIZE_KSTACK_OFFSET_DEFAULT = yes;
    RESET_ATTACK_MITIGATION = yes;
    SLAB_MERGE_DEFAULT = no;
    # The bounds of arrays only: the other checks default to on with UBSAN,
    # and with UBSAN_TRAP each one stops the kernel. No module that fails
    # them on purpose.
    TEST_UBSAN = no;
    UBSAN = yes;
    UBSAN_BOOL = no;
    UBSAN_BOUNDS = yes;
    UBSAN_ENUM = no;
    UBSAN_TRAP = yes;
    ZERO_CALL_USED_REGS = yes;
  }
  // lib.optionalAttrs isAarch64 {
    ARM64_SW_TTBR0_PAN = yes;
    SHADOW_CALL_STACK = yes;
  }
  // lib.optionalAttrs isx86_64 {
    # debugfs stays built for RAS_CEC, which takes memory pages with corrected
    # errors out of use and depends on it, and refuses every file and mount.
    DEBUG_FS_ALLOW_NONE = yes;
    IA32_EMULATION = no;
    X86_INTEL_TSX_MODE_OFF = yes;
  };

  # What a node never needs, with the prefixes of the options nixpkgs sets
  # below each: an option whose parent is off fails the kernel's build.
  removed = {
    KEXEC = [
      "KEXEC_"
      "CRASH_DUMP"
      "PROC_VMCORE"
    ];

    # Ways into the kernel that no part of a node uses.
    ACPI_CONFIGFS = [ ];
    ACPI_TABLE_UPGRADE = [ ];
    ANDROID_BINDER_IPC = [ "ANDROID_BINDER" ];
    BINFMT_MISC = [ "BINFMT_MISC_" ];
    BLK_DEV_UBLK = [ ];
    CACHESTAT_SYSCALL = [ ];
    CHECKPOINT_RESTORE = [ "MEM_SOFT_DIRTY" ];
    DEVMEM = [
      "IO_STRICT_DEVMEM"
      "STRICT_DEVMEM"
    ];
    DEVPORT = [ ];
    EFI_CUSTOM_SSDT_OVERLAYS = [ ];
    HWPOISON_INJECT = [ ];
    KSM = [ ];
    LDISC_AUTOLOAD = [ ];
    LEGACY_PTYS = [ ];
    MPTCP = [
      "INET_MPTCP_DIAG"
      "MPTCP_"
    ];
    MTD_PHRAM = [ ];
    MTD_SLRAM = [ ];
    N_GSM = [ ];
    SECURITY_IPE = [ "IPE_" ];
    SECURITY_SELINUX = [ ];
    STACK_TRACER = [ ];
    STAGING = [ "STAGING_" ];
    SUNRPC_DEBUG = [ ];

    BT = [
      "BT_"
      "NVIDIA_SHIELD_FF"
    ];
    DRM_ACCEL = [ ];
    DRM_AMDGPU = [
      "DRM_AMD"
      "HSA_AMD"
    ];
    DRM_NOUVEAU = [
      "DRM_NOUVEAU_"
      "NOUVEAU_"
    ];
    DRM_RADEON = [ ];
    FIREWIRE = [ ];
    INPUT_JOYSTICK = [ "JOYSTICK_" ];
    MEDIA_SUPPORT = [
      "DVB_"
      "MEDIA_"
      "VIDEO_"
    ];
    RC_CORE = [
      "LIRC"
      "RC_"
    ];
    SOUND = [
      "SND_"
      "DRM_VC4_HDMI_CEC"
    ];
    USB4 = [ ];
    # A node is no USB device. With it go functionfs and gadgetfs.
    USB_GADGET = [
      "USB_DWC2_DUAL_ROLE"
      "USB_DWC3_DUAL_ROLE"
      "U_SERIAL_CONSOLE"
    ];
    USB_STORAGE = [ ];
    WIRELESS = [
      "CFG80211_"
      "MAC80211_"
    ];
    WLAN = [
      "ATH"
      "B43_"
      "BRCMFMAC_"
      "HOSTAP_"
      "IPW2"
      "MT798"
      "RT2800"
      "RTL8XXXU_"
      "RTW88"
    ];

    # Protocols no part of a node speaks. Any process makes the kernel load
    # the module of a socket family by opening a socket of it.
    "6LOWPAN" = [ ];
    AF_KCM = [ ];
    AF_RXRPC = [ ];
    ATM = [ "ATM_" ];
    CAN = [ "CAN_" ];
    IEEE802154 = [ ];
    IP_SCTP = [ ];
    LAPB = [ ];
    LLC2 = [ ];
    NFC = [ ];
    PHONET = [ ];
    RDS = [ ];
    SMC = [ ];
    TIPC = [ ];
    X25 = [ ];

    # Dial-up links and tunnels, mesh and ring networks, and Fibre Channel
    # over Ethernet. LIBFCOE takes every FCoE driver with it but Chelsio's.
    BATMAN_ADV = [ ];
    HSR = [ ];
    L2TP = [ "L2TP_" ];
    LIBFCOE = [ ];
    PPP = [ "PPP_" ];
    SCSI_CHELSIO_FCOE = [ ];
    SLIP = [ "SLIP_" ];

    # Every filesystem but the system's own (ext4, XFS, vfat, EROFS), the
    # config drive's (ISO 9660), and those volumes come on: overlay, FUSE,
    # the NFS client, Ceph and 9P.
    ADFS_FS = [ ];
    AFFS_FS = [ ];
    AFS_FS = [ ];
    BEFS_FS = [ ];
    BFS_FS = [ ];
    BTRFS_FS = [ "BTRFS_FS_" ];
    CIFS = [ "CIFS_" ];
    CODA_FS = [ ];
    CRAMFS = [ ];
    DLM = [ ];
    ECRYPT_FS = [ ];
    EXFAT_FS = [ ];
    # The ext4 driver mounts ext2 once this one is gone.
    EXT2_FS = [ "EXT2_FS_" ];
    F2FS_FS = [ "F2FS_FS_" ];
    GFS2_FS = [ ];
    HFSPLUS_FS = [ ];
    HFS_FS = [ ];
    HPFS_FS = [ ];
    JFFS2_FS = [ ];
    JFS_FS = [ "JFS_" ];
    MINIX_FS = [ ];
    MSDOS_FS = [ ];
    NFSD = [
      "NFSD_"
      "NFS_LOCALIO"
    ];
    NILFS2_FS = [ ];
    NTFS3_FS = [ "NTFS3_" ];
    # Old name of NTFS3_FS, which it selects.
    NTFS_FS = [ "NTFS_FS_" ];
    OCFS2_FS = [ "OCFS2_" ];
    OMFS_FS = [ ];
    ORANGEFS_FS = [ ];
    QNX4FS_FS = [ ];
    QNX6FS_FS = [ ];
    ROMFS_FS = [ ];
    SMB_SERVER = [ ];
    SQUASHFS = [ "SQUASHFS_" ];
    UBIFS_FS = [ "UBIFS_FS_" ];
    UDF_FS = [ ];
    UFS_FS = [ ];
    VBOXSF_FS = [ ];
    XENFS = [ ];
    ZONEFS_FS = [ ];
  }
  // lib.optionalAttrs isAarch64 {
    COMPAT = [
      "ARMV8_DEPRECATED"
      "COMPAT_"
      "CP15_BARRIER_EMULATION"
      "SETEND_EMULATION"
      "SWP_EMULATION"
    ];
    CORESIGHT = [ ];
    DEBUG_FS = [
      "CMA_DEBUGFS"
      "PRINTK_INDEX"
    ];
    # A test driver, which selects DEBUG_FS.
    GPIO_VIRTUSER = [ ];
    # A name left for a driver that is gone, which selects USB_GADGET.
    USB_EHCI_TEGRA = [ ];
  }
  // lib.optionalAttrs isx86_64 {
    BLK_DEV_FD = [ ];
    BLK_DEV_IO_TRACE = [ ];
    DRM_GMA500 = [ ];
    DRM_I915 = [ "DRM_I915_" ];
    DRM_XE = [ ];
    # With it goes X86_16BIT.
    MODIFY_LDT_SYSCALL = [ ];
    PROVIDE_OHCI1394_DMA_INIT = [ ];
    PUNIT_ATOM_DEBUG = [ ];
    X86_CPUID = [ ];
    X86_INTEL_TSX_MODE_AUTO = [ ];
    X86_IOPL_IOPERM = [ ];
    X86_MSR = [ ];
    X86_VSYSCALL_EMULATION = [ ];
    XFS_ONLINE_SCRUB_STATS = [ ];
  };

  # Modules modprobe refuses. Only qrtr is built, which Wi-Fi drivers of the
  # arm64 configuration select before we turn them off. The others are those
  # CIS names: the benchmark's checks read these lines, not the kernel.
  refused = [
    "atm"
    "can"
    "cramfs"
    "dccp"
    "firewire-core"
    "freevxfs"
    "hfs"
    "hfsplus"
    "jffs2"
    "qrtr"
    "rds"
    "sctp"
    "squashfs"
    "tipc"
    "udf"
    "usb-storage"
  ];

  orphans = lib.filter (
    name: lib.any (prefix: lib.hasPrefix prefix name) (lib.concatLists (lib.attrValues removed))
  ) (lib.attrNames kernel.commonStructuredConfig);

  target = if isAarch64 then "vmlinuz.efi" else kernel.target;
  image = rebuildImage {
    inherit target;
    inherit (config.system) modulesTree;
  };
in
{
  boot.kernelPackages = pkgs.linuxPackages_7_3;

  boot.kernelPatches = [
    {
      name = "fok";
      patch = null;
      structuredExtraConfig = lib.mapAttrs (_: lib.mkForce) (
        lib.genAttrs orphans (_: unset) // lib.mapAttrs (_: _: no) removed // hardening
      );
    }
  ];

  boot.kernelParams = [
    "lockdown=integrity"
    "module.sig_enforce=1"
    "ipv6.disable=1"
    "init_on_free=1"
    "page_alloc.shuffle=1"
    "slab_nomerge"
    "randomize_kstack_offset=on"
    "hash_pointers=always"
    "proc_mem.force_override=ptrace"
    "panic=10"
    "boot.panic_on_fail"
  ]
  ++ lib.optionals isx86_64 [
    "debugfs=off"
    "tsx=off"
  ];
  networking.enableIPv6 = false;

  # No `/bin/false` exists on NixOS: the load fails all the same, and the
  # path is the one the checks look for.
  boot.extraModprobeConfig = lib.concatMapStrings (name: ''
    install ${name} /bin/false
    blacklist ${name}
  '') refused;

  # NixOS takes the image of the kernel package, which knows no certificate.
  system.systemBuilderCommands = lib.mkAfter ''
    ln -sf ${image}/${target} $out/kernel
  '';
  boot.uki.settings.UKI.Linux = "${image}/${target}";
}
