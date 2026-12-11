$script:MinimumExpectedTests = 122
function Get-TestResultCounts([string]$TrxPath) {
    if (-not (Test-Path -LiteralPath $TrxPath -PathType Leaf)) { throw 'TEST_RESULT_MISSING' }
    try {
        [xml]$trx = Get-Content -Raw -LiteralPath $TrxPath
        $c = $trx.TestRun.ResultSummary.Counters
        if ($null -eq $c) { throw 'missing counters' }
        $values = @{}
        foreach ($name in @('total','executed','passed','failed','notExecuted')) {
            $attribute = $c.Attributes[$name]
            $number = 0
            if ($null -eq $attribute -or $attribute.Value -cnotmatch '^(0|[1-9][0-9]*)$' -or -not [int]::TryParse($attribute.Value, [ref]$number)) { throw 'invalid counter' }
            $values[$name] = $number
        }
        [pscustomobject]$values
    } catch { throw 'TEST_RESULT_MALFORMED' }
}
function Get-TestResultStatus([string]$TrxPath) {
    $c = Get-TestResultCounts $TrxPath
    $executed=$c.executed; $passed=$c.passed; $failed=$c.failed; $notExecuted=$c.notExecuted; $total=$c.total
    if ($executed -eq 0) { throw 'TESTS_NOT_EXECUTED' }
    if ($failed -gt 0) { throw 'TEST_FAILURE' }
    if ($executed -lt $script:MinimumExpectedTests) { throw 'TEST_COUNT_BELOW_EXPECTED' }
    if ($passed -ne $executed -or $notExecuted -ne 0 -or $total -ne $executed) { throw 'TEST_SKIPPED_OR_NOT_EXECUTED' }
    'TEST_EXECUTION_VERIFIED'
}
