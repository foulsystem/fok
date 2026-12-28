# Tests of scripts/sign.nu; run with: nu scripts/check.nu test tests/sign.test.nu
#
# Signing itself is tested on a real image by tests/signed-image.nix.

use std/assert
use std/testing *
use ../scripts/sign.nu [esp-offset only-file signer]

@test
def "the offset is that of the EFI system partition" []: nothing -> nothing {
    let report = [
        {type: usr-x86-64-verity offset: 269484032 roothash: abc}
        {type: esp offset: 1048576}
    ]
    assert equal ($report | esp-offset) 1048576
}

@test
def "an image without an EFI system partition is refused" []: nothing -> nothing {
    assert error {|| [{type: root-x86-64 offset: 1048576}] | esp-offset }
}

@test
def "directories are not files" []: nothing -> nothing {
    let listing = ["::/EFI/" "::/EFI/BOOT/" "::/EFI/BOOT/BOOTX64.EFI"]
    assert equal ($listing | only-file) "::/EFI/BOOT/BOOTX64.EFI"
}

@test
def "a second file is refused" []: nothing -> nothing {
    assert error {|| ["::/EFI/BOOT/BOOTX64.EFI" "::/loader/loader.conf"] | only-file }
}

@test
def "an empty partition is refused" []: nothing -> nothing {
    assert error {|| ["::/EFI/"] | only-file }
}

@test
def "a key without its certificate is refused" []: nothing -> nothing {
    assert error {|| signer node.key }
}
