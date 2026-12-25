# Tests of scripts/check.nu; run with: nu scripts/check.nu test tests/check.test.nu
#
# Copied from github.com/spnngl/agent-skills, skills/nushell/nu-coding/scripts/check.test.nu,
# commit f68f0a5d54ff757639d09d8135b8c75efd832a80, with the path of check.nu changed.

use std/assert
use std/testing *
use ../scripts/check.nu [file-diagnostics file-tests run-file-tests]

# Run a closure on a temporary Nushell file holding the input, then remove the file
def with-fixture [
    body: closure # receives the file's path
]: string -> nothing {
    let source = $in
    let file = mktemp --tmpdir --suffix .nu
    try {
        $source | save --force $file
        do $body $file
    } finally {
        rm --force $file
    }
}

@test
def "a file that parses has no diagnostics" []: nothing -> nothing {
    "def main [] {\n    print ok\n}\n" | with-fixture {|file|
        assert equal (file-diagnostics $file) []
    }
}

@test
def "a type mismatch is reported at its line and column" []: nothing -> nothing {
    "def main [] {\n    let x: int = \"a\"\n}\n" | with-fixture {|file|
        let diagnostics = file-diagnostics $file
        assert length $diagnostics 1
        assert equal ($diagnostics | first | select line column severity) {line: 2 column: 18 severity: Error}
    }
}

@test
def "commands are found by attribute with their role" []: nothing -> nothing {
    r#'use std/testing *
@test
def "one passes" [] { }
@test
@ignore
def "one skipped" [] { }
@before-each
def setup [] { {} }
def helper [] { }
'# | with-fixture {|file|
        assert equal (file-tests $file | sort-by name) [
            {name: "one passes" role: test}
            {name: "one skipped" role: ignore}
            {name: setup role: before-each}
        ]
    }
}

@test
def "a failing assertion fails its test with its message" []: nothing -> nothing {
    r#'use std/assert
use std/testing *
@test
def "it fails" [] { assert equal 1 2 }
@test
def "it passes" [] { assert equal 1 1 }
@test
@ignore
def "it is skipped" [] { assert equal 1 2 }
'# | with-fixture {|file|
        let results = run-file-tests $file | sort-by test
        assert equal ($results | select test status) [
            {test: "it fails" status: fail}
            {test: "it is skipped" status: skip}
            {test: "it passes" status: pass}
        ]
        assert str contains ($results | first | get error) "These are not equal"
    }
}

@test
def "hooks run around each test with the context" []: nothing -> nothing {
    let log = mktemp --tmpdir
    try {
        r#'use std/assert
use std/testing *
@before-all
def setup []: nothing -> record { {base: 1} }
@before-each
def each-setup []: nothing -> record { {each: 2} }
@after-each
def each-teardown []: record -> nothing { $"after-each ($in.base + $in.each)\n" | save --append LOG }
@after-all
def teardown []: record -> nothing { $"after-all ($in.base)\n" | save --append LOG }
@test
def "the context reaches the test" []: record -> nothing { assert equal $in {base: 1 each: 2} }
'# | str replace --all LOG ($log | to nuon) | with-fixture {|file|
            let results = run-file-tests $file
            assert equal ($results | select test status) [{test: "the context reaches the test" status: pass}]
            assert equal (open --raw $log | lines) ["after-each 3" "after-all 1"]
        }
    } finally {
        rm --force $log
    }
}

@test
def "a failing before-all is reported instead of the tests" []: nothing -> nothing {
    r#'use std/testing *
@before-all
def setup [] { error make {msg: "setup broke"} }
@test
def "never runs" [] { }
'# | with-fixture {|file|
        let results = run-file-tests $file
        assert equal ($results | select test status) [{test: "@before-all setup" status: fail}]
        assert str contains ($results | first | get error) "setup broke"
    }
}

@test
def "a test name that cannot be called is rejected" []: nothing -> nothing {
    r#'use std/testing *
@test
def "it's quoted" [] { }
'# | with-fixture {|file|
        assert error { run-file-tests $file }
    }
}
