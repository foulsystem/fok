#!/usr/bin/env nu
# Sign the boot files Nix built, outside of Nix: the key never enters the store
# (docs/BUILD.md#signing).
#
# Needs `systemd-sbsign`, and mtools for `image`.

# Offset of the EFI system partition, in bytes, from systemd-repart's JSON report
@example "Offset in a disk image" { open repart-output.json | esp-offset }
export def esp-offset []: list<any> -> int {
    let found = $in | where type == esp
    if ($found | length) != 1 {
        error make {msg: $"expected one EFI system partition, found ($found | length)"}
    }
    $found | first | get offset
}

# The one file of an EFI system partition, from the output of `mdir -/ -b`
#
# A release's partition holds the unified kernel image alone: with another
# file there, signing one of them is not enough.
export def only-file []: list<string> -> string {
    let files = $in | where {|path| $path != "" and not ($path ends-with "/") }
    if ($files | length) != 1 {
        error make {
            msg: $"expected one file on the EFI system partition, found ($files | length)"
            help: ($files | str join "\n")
        }
    }
    $files | first
}

# Arguments that name the key to `systemd-sbsign`; both files are required
export def signer [
    key?: path # private key, PEM
    certificate?: path # its certificate, PEM
]: nothing -> list<string> {
    if $key == null or $certificate == null {
        error make {msg: "--key and --certificate are required"}
    }
    [$"--private-key=($key)" $"--certificate=($certificate)"]
}

# Sign one EFI program with the signer given as input
def sign [
    unsigned: path # the EFI program, left as it is
    output: path # where to write the signed one
]: list<string> -> nothing {
    ^systemd-sbsign sign ...$in $"--output=($output)" $unsigned
}

# Sign the boot files Nix built
def main []: nothing -> nothing {
    help main
}

# Sign one EFI program: a unified kernel image, or iPXE
def "main file" [
    unsigned: path # the EFI program, left as it is
    output: path # where to write the signed one
    --key: path # private key, PEM
    --certificate: path # its certificate, PEM
]: nothing -> nothing {
    # `signer` refuses a missing flag.
    signer $key $certificate | sign $unsigned $output # nu-lint-ignore: check_typed_flag_before_use
}

# Sign the unified kernel image inside a disk image, in place
def "main image" [
    image: path # the raw disk image, changed in place
    report: path # systemd-repart's JSON report on that image
    --key: path # private key, PEM
    --certificate: path # its certificate, PEM
]: nothing -> nothing {
    # `signer` refuses a missing flag.
    let signer = signer $key $certificate # nu-lint-ignore: check_typed_flag_before_use
    let esp = $"($image)@@(open $report | esp-offset)"
    let file = ^mdir -/ -b -i $esp "::" | lines | only-file
    let work = mktemp --directory
    let unsigned = $work | path join unsigned.efi
    let signed = $work | path join signed.efi
    try {
        ^mcopy -i $esp $file $unsigned
        $signer | sign $unsigned $signed
        # Removed first: the partition may not hold both.
        ^mdel -i $esp $file
        ^mcopy -i $esp $signed $file
    } finally {
        rm --recursive $work
    }
}
