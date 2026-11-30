$script:MinimumExpectedTests = 122
function Get-TestResultStatus([string]$TrxPath) {
    if (-not (Test-Path -LiteralPath $TrxPath -PathType Leaf)) { throw 'TEST_RESULT_MISSING' }
    try { [xml]$trx = Get-Content -Raw -LiteralPath $TrxPath; $c = $trx.TestRun.ResultSummary.Counters; if ($null -eq $c) { throw 'Missing counters' }; $executed=[int]$c.executed; $passed=[int]$c.passed; $failed=[int]$c.failed; $notExecuted=[int]$c.notExecuted; $total=[int]$c.total } catch { throw 'TEST_RESULT_MALFORMED' }
    if ($executed -eq 0) { throw 'TESTS_NOT_EXECUTED' }
    if ($failed -gt 0) { throw 'TEST_FAILURE' }
    if ($executed -lt $script:MinimumExpectedTests) { throw 'TEST_COUNT_BELOW_EXPECTED' }
    if ($passed -ne $executed -or $notExecuted -ne 0 -or $total -ne $executed) { throw 'TEST_SKIPPED_OR_NOT_EXECUTED' }
    'TEST_EXECUTION_VERIFIED'
}
