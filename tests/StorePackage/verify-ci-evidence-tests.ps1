$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'eng/ci-evidence-common.ps1')
. (Join-Path $root 'eng/verify-test-results.ps1')
$commit = '0123456789abcdef0123456789abcdef01234567'
$valid = [ordered]@{schemaVersion=1;kind='canonical';testedCommit=$commit;sdkVersion='10.0.404';result='PASS';errorCode='NONE';restoreStatus='PASS';buildStatus='PASS';testStatus='PASS';totalTests=122;executedTests=122;passedTests=122;failedTests=0;skippedTests=0}
$count = 0
function Assert-Rejected([object]$Value) {
    try { Assert-CiEvidence $Value $commit } catch { $script:count++; return }
    throw 'UNSAFE_EVIDENCE_ACCEPTED'
}
$secrets = @('Authorization: Bearer synthetic','Authorization: Basic synthetic','ghp_synthetic123','api_key=synthetic','access_token=synthetic','refresh_token=synthetic','client_secret=synthetic','password=synthetic','Cookie: synthetic','https://user:synthetic@example.invalid','%73ynthetic','C:\Users\synthetic\file','/home/synthetic/file','\\server\synthetic\file','../synthetic','{"nested":{"secret":"synthetic"}}')
foreach ($secret in $secrets) { $copy = [ordered]@{}; foreach($k in $valid.Keys){$copy[$k]=$valid[$k]}; $copy.errorCode=$secret; Assert-Rejected ([pscustomobject]$copy) }
$extra = [ordered]@{}; foreach($k in $valid.Keys){$extra[$k]=$valid[$k]}; $extra['unexpected']='synthetic'; Assert-Rejected ([pscustomobject]$extra)
foreach ($change in @(@('testedCommit','../path'),@('sdkVersion','1.0.0'),@('result','PASS synthetic'),@('executedTests',0),@('failedTests',1),@('skippedTests',1),@('totalTests',$null))) {
    $copy=[ordered]@{}; foreach($k in $valid.Keys){$copy[$k]=$valid[$k]}; $copy[$change[0]]=$change[1]; Assert-Rejected ([pscustomobject]$copy)
}
Assert-CiEvidence ([pscustomobject]$valid) $commit
$count++
$dir = Join-Path ([IO.Path]::GetTempPath()) ('pdf2hwp-evidence-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir -ErrorAction Stop | Out-Null
try {
    $trx = Join-Path $dir 'result.trx'
    $e = New-CanonicalEvidence $commit '10.0.404' 0 0 -1 'TEST_EXECUTION_BLOCKED' $trx
    if ($e.result -cne 'FAIL' -or $null -ne $e.executedTests -or $e.testStatus -cne 'NOT_RUN') { throw 'MISSING_TRX_NOT_DISTINGUISHED' }
    $count++
    Set-Content -LiteralPath $trx -Value "<TestRun><ResultSummary><Counters total='0' executed='0' passed='0' failed='0' notExecuted='0'/></ResultSummary></TestRun>"
    $e = New-CanonicalEvidence $commit '10.0.404' 0 0 1 'TESTS_NOT_EXECUTED' $trx
    if ($e.result -cne 'FAIL' -or $e.executedTests -ne 0 -or $e.testStatus -cne 'FAIL') { throw 'ZERO_TESTS_NOT_REJECTED' }
    $count++
    Set-Content -LiteralPath $trx -Value "<TestRun><ResultSummary><Counters total='122' executed='122' passed='122' failed='0' notExecuted='0'/></ResultSummary></TestRun>"
    $e = New-CanonicalEvidence $commit '10.0.404' 0 0 0 'TEST_EXECUTION_VERIFIED' $trx
    if ($e.result -cne 'PASS' -or $e.executedTests -ne 122) { throw 'CANONICAL_EVIDENCE_INVALID' }
    $count++
    $snapshotDir = Join-Path $dir 'snapshot'
    New-Item -ItemType Directory -Path $snapshotDir -ErrorAction Stop | Out-Null
    $snapshotPath = Join-Path $snapshotDir 'canonical-verification.summary.json'
    $valid | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $snapshotPath -Encoding utf8
    $snapshotHash = Assert-CiEvidenceFile $snapshotDir $commit
    Assert-CiEvidenceSnapshot $snapshotDir $commit $snapshotHash
    $count++
    Add-Content -LiteralPath $snapshotPath -Value ' '
    try { Assert-CiEvidenceSnapshot $snapshotDir $commit $snapshotHash; throw 'SNAPSHOT_MUTATION_ACCEPTED' } catch { if ($_.Exception.Message -cne 'EVIDENCE_SNAPSHOT_CHANGED') { throw } }
    $count++
    $valid | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $snapshotPath -Encoding utf8
    Set-Content -LiteralPath (Join-Path $snapshotDir 'unexpected.txt') -Value 'synthetic'
    try { Assert-CiEvidenceSnapshot $snapshotDir $commit $snapshotHash; throw 'SNAPSHOT_EXTRA_FILE_ACCEPTED' } catch { if ($_.Exception.Message -cne 'EVIDENCE_FILE_INVALID') { throw } }
    $count++
} finally { Remove-Item -LiteralPath $dir -Recurse -Force }
Write-Output "CI_EVIDENCE_SYNTHETIC_PASS: cases=$count"
