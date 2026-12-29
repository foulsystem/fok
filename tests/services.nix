# Every service our modules define or change names the capabilities it can hold,
# or is listed here with the reason it can hold them all (D42).
{
  pkgs,
  system,
  inInitrd,
}:

let
  inherit (pkgs) lib;

  # systemd refuses to start these four without their AppArmor profile, which
  # lists their capabilities. The kernel looks at the bounding set first: a
  # capability missing there would not be in the log the tests read.
  profile = "Its AppArmor profile lists its capabilities";

  unbounded = {
    cloud-config = profile;
    cloud-final = profile;
    cloud-init = profile;
    cloud-init-local = profile;
    containerd = "It starts privileged containers, which hold every capability";
    kubelet = profile;
    sshd = "A user's session inherits the set, and sudo in it holds every capability";
  };

  # `~` names what a service drops: it keeps all the others, new ones included.
  # NixOS writes nothing for an empty list, and systemd's default is every
  # capability. A service we turn off holds none.
  isUnbounded =
    service:
    let
      set = lib.toList (service.serviceConfig.CapabilityBoundingSet or [ ]);
    in
    service.enable or true && (set == [ ] || lib.any (value: lib.hasPrefix "~" (lib.trim value)) set);

  ours = "${toString ../modules}/";
  servicesOf =
    option:
    let
      definitions = lib.filter (
        definition: lib.hasPrefix ours (toString definition.file)
      ) option.definitionsWithLocations;
      names = lib.concatMap (definition: lib.attrNames definition.value) definitions;
    in
    lib.getAttrs (lib.unique names) option.value;

  # What the services and the list disagree on.
  failures =
    list: services:
    let
      found = lib.attrNames (lib.filterAttrs (_: isUnbounded) services);
      listed = lib.attrNames list;
    in
    map (name: "${name} can hold every capability, and is not listed") (lib.subtractLists listed found)
    ++ map (name: "${name} is listed, and is bounded or not ours") (lib.subtractLists found listed);

  # Services that break the rule in each way, and some that follow it.
  broken = {
    dropping.serviceConfig.CapabilityBoundingSet = "~CAP_SYS_MODULE";
    droppingOne.serviceConfig.CapabilityBoundingSet = [
      "CAP_CHOWN"
      " ~CAP_SYS_MODULE"
    ];
    emptyList.serviceConfig.CapabilityBoundingSet = [ ];
    unset.serviceConfig = { };
  };
  bounded = {
    disabled = {
      enable = false;
      serviceConfig = { };
    };
    none.serviceConfig.CapabilityBoundingSet = "";
    one.serviceConfig.CapabilityBoundingSet = [ "CAP_CHOWN" ];
  };
  reasons = lib.mapAttrs (_: _: "listed");

  found = servicesOf system.options.systemd.services;
  foundInInitrd = servicesOf system.options.boot.initrd.systemd.services;
in
assert lib.length (failures { } (broken // bounded)) == lib.length (lib.attrNames broken);
assert failures (reasons broken) (broken // bounded) == [ ];
assert lib.length (failures (reasons bounded) bounded) == lib.length (lib.attrNames bounded);
# The services are found by the file that defines them: none would mean that
# this no longer works.
assert found ? kubelet;
assert lib.all (name: foundInInitrd ? ${name}) inInitrd;
pkgs.runCommand "service-capabilities"
  {
    failures = lib.concatLines (failures unbounded found ++ failures { } foundInInitrd);
  }
  ''
    if [ -n "$failures" ]; then
      echo "$failures"
      exit 1
    fi
    touch $out
  ''
