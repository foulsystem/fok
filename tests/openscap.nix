# Q10, tried once and not merged: OpenSCAP with ComplianceAsCode's draft CIS
# profile for Ubuntu 26.04 (docs/RESEARCH.md).
{ pkgs }:

rec {
  # nixpkgs' openscap does not build at our revision: its Python bindings do
  # not compile. The scan needs no binding, document or test. It needs the
  # probes nixpkgs leaves out for want of a library: partitions (blkid),
  # systemd units (dbus) and processes (libcap).
  openscap = pkgs.openscap.overrideAttrs (old: {
    buildInputs = old.buildInputs ++ [
      pkgs.dbus
      pkgs.libcap
      pkgs.util-linux
    ];
    cmakeFlags = old.cmakeFlags ++ [
      "-DENABLE_PYTHON3=FALSE"
      "-DENABLE_PERL=FALSE"
      "-DENABLE_DOCS=FALSE"
      "-DENABLE_TESTS=FALSE"
    ];
    postBuild = "";
  });

  # The data stream of Ubuntu 26.04 only, at the commit whose control file
  # docs/CIS.md is made from.
  content = (pkgs.scap-security-guide.override { inherit openscap; }).overrideAttrs {
    version = "0-unstable-2026-12-18";
    src = pkgs.fetchFromGitHub {
      owner = "ComplianceAsCode";
      repo = "content";
      rev = "d03edcc05eb4fb81034d358a657045283486d40d";
      hash = "sha256-om5GYpUXKLFBDgpMdiYWWs/u76iziAtA+3iS1eusBdU=";
    };
    cmakeFlags = [
      "-DSSG_PRODUCT_DEFAULT=OFF"
      "-DSSG_PRODUCT_UBUNTU2604=ON"
    ];
    buildFlags = [ "generate-ssg-ubuntu2604-ds.xml" ];
    installPhase = ''
      install -D ssg-ubuntu2604-ds.xml $out/ssg-ubuntu2604-ds.xml
    '';
  };
}
