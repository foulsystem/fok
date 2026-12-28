# Tests of scripts/ci.nu; run with: nu scripts/check.nu test tests/ci.test.nu

use std/assert
use std/testing *
use ../scripts/ci.nu [job-of platform-jobs]

const AMD64 = {system: x86_64-linux arch: amd64 runner: ubuntu boots: true}
const ARM64 = {system: aarch64-linux arch: arm64 runner: ubuntu-arm boots: false}
const DERIVATIONS = {
    closure: /nix/store/a.drv
    closure-refuses-gcc: /nix/store/b.drv
    kernel: /nix/store/c.drv
    kernel-outputs: /nix/store/d.drv
    scripts: /nix/store/e.drv
}

@test
def "a check named nowhere gets its own test job" []: nothing -> nothing {
    assert equal (job-of "encryption") {kind: test name: encryption}
}

@test
def "checks of one job are run together" []: nothing -> nothing {
    let checks = platform-jobs $AMD64 $DERIVATIONS | where name == closure | get checks
    assert equal $checks [".#checks.x86_64-linux.closure .#checks.x86_64-linux.closure-refuses-gcc"]
}

@test
def "a platform that boots nothing only builds" []: nothing -> nothing {
    let jobs = platform-jobs $ARM64 $DERIVATIONS | each {|job| $"($job.kind) ($job.name)" } | sort
    assert equal $jobs ["build kernel" "test closure"]
}

@test
def "a platform that boots nothing checks the kernel and the services" []: nothing -> nothing {
    let checks = {kernel-hardening: /nix/store/a.drv service-capabilities: /nix/store/b.drv}
    let jobs = platform-jobs $ARM64 $checks | each {|job| $"($job.kind) ($job.name)" }
    assert equal $jobs ["test closure"]
}

@test
def "a key changes with a derivation of its own job only" []: nothing -> nothing {
    let before = platform-jobs $AMD64 $DERIVATIONS | get key
    let after = platform-jobs $AMD64 ($DERIVATIONS | update closure-refuses-gcc /nix/store/f.drv)
    assert equal ($after | where key not-in $before | get name) [closure]
}
