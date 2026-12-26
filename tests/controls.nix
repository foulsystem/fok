# docs/CIS.md has one row for each control of the CIS benchmark and each rule
# of the STIG, and a row that claims a test names one that exists
# (docs/CIS.md#statuses).
{
  lib,
  runCommand,
  fetchurl,
  nushell,
}:

let
  # ComplianceAsCode's list of the benchmark's controls (docs/CIS.md#sources).
  cis = fetchurl {
    url = "https://raw.githubusercontent.com/ComplianceAsCode/content/d03edcc05eb4fb81034d358a657045283486d40d/products/ubuntu2604/controls/cis_ubuntu2604.yml";
    hash = "sha256-x3HIRXLHyvNIWyf9KYpgbLm/SMxFombCvrUwh2FfbKE=";
  };
in
runCommand "controls"
  {
    src = lib.fileset.toSource {
      root = ../.;
      fileset = lib.fileset.unions [
        ../docs/CIS.md
        ../scripts/controls.nu
        ../tests
      ];
    };
    nativeBuildInputs = [ nushell ];
  }
  ''
    export HOME=$TMPDIR
    nu $src/scripts/controls.nu ${cis}
    touch $out
  ''
