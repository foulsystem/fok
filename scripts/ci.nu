#!/usr/bin/env nu
# Jobs of the `ci` workflow, made from the flake's checks
# (docs/BUILD.md#github-actions).

# The arm64 runners have no KVM: only amd64 boots virtual machines.
const PLATFORMS = [
    [system arch runner boots];
    [x86_64-linux amd64 ubuntu-26.04 true]
    [aarch64-linux arm64 ubuntu-26.04-arm false]
]

# Job a check belongs to
#
# `build` jobs keep what they build between runs, `test` jobs only that they
# passed, and the `fast` job runs the rest. A check named nowhere here gets a
# test job of its own.
export def job-of [
    check: string # name of the check in the flake
]: nothing -> record<kind: string, name: string> {
    match $check {
        "controls" | "nix" | "scripts" => {kind: fast name: fast}
        "kernel-outputs" => {kind: build name: kernel}
        "bootstrap-data" | "kubernetes-outputs" => {kind: build name: kubernetes}
        # What tests the system without booting it.
        "kernel-hardening" | "programs" | "service-capabilities" => {kind: test name: closure}
        _ if ($check starts-with "closure") => {kind: test name: closure}
        _ if ($check starts-with "nixpkgs-") => {kind: test name: nixpkgs}
        _ => {kind: test name: $check}
    }
}

# Jobs of one platform
#
# The key of a job changes when anything its checks are built from does.
export def platform-jobs [
    platform: record<system: string, arch: string, runner: string, boots: bool>
    derivations: record # derivation path of each check
]: nothing -> table {
    $derivations
    | transpose check derivation
    | each {|row| $row | merge (job-of $row.check) }
    | where kind != fast
    | where {|row| $platform.boots or $row.kind == build or $row.name == closure }
    | group-by {|row| $"($row.kind) ($row.name)" }
    | values
    | each {|rows|
        let job = $rows | first
        let hash = $rows.derivation | sort | str join "\n" | hash sha256
        {
            kind: $job.kind
            name: $job.name
            arch: $platform.arch
            runner: $platform.runner
            checks: ($rows.check | each {|check| $".#checks.($platform.system).($check)" } | str join " ")
            key: $"($job.kind)-($job.name)-($platform.arch)-($hash)"
        }
    }
}

# Jobs of the workflow, made from the flake's checks
def main []: nothing -> nothing {
    help main
}

# Derivation path of each check of one system
#
# One system at a time: evaluating both together takes too much memory.
def derivations [
    system: string # as in the flake's outputs
]: nothing -> record {
    ^nix eval --json $".#checks.($system)" --apply "builtins.mapAttrs (_: check: check.drvPath)"
    | from json
}

# Print the matrices of the `build` and `test` jobs, as GitHub job outputs
def "main jobs" []: nothing -> string {
    let jobs = $PLATFORMS | each {|platform| platform-jobs $platform (derivations $platform.system) } | flatten
    let builds = $jobs | where kind == build
    # Each test restores what its platform's build jobs kept.
    let tests = $jobs | where kind == test | each {|job|
        let kept = $builds | where arch == $job.arch | select name key | transpose --header-row --as-record
        $job | insert kept $kept
    }
    $"builds=($builds | to json --raw)\ntests=($tests | to json --raw)"
}
