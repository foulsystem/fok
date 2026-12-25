# Cluster API's user data for a control plane node and a worker, in the files
# `control` and `worker`.
{
  buildGo126Module,
  fetchFromGitHub,
  runCommand,
  version,
  controlPlane,
  worker,
}:

let
  bootstrap-data = buildGo126Module (finalAttrs: {
    pname = "bootstrap-data";
    version = "1.15.1";
    src = fetchFromGitHub {
      owner = "kubernetes-sigs";
      repo = "cluster-api";
      tag = "v${finalAttrs.version}";
      hash = "sha256-VqOepdfpyg1dwhD80lJ4n/ayEoHB1R8OTL6C7WvY+bo=";
    };
    vendorHash = "sha256-uDJpX0REI24/Zkp+26oXm2NhljCfl8n/kfTTauekmwA=";
    postPatch = ''
      install -D ${./main.go} cmd/bootstrap-data/main.go
    '';
    subPackages = [ "cmd/bootstrap-data" ];
  });
in
runCommand "bootstrap-data-${version}" { nativeBuildInputs = [ bootstrap-data ]; } ''
  mkdir $out
  bootstrap-data $out ${version} ${controlPlane} ${worker}
''
