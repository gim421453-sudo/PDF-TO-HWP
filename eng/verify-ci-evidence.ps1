param(
    [Parameter(Mandatory)][string]$Directory,
    [Parameter(Mandatory)][string]$ExpectedCommit,
    [ValidateSet('canonical','nuget','publish','license')][string]$Kind = 'canonical',
    [string]$ExecutablePath
)
$ErrorActionPreference = 'Stop'
try {
    . (Join-Path $PSScriptRoot 'ci-evidence-common.ps1')
    $graphs=@{}
    $hostModelPath=''
    if ($Kind -ceq 'publish') {
        . (Join-Path $PSScriptRoot 'publish-bundle-common.ps1')
        $root=Split-Path $PSScriptRoot -Parent
        Push-Location $root
        try { $sdk=(& dotnet --version 2>$null | Out-String).Trim(); if ($LASTEXITCODE -ne 0 -or $sdk -cne '10.0.404') { throw 'PUBLISH_SDK_INVALID' } } finally { Pop-Location }
        $dotnet=Get-Command dotnet -CommandType Application -ErrorAction Stop | Select-Object -First 1
        $hostModelPath=Join-Path (Split-Path $dotnet.Source -Parent) 'sdk/10.0.404/Microsoft.NET.HostModel.dll'
    }
    if ($Kind -ceq 'nuget') {
        . (Join-Path $PSScriptRoot 'nuget-audit-common.ps1')
        $root=Split-Path $PSScriptRoot -Parent
        $targets=@{
            'src/pdf2hwp.app/pdf2hwp.app.csproj'='net10.0-windows'
            'src/pdf2hwp.core/pdf2hwp.core.csproj'='net10.0'
            'src/pdf2hwp.infrastructure/pdf2hwp.infrastructure.csproj'='net10.0'
            'tests/pdf2hwp.tests/pdf2hwp.tests.csproj'='net10.0'
        }
        foreach ($project in $targets.Keys) {
            $full=Join-Path $root $project
            $assets=Join-Path (Split-Path $full -Parent) 'obj/project.assets.json'
            if (Test-Path -LiteralPath $assets -PathType Leaf) { $graphs["$project|$($targets[$project])"] = Get-RestorePackageGraph $full $targets[$project] }
        }
    }
    $hash = Assert-CiEvidenceFile $Directory $ExpectedCommit $Kind $graphs $ExecutablePath $hostModelPath
    if ($Kind -ceq 'license') {
        $file=Join-Path $Directory 'license-verification.summary.json'
        $evidence=Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -ErrorAction Stop
        $root=Split-Path $PSScriptRoot -Parent
        $actualCommit=(& git -C $root rev-parse HEAD 2>$null | Out-String).Trim()
        if ($LASTEXITCODE -ne 0 -or $actualCommit -cne $ExpectedCommit) { throw 'EVIDENCE_COMMIT_INVALID' }
        $statuses=@($evidence.nugetSignatures,$evidence.runtimeLicense,$evidence.pdfiumArchive,$evidence.pdfiumDll,$evidence.provenance,$evidence.attestation,$evidence.trustedRoot,$evidence.redistributionNotices)
        $exe=$null
        if ($null -ne $evidence.executableSha256) {
            $exe=Get-Item -LiteralPath $ExecutablePath -Force -ErrorAction Stop
            if ($exe.PSIsContainer -or ($exe.Attributes -band [IO.FileAttributes]::ReparsePoint) -or (Get-FileHash -LiteralPath $exe.FullName -Algorithm SHA256).Hash -cne $evidence.executableSha256) { throw 'EVIDENCE_LICENSE_EXE_MISMATCH' }
        }
        if (@($statuses | Where-Object { $_ -ceq 'PASS' }).Count -gt 0) {
            if ($null -eq $exe) { throw 'EVIDENCE_LICENSE_EXE_MISSING' }
            $runner=Join-Path $PSScriptRoot 'verify-license-assets.ps1'
            $privateAudit=Join-Path ([IO.Path]::GetTempPath()) ('pdf2hwp-license-reverify-' + [guid]::NewGuid().ToString('N'))
            if (Test-Path -LiteralPath $privateAudit) { throw 'EVIDENCE_LICENSE_TEMP_COLLISION' }
            $captured=@(& pwsh -NoProfile -File $runner -PublishDirectory $exe.DirectoryName -AuditDirectory $privateAudit 2>&1)
            if ($LASTEXITCODE -ne 0) { throw 'EVIDENCE_LICENSE_INDEPENDENT_REVERIFY_FAILED' }
            if ((Get-FileHash -LiteralPath $exe.FullName -Algorithm SHA256).Hash -cne $evidence.executableSha256) { throw 'EVIDENCE_LICENSE_EXE_MISMATCH' }
        }
        if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -cne $hash) { throw 'EVIDENCE_FILE_CHANGED' }
    }
    Write-Output "EVIDENCE_SECURITY_VERIFIED: SHA256=$hash"
} catch {
    Write-Output 'EVIDENCE_SECURITY_FAILED'
    exit 1
}
