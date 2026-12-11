param([Parameter(Mandatory)][ValidateSet('canonical','nuget','publish','license')][string]$Kind)
$ErrorActionPreference = 'Stop'
try {
    . (Join-Path $PSScriptRoot 'ci-evidence-common.ps1')
    if ($env:EXPECTED_COMMIT -cnotmatch '^[0-9a-f]{40}$' -or -not $env:GITHUB_OUTPUT) { throw 'CI_GATE_CONTEXT_INVALID' }
    $root = Split-Path $PSScriptRoot -Parent
    $source = Join-Path $root "artifacts/ci-private/$Kind"
    $stage = Join-Path $root "artifacts/ci-public/$Kind"
    $arguments = @('-NoProfile','-File',(Join-Path $PSScriptRoot 'stage-ci-evidence.ps1'),'-SourceDirectory',$source,'-StagingDirectory',$stage,'-ExpectedCommit',$env:EXPECTED_COMMIT,'-Kind',$Kind)
    if ($Kind -cin @('publish','license')) { $arguments += @('-ExecutablePath',(Join-Path $root 'artifacts/ci-publish/PDF2HWP.exe')) }
    $output = @(& pwsh @arguments 2>&1 | ForEach-Object { [string]$_ })
    if ($LASTEXITCODE -ne 0) { throw 'CI_STAGE_FAILED' }
    $hashLines = @($output | Where-Object { $_ -cmatch '^EVIDENCE_STAGING_VERIFIED: SHA256=[0-9A-F]{64}$' })
    $idLines = @($output | Where-Object { $_ -cmatch '^EVIDENCE_STAGING_ID=[0-9A-F]{8}:[0-9A-F]{16}$' })
    $sizeLines = @($output | Where-Object { $_ -cmatch '^EVIDENCE_STAGING_SIZE=[0-9]{1,7}$' })
    if ($output.Count -ne 3 -or $hashLines.Count -ne 1 -or $idLines.Count -ne 1 -or $sizeLines.Count -ne 1) { throw 'CI_STAGE_OUTPUT_INVALID' }
    $name = "$Kind-verification.summary.json"
    Assert-CiStagedFile $stage $name ($hashLines[0].Substring(34)) ($idLines[0].Substring(20)) ([long]$sizeLines[0].Substring(22))
    'approved=true' | Add-Content -LiteralPath $env:GITHUB_OUTPUT -Encoding utf8
    Write-Output 'CI_EVIDENCE_GATE_PASS'
} catch {
    Write-Output 'CI_EVIDENCE_GATE_FAILED'
    exit 1
}
