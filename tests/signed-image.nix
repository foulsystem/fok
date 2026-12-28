# A node's disk image, signed by the script that signs releases, with a key made
# for the test. The key is in the Nix store, so it must sign nothing else.
{
  linkFarm,
  mtools,
  nushell,
  openssl,
  runCommand,
  sbsigntool,
  systemd,

  image,
  filePath,
  ukiPath,
}:

let
  # Not in systemd's `bin`.
  systemd-sbsign = linkFarm "systemd-sbsign" {
    "bin/systemd-sbsign" = "${systemd}/lib/systemd/systemd-sbsign";
  };
in
runCommand "signed-image"
  {
    nativeBuildInputs = [
      mtools
      nushell
      openssl
      sbsigntool
      systemd-sbsign
    ];
  }
  ''
    export HOME=$TMPDIR
    for name in node other; do
      openssl req -x509 -newkey rsa:2048 -noenc -days 3650 -subj "/CN=fok test $name" \
        -keyout $name.key -out $name.crt
    done

    mkdir $out
    cp --sparse=always ${image}/${filePath} $out/${filePath}
    chmod +w $out/${filePath}
    nu ${../scripts/sign.nu} image $out/${filePath} ${image}/repart-output.json \
      --key node.key --certificate node.crt

    # What the installer will check: our certificate, and no other.
    offset=$(nu -c 'use ${../scripts/sign.nu} esp-offset; open ${image}/repart-output.json | esp-offset')
    mcopy -i $out/${filePath}@@$offset ::${ukiPath} signed.efi
    sbverify --cert node.crt signed.efi
    if sbverify --cert other.crt signed.efi; then
      echo "the signature is accepted with another certificate"
      exit 1
    fi
    cp node.crt $out/
  ''
