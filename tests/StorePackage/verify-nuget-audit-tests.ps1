$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'eng/nuget-audit-common.ps1')

function ExpectFailure([scriptblock]$Action, [string]$Token) {
    try { & $Action } catch { if ($_.Exception.Message -like "*$Token*") { return }; throw }
    throw "Expected failure: $Token"
}

$app = 'src/Pdf2Hwp.App/Pdf2Hwp.App.csproj'
$core = 'src/Pdf2Hwp.Core/Pdf2Hwp.Core.csproj'
$appKey = $app.ToLowerInvariant()
$coreKey = $core.ToLowerInvariant()
$appPackages = @(
    @{ id='bblanchon.PDFium.Win32'; resolvedVersion='152.0.7961' },
    @{ id='PDFtoImage'; resolvedVersion='5.2.0' },
    @{ id='PdfPig'; resolvedVersion='0.1.11' },
    @{ id='SkiaSharp'; resolvedVersion='3.119.1' },
    @{ id='SkiaSharp.NativeAssets.Win32'; resolvedVersion='3.119.1' }
)
$frameworks = @{
    $appKey = @('net10.0-windows')
    $coreKey = @('net10.0')
}

function NewProject([string]$Path, [string]$Framework, [object[]]$Packages) {
    @{ path=$Path; frameworks=@(@{ framework=$Framework; topLevelPackages=@($Packages); transitivePackages=@() }) }
}

function NewReport([switch]$IncludeProblems, [object[]]$Projects, [switch]$WithVulnerability) {
    if ($WithVulnerability) {
        $vulnerablePackage = @{ id='PdfPig'; resolvedVersion='0.1.11'; vulnerabilities=@(@{ severity='High'; advisoryurl='https://example.invalid/advisory' }) }
        $Projects[0].frameworks[0].topLevelPackages = @($vulnerablePackage)
    }
    $report = @{ version=1; projects=@($Projects) }
    if ($IncludeProblems) { $report.problems=@() }
    ConvertTo-Json -InputObject $report -Depth 20 -Compress
}

$solutionProjects = @(Get-SolutionPackageProjects (Join-Path $root 'PDF2HWP.sln') $root)
if ($solutionProjects.Count -ne 4 -or $solutionProjects -contains 'src/pdf2hwp.storepackage/pdf2hwp.storepackage.wapproj') {
    throw "SOLUTION_AUDIT_PROJECT_SET_INVALID: $($solutionProjects -join ',')"
}
$actualFrameworks = @{}
foreach ($relative in $solutionProjects) {
    $actualFrameworks[$relative] = @(Get-ProjectTargetFrameworks (Join-Path $root ($relative -replace '/', '\')) 'net10.0')
}
if ($actualFrameworks[$appKey] -notcontains 'net10.0-windows' -or $actualFrameworks[$coreKey] -notcontains 'net10.0') {
    throw 'SOLUTION_AUDIT_FRAMEWORK_DISCOVERY_INVALID'
}

ExpectFailure { ConvertFrom-NuGetAuditReport '' @($app) @{ $appKey=@('net10.0-windows') } $root } 'REPORT_MISSING'
ExpectFailure { ConvertFrom-NuGetAuditReport '{broken' @($app) @{ $appKey=@('net10.0-windows') } $root } 'REPORT_MALFORMED_JSON'
ExpectFailure { ConvertFrom-NuGetAuditReport '{"version":1,"projects":[]}' @($app) @{ $appKey=@('net10.0-windows') } $root } 'REPORT_PROJECT_SET_MISMATCH'
$partialProjectsJson = NewReport -Projects @((NewProject $app 'net10.0-windows' $appPackages))
ExpectFailure { ConvertFrom-NuGetAuditReport $partialProjectsJson @($app,$core) $frameworks $root } 'REPORT_PROJECT_SET_MISMATCH'

$missingFrameworkJson = NewReport -Projects @(@{ path=$app; frameworks=@() })
ExpectFailure { ConvertFrom-NuGetAuditReport $missingFrameworkJson @($app) @{ $appKey=@('net10.0-windows') } $root } 'REPORT_FRAMEWORKS_MISSING'

$missingProblemsJson = NewReport -Projects @((NewProject $app 'net10.0-windows' $appPackages))
$emptyProblemsJson = NewReport -IncludeProblems -Projects @((NewProject $app 'net10.0-windows' $appPackages))
foreach ($json in @($missingProblemsJson,$emptyProblemsJson)) {
    $parsed = ConvertFrom-NuGetAuditReport $json @($app) @{ $appKey=@('net10.0-windows') } $root -RequirePackageInventory
    if ($parsed.findings.Count -ne 0) { throw 'CLEAN_REPORT_REPORTED_FINDINGS' }
    $null = Assert-RequiredAppPackages $parsed $root
}

$problemJson = '{"version":1,"problems":[{"level":"error","text":"feed unavailable"}],"projects":[]}'
ExpectFailure { ConvertFrom-NuGetAuditReport $problemJson @($app) @{ $appKey=@('net10.0-windows') } $root } 'REPORT_HAS_PROBLEMS'
ExpectFailure { Assert-AuditCommandExitCode 1 'synthetic-feed-query' } 'COMMAND_FAILED'

$vulnerableJson = NewReport -IncludeProblems -Projects @((NewProject $app 'net10.0-windows' $appPackages)) -WithVulnerability
$vulnerable = ConvertFrom-NuGetAuditReport $vulnerableJson @($app) @{ $appKey=@('net10.0-windows') } $root
if ($vulnerable.findings.Count -ne 1 -or $vulnerable.findings[0].severity -ne 'High') { throw 'VULNERABILITY_NOT_DETECTED' }

$allProjectsJson = NewReport -IncludeProblems -Projects @(
    (NewProject $app 'net10.0-windows' $appPackages),
    (NewProject $core 'net10.0' @(@{ id='DocumentFormat.OpenXml'; resolvedVersion='3.3.0' }))
)
$allProjects = ConvertFrom-NuGetAuditReport $allProjectsJson @($app,$core) $frameworks $root -RequirePackageInventory
if ($allProjects.projectPaths.Count -ne 2 -or $allProjects.findings.Count -ne 0) { throw 'COMPLETE_AUDIT_FIXTURE_INVALID' }
$null = Assert-RequiredAppPackages $allProjects $root

$validRuntimeMetadata = '{"latest-runtime":"10.0.15","latest-release":"10.0.15","releases":[{"release-version":"10.0.15","runtime":{"version":"10.0.15","files":[{"rid":"win-x64","name":"dotnet-runtime-win-x64.zip"}]},"windowsdesktop":{"version":"10.0.15","files":[{"rid":"win-x64","name":"windowsdesktop-runtime-win-x64.zip"}]}}]}'
$metadata = Assert-RuntimeReleaseMetadata $validRuntimeMetadata '10.0.15'
if ($metadata.status -ne 'CURRENT_LATEST_SUPPORTED_PATCH') { throw 'RUNTIME_PATCH_STATUS_INVALID' }
ExpectFailure { Assert-RuntimeReleaseMetadata '{"latest-runtime":"10.0.16"}' '10.0.15' } 'RUNTIME_SERVICING_MISMATCH'
ExpectFailure { Assert-RuntimeReleaseMetadata ($validRuntimeMetadata.Replace('"windowsdesktop":{"version":"10.0.15"','"windowsdesktop":{"version":"10.0.14"')) '10.0.15' } 'RUNTIME_PACK_METADATA_MISMATCH'
ExpectFailure { Assert-RuntimeReleaseMetadata '{bad' '10.0.15' } 'RUNTIME_RELEASE_METADATA_MALFORMED'

Write-Output 'NUGET_AUDIT_SYNTHETIC_TEST_PASS: project/framework coverage, malformed/missing reports, problems, feed exit, vulnerabilities, packages, and runtime metadata'
