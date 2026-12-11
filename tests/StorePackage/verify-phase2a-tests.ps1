$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'eng/verify-test-results.ps1')
function Fixture([int]$executed,[int]$passed,[int]$failed,[int]$notExecuted,[int]$total) { "<TestRun><ResultSummary><Counters total='$total' executed='$executed' passed='$passed' failed='$failed' notExecuted='$notExecuted'/></ResultSummary></TestRun>" }
function WriteNewFixture([string]$Path,[string]$Content) {
 $stream=[IO.File]::Open($Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
 try { $bytes=[Text.UTF8Encoding]::new($false).GetBytes($Content); $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }
}
$testDirectory=Join-Path ([IO.Path]::GetTempPath()) ('pdf2hwp-trx-selftest-' + [guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $testDirectory) { throw 'TRX_SELF_TEST_TEMP_COLLISION' }
New-Item -ItemType Directory -Path $testDirectory -ErrorAction Stop | Out-Null
try {
 foreach($case in @(@(0,0,0,0,0),@(122,122,0,0,122),@(121,121,0,0,121),@(123,122,1,0,123),@(123,122,0,1,123))) {
  $tmp=Join-Path $testDirectory ([guid]::NewGuid().ToString('N') + '.trx')
  WriteNewFixture $tmp (Fixture $case[0] $case[1] $case[2] $case[3] $case[4])
  $expected=if($case[0] -eq 122){'TEST_EXECUTION_VERIFIED'}elseif($case[0] -eq 0){'TESTS_NOT_EXECUTED'}elseif($case[2] -gt 0){'TEST_FAILURE'}elseif($case[3] -gt 0){'TEST_SKIPPED_OR_NOT_EXECUTED'}else{'TEST_COUNT_BELOW_EXPECTED'}
  try { $actual=Get-TestResultStatus $tmp; if($expected -ne 'TEST_EXECUTION_VERIFIED'){throw "Unexpected result $actual"} } catch { if($_.Exception.Message -notmatch $expected){throw} }
 }
 $missing=Join-Path $testDirectory ([guid]::NewGuid().ToString('N') + '.trx')
 try { Get-TestResultStatus $missing; throw 'missing TRX accepted' } catch { if($_.Exception.Message -notmatch 'TEST_RESULT_MISSING'){throw} }
 $malformed=Join-Path $testDirectory ([guid]::NewGuid().ToString('N') + '.trx')
 WriteNewFixture $malformed '<bad'
 try { Get-TestResultStatus $malformed; throw 'malformed TRX accepted' } catch { if($_.Exception.Message -notmatch 'TEST_RESULT_MALFORMED'){throw} }
} finally { Remove-Item -LiteralPath $testDirectory -Recurse -Force -ErrorAction SilentlyContinue }
Write-Output 'VERIFY_TEST_RESULT_SELF_TEST_PASS'
