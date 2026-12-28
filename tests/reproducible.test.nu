# Tests of scripts/reproducible.nu; run with: nu scripts/check.nu test tests/reproducible.test.nu

use std/assert
use std/testing *
use ../scripts/reproducible.nu [built-here differing]

const BUILT = [
    [path hash size];
    [/nix/store/a-image sha256-a 4gb]
    [/nix/store/b-kernel sha256-b 200mb]
    [/nix/store/c-initrd sha256-c 20mb]
]

@test
def "only what was built here is recorded" []: nothing -> nothing {
    let paths = {
        /nix/store/a-built: {ultimate: true ca: null narHash: sha256-a narSize: 1}
        /nix/store/b-substituted: {ultimate: false ca: null narHash: sha256-b narSize: 1}
        /nix/store/c-source: {ultimate: true ca: "fixed:sha256:c" narHash: sha256-c narSize: 1}
        /nix/store/d-built.drv: {ultimate: true ca: null narHash: sha256-d narSize: 1}
    }
    assert equal ($paths | built-here | get path) [/nix/store/a-built]
}

@test
def "identical builds differ in nothing" []: nothing -> nothing {
    assert equal (differing $BUILT $BUILT | length) 0
}

@test
def "differing paths come smallest first" []: nothing -> nothing {
    let other = $BUILT | update hash {|row| if $row.path =~ kernel { $row.hash } else { "sha256-z" } }
    assert equal (differing $BUILT $other | get path) [/nix/store/c-initrd /nix/store/a-image]
}

@test
def "a path only one machine built is not a difference" []: nothing -> nothing {
    assert equal (differing $BUILT ($BUILT | first 2) | length) 0
}
