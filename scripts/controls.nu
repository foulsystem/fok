#!/usr/bin/env nu
# Check docs/CIS.md against the lists of controls it follows
# (docs/CIS.md#statuses).
#
# Every table of the document is a table of controls, with the columns of
# COLUMNS.

const ROOT = path self ..
const COLUMNS = [Control Title Status "How, or why not" Test]
const FIELDS = [control title status how tests]
const STATUSES = [implemented adapted waived open]

# Rows of the tables of controls of a document
#
# A row names its tests by their paths, separated by commas.
@example "Rows of the document" { open --raw docs/CIS.md | rows }
export def rows []: string -> table<control: string, title: string, status: string, how: string, tests: list<string>> {
    lines
    | where $it starts-with "|"
    | each {|line| $line | split row "|" | skip 1 | drop 1 | str trim }
    | where {|cells| $cells != $COLUMNS and ($cells | any {|cell| $cell !~ '^-+$' }) }
    | each {|cells|
        if ($cells | length) != ($COLUMNS | length) {
            error make {
                msg: $"a row of controls has ($COLUMNS | length) cells"
                help: ($cells | str join " | ")
            }
        }
        $FIELDS | zip $cells | into record | update tests { split row "," | str trim | where $it != "" }
    }
}

# Identifiers of the controls of ComplianceAsCode's control file
#
# YAML reads an identifier of two numbers as a number, and `1.10` as `1.1`:
# an identifier that is not text is an error.
@example "Controls of the CIS benchmark" { open cis_ubuntu2604.yml | cis-controls }
export def cis-controls []: record -> list<string> {
    let controls = $in.controls.id
    let numbers = $controls | where ($it | describe) != string
    if ($numbers | is-not-empty) {
        error make {
            msg: "the control file has identifiers that YAML reads as numbers"
            help: ($numbers | to nuon)
        }
    }
    $controls
}

# What is wrong with the rows, one line per problem
#
# Every control has one row; a status is one of STATUSES; an `implemented`,
# `adapted` or `waived` row says how or why; an `implemented` or `adapted`
# row names a test; a test named is a file of `tests/`.
@example "Problems of the document" { open --raw docs/CIS.md | rows | problems {controls: [1.1.1.1 V-268078] tests: [tests/kernel.nix]} }
export def problems [
    known: record<controls: list<string>, tests: list<string>> # the identifiers of the lists, and the files of tests/ from the root
]: table<control: string, title: string, status: string, how: string, tests: list<string>> -> list<string> {
    let rows = $in
    let missing = $known.controls | where $it not-in $rows.control | each {|control| $"($control): no row" }
    let repeated = $rows.control | uniq --repeated | each {|control| $"($control): more than one row" }
    let wrong = $rows | each {|row|
        [
            (if $row.control not-in $known.controls { "in none of the lists" })
            (if $row.status not-in $STATUSES { $"status `($row.status)` is none of ($STATUSES | str join ', ')" })
            (if $row.status in [implemented adapted waived] and ($row.how | is-empty) { $"`($row.status)` says neither how nor why" })
            (if $row.status in [implemented adapted] and ($row.tests | is-empty) { $"`($row.status)` names no test" })
            ...($row.tests | where $it not-in $known.tests | each {|test| $"no such test: ($test)" })
        ]
        | compact
        | each {|problem| $"($row.control): ($problem)" }
    }
    [...$missing ...$repeated ...($wrong | flatten)]
}

# Check docs/CIS.md against the CIS control file and tests/controls/stig.toml; exit 1 on a problem
def main [
    cis: path # ComplianceAsCode's control file of the CIS benchmark
]: nothing -> nothing {
    let controls = [
        ...(open --raw $cis | from yaml | cis-controls)
        ...(open --raw ($ROOT | path join tests controls stig.toml) | from toml | get rules)
    ]
    let tests = glob ($ROOT | path join tests "**") --no-dir | path relative-to $ROOT
    let rows = open --raw ($ROOT | path join docs CIS.md) | rows
    let found = $rows | problems {controls: $controls tests: $tests}
    let counts = $STATUSES | each {|status| $"($rows | where status == $status | length) ($status)" }
    print $"docs/CIS.md: ($controls | length) controls, ($counts | str join ', ')" ...$found
    if ($found | is-not-empty) {
        exit 1
    }
}
