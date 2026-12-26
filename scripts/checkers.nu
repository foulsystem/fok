#!/usr/bin/env nu
# Compare what a checker reports with its list in tests/checkers
# (docs/SECURITY.md#checks).
#
# A list names every check that fails, in parts: `open` holds what is neither
# fixed nor waived yet, and each other part what stays, every entry with its
# `reason`. A failure that no part names fails the build, and so does a named
# check that no longer fails.

# Entries of a list, each with the part it is in
def entries []: record -> table {
    let entries = $in | items {|part, entries| $entries | insert part $part } | flatten
    let unexplained = $entries | where part != open | where {|entry| $entry.reason? | is-empty }
    if ($unexplained | is-not-empty) {
        error make {
            msg: "an entry outside `open` has no `reason`"
            help: ($unexplained | first | to nuon)
        }
    }
    $entries
}

# Failing checks that are not listed, and listed checks that do not fail
def differences [
    listed: table # entries of the list that the run could find failing
    ...key: string # columns that name a check
]: table -> record<unlisted: table, passing: table> {
    let failing = $in
    let listed_keys = $listed | select ...$key
    let failing_keys = $failing | select ...$key
    {
        unlisted: ($failing | where {|check| ($check | select ...$key) not-in $listed_keys })
        passing: ($listed | where {|entry| ($entry | select ...$key) not-in $failing_keys })
    }
}

# What a report of `kernel-hardening-checker -m json` and its list disagree on
#
# A check is named by its kind, its option and the value it wants: one option
# can be checked more than once. An entry is expected to fail on the
# architectures of its `on`, and only for the kinds the report holds: the
# configuration and the command line are checked at build, the sysctls on a
# running node.
@example "Differences of a build on arm64" { open report.json | kernel-differences (open kernel.toml) aarch64 }
export def kernel-differences [
    list: record # the list, as read from tests/checkers/kernel.toml
    arch: string # architecture of the kernel checked, as Nix names it
]: table -> record<unlisted: table, passing: table> {
    let report = $in
    let kinds = $report.type | uniq
    let listed = $list | entries | where {|entry| $arch in $entry.on and $entry.kind in $kinds }
    $report
    | where {|check| not $check.check_result_bool }
    | each {|check| {kind: $check.type name: $check.option_name wants: $check.desired_val on: [$arch]} }
    | uniq
    | differences $listed kind name wants
}

# What reports of `kube-bench --json` and their list disagree on
#
# A check fails when any report gives it another status than `PASS` or
# `INFO`: `WARN` is what a failing check that is not scored gets.
@example "Differences of two nodes" { [(open control.json) (open worker.json)] | kube-bench-differences (open kube-bench.toml) }
export def kube-bench-differences [
    list: record # the list, as read from tests/checkers/kube-bench.toml
]: list<record> -> record<unlisted: table, passing: table> {
    each {|report| $report.Controls.tests | flatten | get results | flatten }
    | flatten
    | where status not-in [PASS INFO]
    | each {|result| {check: $result.test_number title: $result.test_desc} }
    | uniq
    | differences ($list | entries) check
}

# Hardening index of a Lynis report file
#
# Lynis writes it last: a report without it is one of a run that stopped.
@example "Index of a report" { open --raw lynis-report.dat | lynis-index }
export def lynis-index []: string -> int {
    let index = $in | parse --regex '(?m)^hardening_index=(?<index>\d+)$' | get --optional 0.index
    if $index == null {
        error make {msg: "the Lynis report has no `hardening_index`: the run did not finish"}
    }
    $index | into int
}

# An entry as a line of a list
def to-line []: record -> string {
    let fields = $in | items {|key, value| $"($key) = ($value | to json --raw)" } | str join ", "
    $"  { ($fields) },"
}

# What a checker and its list disagree on, as lines of the list
def to-lines []: record<unlisted: table, passing: table> -> list<string> {
    let differences = $in
    let unlisted = $differences.unlisted | each {|check| $check | to-line }
    let passing = $differences.passing | each {|entry| $entry | reject part | to-line }
    [
        ...(if ($unlisted | is-empty) { [] } else { ["Failing and not listed: fix, or add to `open`" ...$unlisted] })
        ...(if ($passing | is-empty) { [] } else { ["Listed and not failing: remove" ...$passing] })
    ]
}

# Compare what a checker reports with its list
def main []: nothing -> nothing {
    print (help main)
}

# Compare a report of `kernel-hardening-checker -m json` with its list; exit 1 if they differ
#
# The kernel checked is one of the architecture this runs on.
def "main kernel" [
    list: path # tests/checkers/kernel.toml
    report: path # the checker's JSON
]: nothing -> nothing {
    let arch = $nu.os-info.arch
    let parts = open --raw $list | from toml
    let lines = open --raw $report | from json | kernel-differences $parts $arch | to-lines
    print $"kernel-hardening-checker on ($arch): ($parts.open | length) open" ...$lines
    if ($lines | is-not-empty) {
        exit 1
    }
}

# Compare reports of `kube-bench --json` with their list; exit 1 if they differ
def "main kube-bench" [
    list: path # tests/checkers/kube-bench.toml
    ...reports: path # the JSON of each run
]: nothing -> nothing {
    let parts = open --raw $list | from toml
    let lines = $reports | each {|report| open --raw $report | from json } | kube-bench-differences $parts | to-lines
    print $"kube-bench: ($parts.open | length) open" ...$lines
    if ($lines | is-not-empty) {
        exit 1
    }
}

# Compare the hardening index of a Lynis report with the recorded one; exit 1 if it is lower
#
# Prints what Lynis warns of and suggests.
def "main lynis" [
    list: path # tests/checkers/lynis.toml
    report: path # Lynis's report file
]: nothing -> nothing {
    let floor = open --raw $list | from toml | get index
    let found = open --raw $report
    let index = $found | lynis-index
    print $"Lynis: hardening index ($index), recorded ($floor)" ...($found | lines | where $it =~ '^(warning|suggestion)\[\]=')
    if $index < $floor {
        exit 1
    }
}
