$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'eng/ci-evidence-common.ps1')
$parent = [IO.Path]::GetFullPath((Join-Path $root 'artifacts')).TrimEnd('\') + '\'
$base = Join-Path $parent ('gate-test-' + [guid]::NewGuid().ToString('N'))
if (-not ([IO.Path]::GetFullPath($base)).StartsWith($parent,[StringComparison]::OrdinalIgnoreCase)) { throw 'TEST_PATH_INVALID' }
New-Item -ItemType Directory -Path (Join-Path $base 'eng'),(Join-Path $base 'artifacts/ci-private/canonical'),(Join-Path $base 'artifacts/ci-public') -Force | Out-Null
$oldCommit=$env:EXPECTED_COMMIT; $oldOutput=$env:GITHUB_OUTPUT
try {
    foreach ($name in @('ci-evidence-common.ps1','stage-ci-evidence.ps1','verify-ci-evidence.ps1','invoke-ci-evidence-gate.ps1')) { Copy-Item -LiteralPath (Join-Path $root "eng/$name") -Destination (Join-Path $base "eng/$name") }
    $env:EXPECTED_COMMIT='0123456789abcdef0123456789abcdef01234567'
    $env:GITHUB_OUTPUT=Join-Path $base 'output.txt'
    $valid=[ordered]@{schemaVersion=1;kind='canonical';testedCommit=$env:EXPECTED_COMMIT;sdkVersion='10.0.404';result='PASS';errorCode='NONE';restoreStatus='PASS';buildStatus='PASS';testStatus='PASS';totalTests=122;executedTests=122;passedTests=122;failedTests=0;skippedTests=0}
    $source=Join-Path $base 'artifacts/ci-private/canonical/canonical-verification.summary.json'
    $valid | ConvertTo-Json | Set-Content -LiteralPath $source -Encoding utf8
    $gate=Join-Path $base 'eng/invoke-ci-evidence-gate.ps1'
    $output=@(& pwsh -NoProfile -File $gate -Kind canonical 2>&1)
    if ($LASTEXITCODE -ne 0 -or $output -cnotcontains 'CI_EVIDENCE_GATE_PASS' -or @(Get-Content -LiteralPath $env:GITHUB_OUTPUT).Count -ne 1 -or (Get-Content -LiteralPath $env:GITHUB_OUTPUT -Raw).Trim() -cne 'approved=true') { throw 'VALID_GATE_REJECTED' }
    $stage=Join-Path $base 'artifacts/ci-public/canonical'
    $file=Join-Path $stage 'canonical-verification.summary.json'
    $h=[IO.File]::OpenRead($file)
    try { $id=Get-CiFileIdentity $h; $size=$h.Length; $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($h)) } finally { $h.Dispose() }
    Assert-CiStagedFile $stage 'canonical-verification.summary.json' $hash $id $size
    $replacement=Join-Path $base 'replacement'
    Copy-Item -LiteralPath $file -Destination $replacement
    Move-Item -LiteralPath $replacement -Destination $file -Force
    try { Assert-CiStagedFile $stage 'canonical-verification.summary.json' $hash $id $size; throw 'FILE_REPLACEMENT_ACCEPTED' } catch { if ($_.Exception.Message -cne 'EVIDENCE_FINAL_MISMATCH') { throw } }
    Add-Content -LiteralPath $file -Value ' '
    try { Assert-CiStagedFile $stage 'canonical-verification.summary.json' $hash $id $size; throw 'FILE_MUTATION_ACCEPTED' } catch { if ($_.Exception.Message -cne 'EVIDENCE_FINAL_MISMATCH') { throw } }
    Set-Content -LiteralPath (Join-Path $stage 'extra.log') -Value 'synthetic'
    try { Assert-CiStagedFile $stage 'canonical-verification.summary.json' $hash $id $size; throw 'EXTRA_FILE_ACCEPTED' } catch { if ($_.Exception.Message -cne 'EVIDENCE_FILE_INVALID') { throw } }
    if (-not ([IO.Path]::GetFullPath($stage)).StartsWith(([IO.Path]::GetFullPath($base).TrimEnd('\') + '\'),[StringComparison]::OrdinalIgnoreCase)) { throw 'TEST_CLEANUP_PATH_INVALID' }
    Remove-Item -LiteralPath $stage -Recurse -Force
    $env:GITHUB_OUTPUT=Join-Path $base 'failed-output.txt'
    $valid['syntheticSecret']='ghp_synthetic_should_never_appear'
    $valid | ConvertTo-Json | Set-Content -LiteralPath $source -Encoding utf8
    $output=@(& pwsh -NoProfile -File $gate -Kind canonical 2>&1 | ForEach-Object { [string]$_ })
    if ($LASTEXITCODE -eq 0 -or ($output -join ' ') -match 'ghp_synthetic_should_never_appear' -or (Test-Path -LiteralPath $env:GITHUB_OUTPUT)) { throw 'UNSAFE_GATE_FAILURE' }
    $valid.Remove('syntheticSecret')
    $valid | ConvertTo-Json | Set-Content -LiteralPath $source -Encoding utf8
    $env:EXPECTED_COMMIT='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $output=@(& pwsh -NoProfile -File $gate -Kind canonical 2>&1)
    if ($LASTEXITCODE -eq 0 -or (Test-Path -LiteralPath $env:GITHUB_OUTPUT)) { throw 'WRONG_COMMIT_ACCEPTED' }
    $env:EXPECTED_COMMIT=$valid.testedCommit
    Remove-Item -LiteralPath $source -Force
    $output=@(& pwsh -NoProfile -File $gate -Kind canonical 2>&1)
    if ($LASTEXITCODE -eq 0 -or (Test-Path -LiteralPath $env:GITHUB_OUTPUT)) { throw 'MISSING_EVIDENCE_ACCEPTED' }
    $link=Join-Path $base 'junction'
    $reparseCount=0
    try { New-Item -ItemType Junction -Path $link -Target (Join-Path $base 'artifacts/ci-private/canonical') -ErrorAction Stop | Out-Null; $reparseCount=1 } catch [System.ComponentModel.Win32Exception] { if ($_.Exception.NativeErrorCode -ne 5) { throw } }
    if ($reparseCount) {
        try { Assert-CiStagedFile $link 'canonical-verification.summary.json' $hash $id $size; throw 'REPARSE_ACCEPTED' } catch { if ($_.Exception.Message -cne 'EVIDENCE_PATH_REPARSE') { throw } }
        Remove-Item -LiteralPath $link -Force
    }
    Write-Output "EVIDENCE_GATE_SYNTHETIC_PASS: cases=$($reparseCount + 8); reparse_skipped=$(1 - $reparseCount)"
} finally {
    $env:EXPECTED_COMMIT=$oldCommit; $env:GITHUB_OUTPUT=$oldOutput
    if (-not ([IO.Path]::GetFullPath($base)).StartsWith($parent,[StringComparison]::OrdinalIgnoreCase)) { throw 'TEST_CLEANUP_PATH_INVALID' }
    Remove-Item -LiteralPath $base -Recurse -Force
}
