# Tests of scripts/controls.nu; run with: nu scripts/check.nu test tests/controls.test.nu

use std/assert
use std/testing *
use ../scripts/controls.nu [cis-controls problems rows]

const TESTS = [tests/kernel.nix]
const OPEN = {control: "1.1" title: "A control" status: open how: "" tests: []}
const DONE = {control: "1.2" title: "Another" status: implemented how: "Not built" tests: [tests/kernel.nix]}

@test
def "the tables of a document are read without their headers" []: nothing -> nothing {
    let document = [
        "# Controls"
        ""
        "| Control | Title | Status | How, or why not | Test |"
        "|---|---|---|---|---|"
        "| 1.1 | A control | open | | |"
        "| 1.2 | Another | implemented | Not built | tests/kernel.nix |"
    ] | str join "\n"
    assert equal ($document | rows) [$OPEN $DONE]
}

@test
def "a row names several tests" []: nothing -> nothing {
    let tests = "| 1.1 | A control | adapted | Off | tests/kernel.nix, tests/node.nix |" | rows | get tests
    assert equal $tests [[tests/kernel.nix tests/node.nix]]
}

@test
def "a row with a cell too few is an error" []: nothing -> nothing {
    assert error { "| 1.1 | A control | open | |" | rows }
}

@test
def "an identifier that YAML reads as a number is an error" []: nothing -> nothing {
    assert equal ("controls: [{id: 1.1.1}]" | from yaml | cis-controls) ["1.1.1"]
    assert error { "controls: [{id: 1.10}]" | from yaml | cis-controls }
}

@test
def "a row for each control is no problem" []: nothing -> nothing {
    assert equal ([$OPEN $DONE] | problems {controls: ["1.1" "1.2"] tests: $TESTS}) []
}

@test
def "a control without a row is a problem" []: nothing -> nothing {
    assert equal ([$OPEN] | problems {controls: ["1.1" "1.2"] tests: $TESTS}) ["1.2: no row"]
}

@test
def "a control with two rows is a problem" []: nothing -> nothing {
    assert equal ([$OPEN $OPEN] | problems {controls: ["1.1"] tests: $TESTS}) ["1.1: more than one row"]
}

@test
def "a row of no control is a problem" []: nothing -> nothing {
    assert equal ([$OPEN $DONE] | problems {controls: ["1.1"] tests: $TESTS}) ["1.2: in none of the lists"]
}

@test
def "an unknown status is a problem" []: nothing -> nothing {
    let found = [($OPEN | update status done)] | problems {controls: ["1.1"] tests: $TESTS}
    assert equal $found ["1.1: status `done` is none of implemented, adapted, waived, open"]
}

@test
def "a waiver needs a reason and no test" []: nothing -> nothing {
    let waived = $OPEN | update status waived
    assert equal ([$waived] | problems {controls: ["1.1"] tests: $TESTS}) ["1.1: `waived` says neither how nor why"]
    assert equal ([($waived | update how "No such service")] | problems {controls: ["1.1"] tests: $TESTS}) []
}

@test
def "an adapted control needs a test that exists" []: nothing -> nothing {
    let adapted = $DONE | update status adapted
    assert equal ([($adapted | update tests [])] | problems {controls: ["1.2"] tests: $TESTS}) ["1.2: `adapted` names no test"]
    let found = [($adapted | update tests [tests/none.nix])] | problems {controls: ["1.2"] tests: $TESTS}
    assert equal $found ["1.2: no such test: tests/none.nix"]
}
