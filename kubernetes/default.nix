# Kubernetes of one minor: its release file, the package built from it, and the
# images its nodes hold, all pinned by hash.
{
  lib,
  pkgs,
  minor,
}:

let
  release = lib.importJSON ./${minor}.json;

  package =
    (pkgs.kubernetes.override {
      buildGoModule = pkgs."buildGo${lib.replaceStrings [ "_" ] [ "" ] release.go}Module";
      # Built from the package it is linked into, so of the same version.
      kubectl = pkgs.kubectl.override { kubernetes = package; };
    }).overrideAttrs
      (
        finalAttrs: old: {
          inherit (release) version;
          src = old.src.override {
            tag = "v${finalAttrs.version}";
            inherit (release) hash;
          };
        }
      );

  images = map (
    image:
    pkgs.dockerTools.pullImage {
      imageName = image.name;
      imageDigest = image.digest;
      finalImageTag = image.tag;
      hash = image.hash.${pkgs.go.GOARCH};
    }
  ) release.images;
in
{
  inherit release package images;
}
