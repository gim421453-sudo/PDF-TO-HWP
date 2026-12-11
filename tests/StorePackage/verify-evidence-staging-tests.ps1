$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'eng/ci-evidence-common.ps1')
$base = Join-Path (Join-Path $root 'artifacts') ('evidence-staging-test-' + [guid]::NewGuid().ToString('N'))
$expectedRoot = [IO.Path]::GetFullPath((Join-Path $root 'artifacts')).TrimEnd('\') + '\'
if (-not ([IO.Path]::GetFullPath($base)).StartsWith($expectedRoot, [StringComparison]::OrdinalIgnoreCase)) { throw 'TEST_PATH_INVALID' }
New-Item -ItemType Directory -Path $base -ErrorAction Stop | Out-Null
try {
    $source = Join-Path $base 'source'
    New-Item -ItemType Directory -Path $source -ErrorAction Stop | Out-Null
    $commit = '0123456789abcdef0123456789abcdef01234567'
    $data = [ordered]@{schemaVersion=1;kind='canonical';testedCommit=$commit;sdkVersion='10.0.404';result='PASS';errorCode='NONE';restoreStatus='PASS';buildStatus='PASS';testStatus='PASS';totalTests=122;executedTests=122;passedTests=122;failedTests=0;skippedTests=0}
    $path = Join-Path $source 'canonical-verification.summary.json'
    $data | ConvertTo-Json | Set-Content -LiteralPath $path -Encoding utf8
    $script = Join-Path $root 'eng/stage-ci-evidence.ps1'
    $stage = Join-Path $base 'approved'
    $output = @(& pwsh -NoProfile -File $script -SourceDirectory $source -StagingDirectory $stage -ExpectedCommit $commit -Kind canonical 2>&1)
    if ($LASTEXITCODE -ne 0 -or @($output | Where-Object { $_ -match '^EVIDENCE_STAGING_VERIFIED: SHA256=[0-9A-F]{64}$' }).Count -ne 1) { throw 'VALID_EVIDENCE_REJECTED' }
    if ((Get-FileHash -LiteralPath $path).Hash -cne (Get-FileHash -LiteralPath (Join-Path $stage 'canonical-verification.summary.json')).Hash) { throw 'STAGED_CONTENT_MISMATCH' }
    $stagedPath = Join-Path $stage 'canonical-verification.summary.json'
    $locked = [IO.File]::Open($stagedPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try {
        $blocked = $false
        try { [IO.File]::Move($stagedPath, (Join-Path $stage 'moved.json')) } catch [IO.IOException] { $blocked = $true }
        if (-not $blocked) { throw 'LOCKED_FILE_REPLACEMENT_NOT_BLOCKED' }
    } finally { $locked.Dispose() }
    $replacementPath = Join-Path $base 'identical-replacement.json'
    [IO.File]::Copy($stagedPath, $replacementPath)
    $firstHandle = [IO.File]::OpenRead($stagedPath)
    $replacementHandle = [IO.File]::OpenRead($replacementPath)
    try {
        if ((Get-CiFileIdentity $firstHandle) -ceq (Get-CiFileIdentity $replacementHandle)) { throw 'IDENTICAL_REPLACEMENT_NOT_DISTINGUISHED' }
        if ((Get-FileHash -LiteralPath $stagedPath).Hash -cne (Get-FileHash -LiteralPath $replacementPath).Hash) { throw 'REPLACEMENT_FIXTURE_MISMATCH' }
    } finally { $firstHandle.Dispose(); $replacementHandle.Dispose() }
    $null = @(& pwsh -NoProfile -File $script -SourceDirectory $source -StagingDirectory $stage -ExpectedCommit $commit -Kind canonical 2>&1)
    if ($LASTEXITCODE -eq 0) { throw 'EXISTING_STAGE_ACCEPTED' }
    Set-Content -LiteralPath (Join-Path $source 'unexpected.log') -Value 'synthetic'
    $null = @(& pwsh -NoProfile -File $script -SourceDirectory $source -StagingDirectory (Join-Path $base 'extra') -ExpectedCommit $commit -Kind canonical 2>&1)
    if ($LASTEXITCODE -eq 0) { throw 'EXTRA_FILE_ACCEPTED' }
    Write-Output 'EVIDENCE_STAGING_SYNTHETIC_PASS: cases=6'
} finally {
    if (-not ([IO.Path]::GetFullPath($base)).StartsWith($expectedRoot, [StringComparison]::OrdinalIgnoreCase)) { throw 'TEST_CLEANUP_PATH_INVALID' }
    Remove-Item -LiteralPath $base -Recurse -Force
}
