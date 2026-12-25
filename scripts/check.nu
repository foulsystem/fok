#!/usr/bin/env nu
# Check Nushell files: parse diagnostics, and tests marked `@test`.
#
# `nu --ide-check` exits 0 even when the file does not parse, and Nushell
# ships no test runner, so this script turns both into an exit code.
#
# Copied from github.com/spnngl/agent-skills, skills/nushell/nu-coding/scripts/check.nu,
# commit f68f0a5d54ff757639d09d8135b8c75efd832a80. Change it there, then copy it again.

# The `std/testing` attributes that give a command a role, in the order a role is picked
const ROLES = [ignore test before-all before-each after-each after-all]

# Command names that `nu --commands` can call
#
# A call cannot be quoted, so a name with quotes, brackets or operators
# would be parsed as something else, and a name starting with a digit as a number.
const CALLABLE = '^[\p{L}_][\p{L}\p{N} _.,:/+-]*$'

# Parse diagnostics of one file, as reported by `nu --ide-check`
#
# Spans from `--ide-check` are byte offsets in the file; they are turned
# into 1-based lines and columns.
@example "Diagnostics of a script" { file-diagnostics build.nu }
export def file-diagnostics [
    file: path # the Nushell file to parse
]: nothing -> table<file: string, line: int, column: int, severity: string, message: string> {
    let source = try {
        open --raw $file | into binary
    } catch {|err|
        error make {
            msg: $"cannot read ($file)"
            labels: [{text: "this file" span: (metadata $file).span}]
            inner: [$err]
        }
    }
    ^$nu.current-exe --no-config-file --ide-check 10 $file
    | lines
    | each {|line| $line | from json }
    | where type == diagnostic
    | each {|diagnostic|
        # `lines` would drop an empty last line, and with it the column of a span at a line start
        let before = $source | bytes at 0..<($diagnostic.span.start) | decode utf-8 | split row "\n" # nu-lint-ignore: lines_instead_of_split
        {
            file: $file
            line: ($before | length)
            column: (($before | last | str length) + 1)
            severity: $diagnostic.severity
            message: $diagnostic.message
        }
    }
}

# Run code in a fresh `nu`, after sourcing a file
#
# The file's commands are in scope, and its top-level code runs.
def run-in-nu [
    file: path # the Nushell file to source
    code: string # the code to run after it
]: nothing -> record<status: string, output: string, error: string> {
    let result = ^$nu.current-exe --no-config-file --commands $"source ($file | path expand | to nuon)\n($code)" | complete
    {
        status: (if $result.exit_code == 0 { "pass" } else { "fail" })
        output: $result.stdout
        error: ($result.stderr | ansi strip | str trim)
    }
}

# Commands of a file marked with a `std/testing` attribute, and their role
#
# The role is `test`, `ignore` for a test also marked `@ignore`, or the hook:
# `before-all`, `before-each`, `after-each`, `after-all`.
# The file is sourced in a separate `nu`: its top-level code runs.
@example "Tests of a file" { file-tests tests/build.test.nu }
export def file-tests [
    file: path # the Nushell file that defines the tests
]: nothing -> table<name: string, role: string> {
    let result = run-in-nu $file r#'scope commands
| where {|command| $command.attributes | is-not-empty }
| each {|command| {name: $command.name attributes: $command.attributes.name} }
| to nuon'#
    if $result.status == fail {
        error make {
            msg: $"cannot load ($file)"
            labels: [{text: "this file" span: (metadata $file).span}]
            help: $result.error
        }
    }
    $result.output
    | from nuon
    | each {|command|
        let role = $ROLES | where {|role| $role in $command.attributes } | get -o 0
        {name: $command.name role: $role}
    }
    | where role != null
}

# Run the tests of a file, each in a fresh `nu`, with its `std/testing` hooks
#
# `@before-all` runs once and returns the context record; `@before-each`
# runs before each test and its record is merged into it. The test and
# `@after-each` get the context as input, `@after-all` the `@before-all`
# record. Without `@before-all` and `@before-each`, they get no input.
# A failing `@before-all` is reported in place of the tests; `@ignore`d
# tests are reported as skipped.
@example "Run the tests of a file" { run-file-tests tests/build.test.nu }
export def run-file-tests [
    file: path # the Nushell file that defines the tests
]: nothing -> table<file: string, test: string, status: string, error: string> {
    let commands = file-tests $file
    let uncallable = $commands | where name !~ $CALLABLE
    if ($uncallable | is-not-empty) {
        error make {
            msg: $"cannot call ($uncallable.name | str join ', ') of ($file)"
            labels: [{text: "this file" span: (metadata $file).span}]
            help: "`nu --commands` cannot quote a call: start the name with a letter, and use letters, digits, spaces and _ . , : / + - only"
        }
    }
    let before_all = $commands | where role == before-all | get -o name.0
    let before_each = $commands | where role == before-each | get -o name.0
    let after_each = $commands | where role == after-each | get -o name.0
    let after_all = $commands | where role == after-all | get -o name.0
    let skipped = $commands
    | where role == ignore
    | each {|command| {file: $file test: $command.name status: skip error: ""} }

    let setup = if $before_all == null {
        {status: pass output: "{}" error: ""}
    } else {
        run-in-nu $file $"($before_all) | default {} | to nuon"
    }
    if $setup.status == fail {
        return ([{file: $file test: $"@before-all ($before_all)" status: fail error: $setup.error}] ++ $skipped)
    }
    # The context is the last line, after anything the hook printed
    let context = $setup.output | str trim | lines | last | from nuon
    let has_context = $before_all != null or $before_each != null
    let input = if $has_context { "$context | " } else { "" }
    let context_line = if $before_each != null {
        $"let context = ($context | to nuon) | merge \(($before_each) | default {}\)\n"
    } else if $has_context {
        $"let context = ($context | to nuon)\n"
    } else {
        ""
    }

    let tests = $commands
    | where role == test
    | par-each {|command|
        let call = $"($input)($command.name)"
        let body = if $after_each == null {
            $call
        } else {
            $"try { ($call) } finally { ($input)($after_each) }"
        }
        {file: $file test: $command.name} | merge (run-in-nu $file $"($context_line)($body)" | reject output)
    }

    let teardown = if $after_all == null {
        []
    } else {
        let all_input = if $before_all == null { "" } else { $"($context | to nuon) | " }
        let result = run-in-nu $file $"($all_input)($after_all)"
        if $result.status == pass {
            []
        } else {
            [{file: $file test: $"@after-all ($after_all)" status: fail error: $result.error}]
        }
    }
    $tests ++ $skipped ++ $teardown
}

# Check Nushell files: parse diagnostics, and `@test` commands
def main []: nothing -> nothing {
    print (help main)
}

# Report parse diagnostics; exit 1 if any file has one
#
# Without paths, checks every `.nu` file under the current directory.
def "main parse" [
    ...paths: path # files to check
]: nothing -> nothing {
    let files = if ($paths | is-empty) {
        glob **/*.nu --exclude [**/.git/**]
    } else {
        $paths
    }
    let diagnostics = $files | par-each {|file| file-diagnostics $file } | flatten
    for diagnostic in $diagnostics {
        print $"($diagnostic.file):($diagnostic.line):($diagnostic.column): ($diagnostic.severity): ($diagnostic.message)"
    }
    if ($diagnostics | is-not-empty) {
        exit 1
    }
}

# Run the `@test` commands of the given files, each in a fresh `nu`; exit 1 if one fails
#
# Hooks marked `@before-all`, `@before-each`, `@after-each` and `@after-all`
# run as `std/testing` documents them; see `run-file-tests`.
def "main test" [
    ...paths: path # files that define tests; they are sourced, so name test files only
]: nothing -> nothing {
    if ($paths | is-empty) {
        error make {
            msg: "`check.nu test` needs at least one test file"
            labels: [{text: "name the test files to run" span: (metadata $paths).span}]
        }
    }
    let results = $paths
    | each {|file| run-file-tests $file }
    | flatten
    | sort-by file test
    for result in $results {
        print $"($result.status) ($result.file): ($result.test)"
        if $result.status == fail {
            print ($result.error | lines | each {|line| $"    ($line)" } | str join (char newline))
        }
    }
    let failed = $results | where status == fail | length
    print $"tests: ($results | length), failed: ($failed)"
    if ($results | is-empty) or $failed > 0 {
        exit 1
    }
}
