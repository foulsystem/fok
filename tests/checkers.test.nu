# Tests of scripts/checkers.nu; run with: nu scripts/check.nu test tests/checkers.test.nu

use std/assert
use std/testing *
use ../scripts/checkers.nu [kernel-differences kube-bench-differences lynis-index]

# A check as `kernel-hardening-checker -m json` reports it
def kernel-check [
    name: string # option checked
    wants: string # value the checker wants
    --kind: string = kconfig # `kconfig`, `cmdline` or `sysctl`
    --passes # the check passes
]: nothing -> record {
    {option_name: $name type: $kind desired_val: $wants check_result_bool: $passes}
}

# A report of `kube-bench --json` with one group of results
def kube-bench-report [
    ...results: record<test_number: string, test_desc: string, status: string>
]: nothing -> record {
    {Controls: [{tests: [{results: $results}]}]}
}

const NOTHING = {unlisted: [] passing: []}
const MODULES = {kind: kconfig name: CONFIG_MODULES wants: "is not set" on: [aarch64 x86_64]}

@test
def "a failing check that is listed is no difference" []: nothing -> nothing {
    let report = [(kernel-check CONFIG_MODULES "is not set") (kernel-check CONFIG_BUG y --passes)]
    assert equal ($report | kernel-differences {open: [$MODULES]} aarch64) $NOTHING
}

@test
def "a failing check that is not listed is reported for this architecture" []: nothing -> nothing {
    let report = [(kernel-check CONFIG_MODULES "is not set")]
    let unlisted = $report | kernel-differences {open: []} aarch64 | get unlisted
    assert equal $unlisted [($MODULES | update on [aarch64])]
}

@test
def "a listed check that passes is reported" []: nothing -> nothing {
    let report = [(kernel-check CONFIG_MODULES "is not set" --passes)]
    let passing = $report | kernel-differences {open: [$MODULES]} aarch64 | get passing
    assert equal ($passing | select name part) [{name: CONFIG_MODULES part: open}]
}

@test
def "an entry is expected to fail on its architectures only" []: nothing -> nothing {
    let list = {open: [($MODULES | update on [x86_64])]}
    let report = [(kernel-check CONFIG_MODULES "is not set")]
    assert equal ($report | kernel-differences $list x86_64) $NOTHING
    assert equal ($report | kernel-differences $list aarch64 | get unlisted.name) [CONFIG_MODULES]
}

@test
def "an option checked twice is two checks" []: nothing -> nothing {
    let list = {open: [{kind: kconfig name: CONFIG_LSM wants: "*selinux*" on: [aarch64]}]}
    let report = [(kernel-check CONFIG_LSM "*selinux*") (kernel-check CONFIG_LSM "*yama*" --passes)]
    assert equal ($report | kernel-differences $list aarch64) $NOTHING
}

@test
def "a report is compared with the entries of its kinds only" []: nothing -> nothing {
    let list = {open: [$MODULES {kind: sysctl name: kernel.sysrq wants: "0" on: [aarch64]}]}
    let report = [(kernel-check kernel.sysrq "0" --kind sysctl)]
    assert equal ($report | kernel-differences $list aarch64) $NOTHING
}

@test
def "an entry outside open needs a reason" []: nothing -> nothing {
    let report = [(kernel-check CONFIG_MODULES "is not set")]
    assert error { $report | kernel-differences {open: [] waived: [$MODULES]} aarch64 }
    let waived = {open: [] waived: [($MODULES | insert reason "Cilium loads modules")]}
    assert equal ($report | kernel-differences $waived aarch64) $NOTHING
}

@test
def "a kube-bench check fails when one node fails it" []: nothing -> nothing {
    let reports = [
        (kube-bench-report {test_number: "4.1.1" test_desc: "Unit file" status: PASS})
        (kube-bench-report {test_number: "4.1.1" test_desc: "Unit file" status: FAIL})
    ]
    assert equal ($reports | kube-bench-differences {open: []} | get unlisted) [{check: "4.1.1" title: "Unit file"}]
}

@test
def "a kube-bench warning is a failure" []: nothing -> nothing {
    let reports = [(kube-bench-report {test_number: "4.1.1" test_desc: "Unit file" status: WARN})]
    assert equal ($reports | kube-bench-differences {open: [{check: "4.1.1" title: "Unit file"}]}) $NOTHING
}

@test
def "a listed kube-bench check that passes is reported" []: nothing -> nothing {
    let reports = [(kube-bench-report {test_number: "4.1.1" test_desc: "Unit file" status: PASS})]
    let passing = $reports | kube-bench-differences {open: [{check: "4.1.1" title: "Unit file"}]} | get passing
    assert equal $passing.check ["4.1.1"]
}

@test
def "the hardening index is read from the report" []: nothing -> nothing {
    assert equal ("lynis_version=3.1.7\nhardening_index=56\nsuggestion[]=USB-1000|x|-|-|\n" | lynis-index) 56
}

@test
def "a report without a hardening index is refused" []: nothing -> nothing {
    assert error { "lynis_version=3.1.7\n" | lynis-index }
}
