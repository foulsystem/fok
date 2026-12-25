#!/usr/bin/env nu
# Keep the results of the flake's checks between CI runs.
#
# GitHub's cache stores one directory: a Nix binary cache, imported before
# `nix flake check` and written again after it (docs/BUILD.md#github-actions).

# Address of a directory used as a Nix binary cache
export def store-url [
    directory: path # the binary cache's directory
]: nothing -> string {
    $"file://($directory | path expand)?compression=zstd"
}

# Output paths of this machine's checks, built or not
def check-paths []: nothing -> list<string> {
    ^nix eval --json $".#checks.($nu.os-info.arch)-linux" --apply "builtins.mapAttrs (_: check: check.outPath)"
    | from json
    | values
}

# Store paths a binary cache holds
#
# Named one by one because `nix copy --all` through the Nix daemon copies a path
# before those it refers to, and fails.
def cached-paths [
    directory: path # the binary cache's directory
]: nothing -> list<string> {
    glob ($directory | path join "*.narinfo")
    | each {|file| open --raw $file | lines | parse "StorePath: {path}" | get path }
    | flatten
}

# Keep the results of the flake's checks between CI runs
def main []: nothing -> nothing {
    help main
}

# Copy every path of the directory into the Nix store
#
# The paths carry no signature: the user must be trusted by the Nix daemon.
# Without the directory, as on the first run, nothing is copied.
def "main import" [
    directory: path # the binary cache's directory
]: nothing -> nothing {
    let cached = cached-paths $directory
    if ($cached | is-not-empty) {
        ^nix copy --no-check-sigs --from (store-url $directory) ...$cached
    }
}

# Replace the directory with the results of the checks that passed
def "main export" [
    directory: path # the binary cache's directory
]: nothing -> nothing {
    let built = check-paths | where {|path| (^nix path-info $path | complete).exit_code == 0 }
    rm --recursive --force $directory
    if ($built | is-not-empty) {
        ^nix copy --to (store-url $directory) ...$built
    }
}
