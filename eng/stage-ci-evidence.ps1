param(
    [Parameter(Mandatory)][string]$SourceDirectory,
    [Parameter(Mandatory)][string]$StagingDirectory,
    [Parameter(Mandatory)][string]$ExpectedCommit,
    [Parameter(Mandatory)][ValidateSet('canonical','nuget','publish','license')][string]$Kind,
    [string]$ExecutablePath
)
$ErrorActionPreference = 'Stop'
$sourceHandle = $null
$stagedHandle = $null
try {
    . (Join-Path $PSScriptRoot 'ci-evidence-common.ps1')
    $root = [IO.Path]::GetFullPath((Split-Path $PSScriptRoot -Parent)).TrimEnd('\') + '\'
    $stage = [IO.Path]::GetFullPath($StagingDirectory).TrimEnd('\')
    if (-not $stage.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) -or (Test-Path -LiteralPath $stage)) { throw 'EVIDENCE_STAGING_PATH_INVALID' }
    $parent = Get-Item -LiteralPath (Split-Path $stage -Parent) -Force -ErrorAction Stop
    while ($null -ne $parent) {
        if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'EVIDENCE_PATH_REPARSE' }
        $parent = $parent.Parent
    }
    $name = switch ($Kind) { 'canonical' {'canonical-verification.summary.json'} 'nuget' {'nuget-verification.summary.json'} 'publish' {'publish-verification.summary.json'} 'license' {'license-verification.summary.json'} }
    $source = Join-Path $SourceDirectory $name
    $file = Get-Item -LiteralPath $source -Force -ErrorAction Stop
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'EVIDENCE_FILE_INVALID' }
    $sourceHandle = [IO.File]::Open($file.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    $verifier = Join-Path $PSScriptRoot 'verify-ci-evidence.ps1'
    $arguments = @('-NoProfile','-File',$verifier,'-Directory',$SourceDirectory,'-ExpectedCommit',$ExpectedCommit,'-Kind',$Kind)
    if ($ExecutablePath) { $arguments += @('-ExecutablePath',$ExecutablePath) }
    $null = @(& pwsh @arguments 2>&1)
    if ($LASTEXITCODE -ne 0) { throw 'EVIDENCE_SOURCE_VERIFICATION_FAILED' }
    $sourceHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($sourceHandle))
    $sourceHandle.Position = 0
    New-Item -ItemType Directory -Path $stage -ErrorAction Stop | Out-Null
    $target = Join-Path $stage $name
    $stagedHandle = [IO.File]::Open($target, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::Read)
    $sourceHandle.CopyTo($stagedHandle)
    $stagedHandle.Flush($true)
    $stagedHandle.Position = 0
    $stagedHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stagedHandle))
    if ($sourceHash -cne $stagedHash -or $sourceHandle.Length -ne $stagedHandle.Length) { throw 'EVIDENCE_STAGING_MISMATCH' }
    $stagedIdentity = Get-CiFileIdentity $stagedHandle
    $stagedHandle.Dispose()
    $stagedHandle = [IO.File]::Open($target, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    if ((Get-CiFileIdentity $stagedHandle) -cne $stagedIdentity -or [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stagedHandle)) -cne $stagedHash) { throw 'EVIDENCE_STAGING_CHANGED' }
    $arguments[4] = $stage
    $null = @(& pwsh @arguments 2>&1)
    if ($LASTEXITCODE -ne 0) { throw 'EVIDENCE_STAGING_VERIFICATION_FAILED' }
    if (@(Get-ChildItem -LiteralPath $stage -Force).Count -ne 1) { throw 'EVIDENCE_STAGING_FILE_LIST_INVALID' }
    $stagedHandle.Position = 0
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stagedHandle)) -cne $stagedHash) { throw 'EVIDENCE_STAGING_CHANGED' }
    Write-Output "EVIDENCE_STAGING_VERIFIED: SHA256=$stagedHash"
    Write-Output "EVIDENCE_STAGING_ID=$stagedIdentity"
    Write-Output "EVIDENCE_STAGING_SIZE=$($stagedHandle.Length)"
} catch {
    Write-Output 'EVIDENCE_STAGING_FAILED'
    exit 1
} finally {
    if ($null -ne $stagedHandle) { $stagedHandle.Dispose() }
    if ($null -ne $sourceHandle) { $sourceHandle.Dispose() }
}
