param([string]$ReportPath = 'artifacts\ci-evidence\nuget-vulnerability-report.json', [string]$CiEvidenceDirectory)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'nuget-audit-common.ps1')
$solution = Join-Path $root 'PDF2HWP.sln'
$appFrameworkFallback = ([xml](Get-Content -Raw -LiteralPath (Join-Path $root 'Directory.Build.props'))).Project.PropertyGroup |
    Where-Object TargetFramework | Select-Object -ExpandProperty TargetFramework -First 1
[xml]$buildProps = Get-Content -Raw -LiteralPath (Join-Path $root 'Directory.Build.props')
$runtimeVersion = $buildProps.Project.PropertyGroup | Where-Object RuntimeFrameworkVersion | Select-Object -ExpandProperty RuntimeFrameworkVersion -First 1
if (-not $runtimeVersion -or $runtimeVersion -ne '10.0.15') { throw 'SECURITY_AUDIT_NOT_VERIFIED: RUNTIME_POLICY_MISSING_OR_CHANGED' }
$reportPathResolved = if ([IO.Path]::IsPathRooted($ReportPath)) { $ReportPath } else { Join-Path $root $ReportPath }
New-Item -ItemType Directory -Force -Path (Split-Path $reportPathResolved -Parent) | Out-Null
$logPath = [IO.Path]::ChangeExtension($reportPathResolved, '.log')
$summaryPath = [IO.Path]::ChangeExtension($reportPathResolved, '.summary.json')
$log = [System.Collections.Generic.List[string]]::new()
$findings = [System.Collections.Generic.List[object]]::new()
$inventoryReports = [ordered]@{}
$vulnerabilityReports = [ordered]@{}
$packageGraphs = @{}
$safeGraphs = [System.Collections.Generic.List[object]]::new()
$wapprojPath = 'src/Pdf2Hwp.StorePackage/Pdf2Hwp.StorePackage.wapproj'
$requiredAppPackages = @('bblanchon.PDFium.Win32','PDFtoImage','PdfPig','SkiaSharp','SkiaSharp.NativeAssets.Win32')
$status = 'SECURITY_AUDIT_NOT_VERIFIED'
$runtimeServicing = $null
$currentReportEvidence = $null
$testedCommit = (& git -C $root rev-parse HEAD 2>$null | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $testedCommit -cnotmatch '^[0-9a-f]{40}$') { throw 'SECURITY_AUDIT_COMMIT_INVALID' }
if ($env:EXPECTED_COMMIT -and $testedCommit -cne $env:EXPECTED_COMMIT) { throw 'SECURITY_AUDIT_COMMIT_MISMATCH' }

function Write-NuGetPublicEvidence([object]$Evidence) {
    if ([string]::IsNullOrWhiteSpace($CiEvidenceDirectory)) { return }
    New-Item -ItemType Directory -Path $CiEvidenceDirectory -Force | Out-Null
    $path=Join-Path $CiEvidenceDirectory 'nuget-verification.summary.json'
    $Evidence | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $path -Encoding utf8
    $verifier=Join-Path $PSScriptRoot 'verify-ci-evidence.ps1'
    $null = & pwsh -NoProfile -File $verifier -Directory $CiEvidenceDirectory -ExpectedCommit $testedCommit -Kind nuget 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'SECURITY_AUDIT_EVIDENCE_VERIFICATION_FAILED' }
}

function Invoke-PackageList([string[]]$Arguments, [string]$Name) {
    $log.Add('PACKAGE_LIST_STARTED')
    $output = @(& dotnet @Arguments 2>&1)
    $code = $LASTEXITCODE
    if ($code -ne 0) { throw 'SECURITY_AUDIT_COMMAND_FAILED' }
    ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
}

try {
    $solutionProjects = @(Get-SolutionPackageProjects $solution $root)
    $wapprojFull = Join-Path $root ($wapprojPath -replace '/', '\')
    if (-not (Test-Path -LiteralPath $wapprojFull -PathType Leaf)) { throw 'SECURITY_AUDIT_NOT_VERIFIED: WAP_EXCLUSION_PROJECT_MISSING' }
    $solutionText = Get-Content -LiteralPath $solution -Raw
    if ($solutionText -notmatch [regex]::Escape($wapprojPath.Replace('/','\'))) { throw 'SECURITY_AUDIT_NOT_VERIFIED: WAP_EXCLUSION_NOT_IN_SOLUTION' }
    $log.Add("AUDITABLE_CSPROJ_COUNT=$($solutionProjects.Count)")
    $log.Add("EXCLUDED_WAPPROJ=$wapprojPath reason=DesktopBridge packaging project has no PackageReference graph; its referenced app project is audited separately.")

    $runtimeMetadataUri = 'https://builds.dotnet.microsoft.com/dotnet/release-metadata/10.0/releases.json'
    $log.Add("=== Microsoft .NET 10 runtime servicing metadata: $runtimeMetadataUri ===")
    try {
        $metadataResponse = Invoke-WebRequest -Uri $runtimeMetadataUri -TimeoutSec 30
        $runtimeServicing = Assert-RuntimeReleaseMetadata ([string]$metadataResponse.Content) $runtimeVersion
    } catch {
        throw 'SECURITY_AUDIT_RUNTIME_METADATA_FAILED'
    }
    $log.Add("RUNTIME_SERVICING=$($runtimeServicing.status) pinned=$($runtimeServicing.pinned) latest=$($runtimeServicing.latest)")

    foreach ($projectRelative in $solutionProjects) {
        $projectFull = Join-Path $root ($projectRelative -replace '/', '\')
        $frameworks = @(Get-ProjectTargetFrameworks $projectFull $appFrameworkFallback)
        $projectKey = $projectRelative.ToLowerInvariant()
        $frameworkMap = @{ $projectKey = $frameworks }

        $restoreArguments = @('restore',$projectFull,'-p:NuGetAudit=false','-m:1')
        if ($projectRelative -eq 'src/pdf2hwp.app/pdf2hwp.app.csproj') {
            $restoreArguments += @('--runtime','win-x64',"-p:RuntimeFrameworkVersion=$runtimeVersion")
        }
        $log.Add("=== restore $projectRelative ===")
        $restoreOutput = @(& dotnet @restoreArguments 2>&1)
        $restoreCode = $LASTEXITCODE
        if ($restoreCode -ne 0) { throw 'SECURITY_AUDIT_RESTORE_FAILED' }

        foreach ($framework in $frameworks) {
            $reportFrameworkMap = @{ $projectKey = @($framework) }
            $packageGraph = Get-RestorePackageGraph $projectFull $framework
            $graphMap = @{ "$projectKey|$framework" = $packageGraph }
            $packageGraphs["$projectRelative|$framework"] = $packageGraph
            $commonArgs = @('package','list','--project',$projectFull,'--no-restore','--framework',$framework,'--include-transitive','--format','json','--output-version','1')

            $inventoryJson = Invoke-PackageList $commonArgs "inventory:${projectRelative}:$framework"
            $currentReportEvidence = $null
            $inventory = ConvertFrom-NuGetAuditReport $inventoryJson @($projectRelative) $reportFrameworkMap $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $graphMap
            $inventoryReports["$projectRelative|$framework"] = $inventory.report
            if ($projectRelative -eq 'src/pdf2hwp.app/pdf2hwp.app.csproj') {
                $null = Assert-RequiredAppPackages $inventory $root
            }

            $vulnerabilityArgs = @('package','list','--project',$projectFull,'--no-restore','--framework',$framework,'--vulnerable','--include-transitive','--format','json','--output-version','1')
            $vulnerabilityJson = Invoke-PackageList $vulnerabilityArgs "vulnerability:${projectRelative}:$framework"
            $currentReportEvidence = $null
            $audit = ConvertFrom-NuGetAuditReport $vulnerabilityJson @($projectRelative) $reportFrameworkMap $root
            $vulnerabilityReports["$projectRelative|$framework"] = $audit.report
            foreach ($finding in $audit.findings) { $findings.Add($finding) }
            $safeGraphs.Add((New-SafeNuGetGraphEvidence $projectRelative $framework $packageGraph @($audit.findings)))
        }
    }

    $status = if ($findings.Count -gt 0) { 'VULNERABILITIES_FOUND' } else { 'APP_NUGET_GRAPH_VERIFIED_RUNTIME_PATCH_CURRENT' }
    $summary = New-SafeNuGetAuditEvidence $testedCommit @($safeGraphs) $runtimeServicing.status $(if($findings.Count -gt 0){'FAIL'}else{'PASS'})
    $log | Set-Content -LiteralPath $logPath -Encoding utf8
    $summary | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $reportPathResolved -Encoding utf8
    $summary | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $summaryPath -Encoding utf8
    Write-NuGetPublicEvidence $summary
    if ($findings.Count -gt 0) { throw "NUGET_VULNERABILITIES_FOUND: $($findings.Count) package entries; see $summaryPath" }
    Write-Output "APP_NUGET_GRAPH_VERIFIED_RUNTIME_PATCH_CURRENT: projects=$($solutionProjects.Count) frameworks=$($inventoryReports.Count) runtime=$runtimeVersion vulnerablePackages=0"
} catch {
    $failureReason = if ($findings.Count -gt 0) { 'NUGET_VULNERABILITIES_FOUND' } else { 'SECURITY_AUDIT_NOT_VERIFIED' }
    $log.Add("AUDIT_STATUS=$failureReason")
    $log | Set-Content -LiteralPath $logPath -Encoding utf8
    $runtimeState = if ($null -ne $runtimeServicing) { $runtimeServicing.status } else { 'NOT_VERIFIED' }
    $failureSummary = New-SafeNuGetAuditEvidence $testedCommit @($safeGraphs) $runtimeState 'FAIL' ($findings.Count -gt 0)
    $failureSummary | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $reportPathResolved -Encoding utf8
    $failureSummary | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $summaryPath -Encoding utf8
    Write-NuGetPublicEvidence $failureSummary
    throw $failureReason
}
