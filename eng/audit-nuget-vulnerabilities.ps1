param([string]$ReportPath = 'artifacts\ci-evidence\nuget-vulnerability-report.json')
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
$wapprojPath = 'src/Pdf2Hwp.StorePackage/Pdf2Hwp.StorePackage.wapproj'
$requiredAppPackages = @('bblanchon.PDFium.Win32','PDFtoImage','PdfPig','SkiaSharp','SkiaSharp.NativeAssets.Win32')
$status = 'SECURITY_AUDIT_NOT_VERIFIED'
$runtimeServicing = $null

function Invoke-PackageList([string[]]$Arguments, [string]$Name) {
    $log.Add("=== $Name ===")
    $output = @(& dotnet @Arguments 2>&1)
    $code = $LASTEXITCODE
    $output | ForEach-Object { $log.Add([string]$_) }
    Assert-AuditCommandExitCode $code $Name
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
        throw "SECURITY_AUDIT_NOT_VERIFIED: RUNTIME_RELEASE_METADATA_UNAVAILABLE_OR_INVALID: $($_.Exception.Message)"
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
        $restoreOutput | ForEach-Object { $log.Add([string]$_) }
        Assert-AuditCommandExitCode $restoreCode "restore:$projectRelative"

        foreach ($framework in $frameworks) {
            $reportFrameworkMap = @{ $projectKey = @($framework) }
            $commonArgs = @('package','list','--project',$projectFull,'--no-restore','--framework',$framework,'--include-transitive','--format','json','--output-version','1')

            $inventoryJson = Invoke-PackageList $commonArgs "inventory:${projectRelative}:$framework"
            $inventory = ConvertFrom-NuGetAuditReport $inventoryJson @($projectRelative) $reportFrameworkMap $root -RequirePackageInventory
            $inventoryReports["$projectRelative|$framework"] = $inventory.report
            if ($projectRelative -eq 'src/pdf2hwp.app/pdf2hwp.app.csproj') {
                $null = Assert-RequiredAppPackages $inventory $root
            }

            $vulnerabilityArgs = @('package','list','--project',$projectFull,'--no-restore','--framework',$framework,'--vulnerable','--include-transitive','--format','json','--output-version','1')
            $vulnerabilityJson = Invoke-PackageList $vulnerabilityArgs "vulnerability:${projectRelative}:$framework"
            $audit = ConvertFrom-NuGetAuditReport $vulnerabilityJson @($projectRelative) $reportFrameworkMap $root
            $vulnerabilityReports["$projectRelative|$framework"] = $audit.report
            foreach ($finding in $audit.findings) { $findings.Add($finding) }
        }
    }

    $status = if ($findings.Count -gt 0) { 'VULNERABILITIES_FOUND' } else { 'APP_NUGET_GRAPH_VERIFIED_RUNTIME_PATCH_CURRENT' }
    $summary = [ordered]@{
        status = $status
        sdk = (dotnet --version)
        targetFramework = $appFrameworkFallback
        runtimeFrameworkVersion = $runtimeVersion
        runtimeServicing = $runtimeServicing
        packageAuditScope = 'Every .csproj listed in PDF2HWP.sln: top-level and transitive NuGet packages per declared TFM.'
        excludedProjects = @(@{ path=$wapprojPath; reason='DesktopBridge packaging project has no PackageReference graph; referenced app project is separately audited.' })
        runtimeNuGetAdvisories = 'Runtime patch freshness is checked against Microsoft release metadata. Runtime package signature, resolved publish version, and license material are checked by the independent publish/license job; this is not a second NuGet advisory feed query.'
        requiredAppPackages = $requiredAppPackages
        projects = $solutionProjects
        inventories = $inventoryReports
        vulnerabilityReports = $vulnerabilityReports
        findings = @($findings)
    }
    $log | Set-Content -LiteralPath $logPath -Encoding utf8
    $summary | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $reportPathResolved -Encoding utf8
    $summary | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $summaryPath -Encoding utf8
    if ($findings.Count -gt 0) { throw "NUGET_VULNERABILITIES_FOUND: $($findings.Count) package entries; see $summaryPath" }
    Write-Output "APP_NUGET_GRAPH_VERIFIED_RUNTIME_PATCH_CURRENT: projects=$($solutionProjects.Count) frameworks=$($inventoryReports.Count) runtime=$runtimeVersion vulnerablePackages=0"
} catch {
    $failureReason = $_.Exception.Message
    $log.Add("AUDIT_STATUS=$failureReason")
    $log | Set-Content -LiteralPath $logPath -Encoding utf8
    [ordered]@{
        status = if ($failureReason -like '*NUGET_VULNERABILITIES_FOUND*') { 'VULNERABILITIES_FOUND' } else { 'SECURITY_AUDIT_NOT_VERIFIED' }
        reason = $failureReason
        sdk = (dotnet --version)
        runtimeFrameworkVersion = $runtimeVersion
        runtimeServicing = $runtimeServicing
        packageAuditScope = 'Every .csproj listed in PDF2HWP.sln, excluding the DesktopBridge .wapproj.'
        excludedProjects = @(@{ path=$wapprojPath; reason='No PackageReference graph; referenced app project is separately audited.' })
        runtimeNuGetAdvisories = 'NOT_VERIFIED_BY_THIS_REPORT'
        projects = @($solutionProjects)
        inventories = $inventoryReports
        vulnerabilityReports = $vulnerabilityReports
        findings = @($findings)
    } | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $summaryPath -Encoding utf8
    throw
}
