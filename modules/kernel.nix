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
    BPF_JIT_ALWAYS_ON = yes;
    CGROUP_FAVOR_DYNMODS = yes;
    DEFAULT_MMAP_MIN_ADDR = freeform "65536";
    HIBERNATION = no;
    INIT_ON_FREE_DEFAULT_ON = yes;
    KEXEC = no;
    KEXEC_FILE = no;
    # Legacy iptables tables; iptables-nft and Cilium do without.
    NETFILTER_XTABLES_LEGACY = no;
    PROC_KCORE = no;
    RANDOMIZE_KSTACK_OFFSET_DEFAULT = yes;
    SLAB_MERGE_DEFAULT = no;
  }
  // lib.optionalAttrs isx86_64 { IA32_EMULATION = no; };

  # What a node never needs, with the prefixes of the options nixpkgs sets
  # below each: an option whose parent is off fails the kernel's build.
  removed = {
    KEXEC = [
      "KEXEC_"
      "CRASH_DUMP"
      "PROC_VMCORE"
    ];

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

    IP_SCTP = [ ];
    RDS = [ ];
    TIPC = [ ];

    CRAMFS = [ ];
    F2FS_FS = [ "F2FS_FS_" ];
    HFSPLUS_FS = [ ];
    HFS_FS = [ ];
    JFFS2_FS = [ ];
    JFS_FS = [ "JFS_" ];
    NTFS3_FS = [ "NTFS3_" ];
    # Old name of NTFS3_FS, which it selects.
    NTFS_FS = [ "NTFS_FS_" ];
    OCFS2_FS = [ "OCFS2_" ];
    UBIFS_FS = [ "UBIFS_FS_" ];
    UDF_FS = [ ];
  }
  // lib.optionalAttrs isAarch64 {
    COMPAT = [
      "ARMV8_DEPRECATED"
      "COMPAT_"
      "CP15_BARRIER_EMULATION"
      "SETEND_EMULATION"
      "SWP_EMULATION"
    ];
  }
  // lib.optionalAttrs isx86_64 {
    DRM_GMA500 = [ ];
    DRM_I915 = [ "DRM_I915_" ];
    DRM_XE = [ ];
  };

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
    "debugfs=off"
    "hash_pointers=always"
    "proc_mem.force_override=ptrace"
    "panic=10"
    "boot.panic_on_fail"
  ]
  ++ lib.optionals isx86_64 [
    "vsyscall=none"
    "tsx=off"
  ];
  networking.enableIPv6 = false;

  # NixOS takes the image of the kernel package, which knows no certificate.
  system.systemBuilderCommands = lib.mkAfter ''
    ln -sf ${image}/${target} $out/kernel
  '';
  boot.uki.settings.UKI.Linux = "${image}/${target}";
}
