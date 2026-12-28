#!/usr/bin/env nu
# Compares the disk image built on two machines (docs/BUILD.md#signing).

# What is packed for a comparison: the images are too big for diffoscope, and a
# difference in them comes from a smaller path or from systemd-repart itself.
const PACKED = 1gb

# Differing paths diffoscope reads, smallest first
const EXPLAINED = 5

# Paths this machine built, from the output of `nix path-info --json`
#
# Leaves out what a cache signed, and what Nix checks against a known hash.
export def built-here []: record -> table<path: string, hash: string, size: filesize> {
    transpose path info
    | where {|row| $row.info.ultimate and $row.info.ca == null and not ($row.path ends-with ".drv") }
    | each {|row| {path: $row.path hash: $row.info.narHash size: ($row.info.narSize | into filesize)} }
}

# Paths built on both machines with different contents, smallest first
export def differing [
    first: table<path: string, hash: string, size: filesize>
    second: table<path: string, hash: string, size: filesize>
]: nothing -> table<path: string, size: filesize> {
    $first
    | join ($second | select path hash | rename path other) path
    | where {|row| $row.hash != $row.other }
    | sort-by size
    | select path size
}

# Compares the disk image built on two machines
def main []: nothing -> nothing {
    help main
}

# Write what this machine built to a directory: the hashes, and the files
def "main record" [
    image: path # store path of the image
    directory: path # created
]: nothing -> nothing {
    let built = ^nix path-info --all --json --json-format 1 | from json | built-here
    if $image not-in $built.path {
        error make {msg: $"($image) was not built here"}
    }
    mkdir $directory
    {image: $image built: ($built | update size {|row| $row.size | into int })}
    | to json
    | save $"($directory)/built.json"
    let paths = mktemp
    try {
        $built | where size < $PACKED | get path | str join "\n" | save --force $paths
        # Nix leaves nothing writable, and `explain` deletes what it unpacks.
        ^tar --create --mode=u+w --file $"($directory)/built.tar" --files-from $paths
    } finally {
        rm $paths
    }
}

# What `main record` wrote
def read-record [
    directory: path
]: nothing -> record<image: string, built: table<path: string, hash: string, size: filesize>> {
    open $"($directory)/built.json" | update built {|record| $record.built | update size {|row| $row.size | into filesize } }
}

# Fail when the images of two records differ, and show what differs
def "main compare" [
    first: path # directory `record` wrote
    second: path # the same, from another machine
]: nothing -> nothing {
    let one = read-record $first
    let two = read-record $second
    if $one.image != $two.image {
        error make {msg: $"Not the same build: ($one.image) and ($two.image)"}
    }
    let paths = differing $one.built $two.built
    print $"($one.built | length) paths built on the first machine, ($paths | length) differ from the second's"
    if ($paths | is-not-empty) {
        print ($paths | table --expand)
    }
    if $one.image in $paths.path {
        for path in ($paths | where size < $PACKED | first $EXPLAINED | get path) {
            explain $path $first $second
        }
        error make {msg: $"($one.image) differs between the two machines"}
    }
    print $"Identical: ($one.image)"
}

# Print what differs in one path
def explain [
    path: string
    ...records: path # the two directories `record` wrote
]: nothing -> nothing {
    let work = mktemp --directory
    let member = $path | str trim --left --char "/"
    print $"== ($path)"
    try {
        let unpacked = $records | enumerate | each {|record|
            let side = $work | path join ($record.index | into string)
            mkdir $side
            ^tar --extract --file $"($record.item)/built.tar" --directory $side $member
            $side | path join $member
        }
        let report = ^nix run --inputs-from . "nixpkgs#diffoscopeMinimal" -- --max-text-report-size 20000 ...$unpacked | complete
        print $report.stdout
        # It exits 1 when it finds a difference.
        if $report.exit_code > 1 {
            print --stderr $report.stderr
        }
    } finally {
        rm --recursive $work
    }
}
