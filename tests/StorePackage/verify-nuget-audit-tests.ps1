$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'eng/nuget-audit-common.ps1')
. (Join-Path $root 'eng/ci-evidence-common.ps1')

function ExpectFailure([scriptblock]$Action, [string]$Token) {
    try { & $Action } catch { if ($_.Exception.Message -like "*$Token*") { return }; throw }
    throw "Expected failure: $Token"
}

$app = 'src/Pdf2Hwp.App/Pdf2Hwp.App.csproj'
$core = 'src/Pdf2Hwp.Core/Pdf2Hwp.Core.csproj'
$infra = 'src/Pdf2Hwp.Infrastructure/Pdf2Hwp.Infrastructure.csproj'
$appKey = $app.ToLowerInvariant()
$coreKey = $core.ToLowerInvariant()
$infraKey = $infra.ToLowerInvariant()
$appPackages = @(
    @{ id='bblanchon.PDFium.Linux'; resolvedVersion='152.0.7961' },
    @{ id='bblanchon.PDFium.macOS'; resolvedVersion='152.0.7961' },
    @{ id='bblanchon.PDFium.Win32'; resolvedVersion='152.0.7961' },
    @{ id='PDFtoImage'; resolvedVersion='5.4.0' },
    @{ id='PdfPig'; resolvedVersion='0.1.15' },
    @{ id='SkiaSharp'; resolvedVersion='4.150.1' },
    @{ id='SkiaSharp.NativeAssets.Linux.NoDependencies'; resolvedVersion='4.150.1' },
    @{ id='SkiaSharp.NativeAssets.macOS'; resolvedVersion='4.150.1' },
    @{ id='SkiaSharp.NativeAssets.Win32'; resolvedVersion='4.150.1' }
)
$frameworks = @{
    $appKey = @('net10.0-windows')
    $coreKey = @('net10.0')
}
$emptyGraph = [pscustomobject]@{ directPackageIds=@(); packageVersions=@{}; autoReferencedPackageIds=@() }
$appGraphVersions = @{}
foreach ($package in $appPackages) { $appGraphVersions[$package.id.ToLowerInvariant()] = $package.resolvedVersion }
$appGraph = [pscustomobject]@{ directPackageIds=@(); packageVersions=$appGraphVersions; autoReferencedPackageIds=@('microsoft.net.illink.tasks') }
$appGraphMap = @{ "$appKey|net10.0-windows" = $appGraph }
$emptyGraphMap = @{ "$coreKey|net10.0" = $emptyGraph }
$directGraph = [pscustomobject]@{
    directPackageIds=@('pdfpig','pdftoimage')
    packageVersions=@{ pdfpig='0.1.15'; pdftoimage='5.4.0'; 'documentformat.openxml'='3.3.0' }
    autoReferencedPackageIds=@()
}
$directGraphMap = @{ "$infraKey|net10.0" = $directGraph }
$safe = New-SafeNuGetGraphEvidence $appKey 'net10.0-windows' $appGraph @()
if (-not $safe.graphMatch -or $safe.packages.Count -ne $appPackages.Count) { throw 'SAFE_GRAPH_EVIDENCE_INVALID' }
$safeFinding = [pscustomobject]@{project=$appKey;framework='net10.0-windows';package='PdfPig';version='0.1.15';severity='High';advisoryUrl='https://github.com/advisories/GHSA-2345-2345-2345'}
$safe = New-SafeNuGetGraphEvidence $appKey 'net10.0-windows' $appGraph @($safeFinding)
if ($safe.findings[0].advisory -cne 'GHSA-2345-2345-2345') { throw 'SAFE_ADVISORY_INVALID' }
$safeFinding.advisoryUrl='https://github.com/advisories/GHSA-2345-2345-2345?api_key=synthetic'
ExpectFailure { New-SafeNuGetGraphEvidence $appKey 'net10.0-windows' $appGraph @($safeFinding) } 'SECURITY_AUDIT_EVIDENCE_INVALID'
$safeFinding.advisoryUrl='https://github.com/advisories/GHSA-2345-2345-2345'
$safeFinding.version='0.0.1'
ExpectFailure { New-SafeNuGetGraphEvidence $appKey 'net10.0-windows' $appGraph @($safeFinding) } 'SECURITY_AUDIT_EVIDENCE_INVALID'
$commitFixture='0123456789abcdef0123456789abcdef01234567'
$emptyGraphFixture=[pscustomobject]@{packageVersions=@{};directPackageIds=@()}
$graphFixtures=@(
    (New-SafeNuGetGraphEvidence $appKey 'net10.0-windows' $appGraph @()),
    (New-SafeNuGetGraphEvidence $coreKey 'net10.0' $emptyGraphFixture @()),
    (New-SafeNuGetGraphEvidence $infraKey 'net10.0' $directGraph @()),
    (New-SafeNuGetGraphEvidence 'tests/pdf2hwp.tests/pdf2hwp.tests.csproj' 'net10.0' $emptyGraphFixture @())
)
$safeAudit=New-SafeNuGetAuditEvidence $commitFixture $graphFixtures 'CURRENT_LATEST_SUPPORTED_PATCH' 'PASS'
if($safeAudit.testedCommit -cne $commitFixture -or $safeAudit.graphs.Count -ne 4 -or $safeAudit.result -cne 'PASS'){throw 'SAFE_AUDIT_EVIDENCE_INVALID'}
$actualGraphFixtures=@{ "$appKey|net10.0-windows"=$appGraph; "$coreKey|net10.0"=$emptyGraphFixture; "$infraKey|net10.0"=$directGraph; 'tests/pdf2hwp.tests/pdf2hwp.tests.csproj|net10.0'=$emptyGraphFixture }
$decoded=($safeAudit | ConvertTo-Json -Depth 30 | ConvertFrom-Json)
Assert-NuGetEvidence $decoded $commitFixture $actualGraphFixtures
$fixtureDir=Join-Path ([IO.Path]::GetTempPath()) ('pdf2hwp-nuget-evidence-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixtureDir -ErrorAction Stop | Out-Null
try {
    $fixtureFile=Join-Path $fixtureDir 'nuget-verification.summary.json'
    $safeAudit | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $fixtureFile -Encoding utf8
    $fixtureHash=Assert-CiEvidenceFile $fixtureDir $commitFixture 'nuget' $actualGraphFixtures
    if($fixtureHash -cnotmatch '^[0-9A-F]{64}$'){throw 'EVIDENCE_HASH_INVALID'}
    Set-Content -LiteralPath (Join-Path $fixtureDir 'unexpected.log') -Value 'synthetic'
    ExpectFailure { Assert-CiEvidenceFile $fixtureDir $commitFixture 'nuget' $actualGraphFixtures } 'EVIDENCE_FILE_INVALID'
} finally { Remove-Item -LiteralPath $fixtureDir -Recurse -Force }
$withExtra=($safeAudit | ConvertTo-Json -Depth 30 | ConvertFrom-Json)
$withExtra | Add-Member -NotePropertyName unexpected -NotePropertyValue 'synthetic'
ExpectFailure { Assert-NuGetEvidence $withExtra $commitFixture $actualGraphFixtures } 'EVIDENCE_FIELDS_INVALID'
$mismatch=($safeAudit | ConvertTo-Json -Depth 30 | ConvertFrom-Json)
$mismatch.graphs[0].packages[0].version='0.0.1'
ExpectFailure { Assert-NuGetEvidence $mismatch $commitFixture $actualGraphFixtures } 'EVIDENCE_PACKAGE_INVALID'
ExpectFailure { New-SafeNuGetAuditEvidence $commitFixture @($graphFixtures[0]) 'CURRENT_LATEST_SUPPORTED_PATCH' 'PASS' } 'SECURITY_AUDIT_EVIDENCE_INVALID'
ExpectFailure { New-SafeNuGetAuditEvidence $commitFixture $graphFixtures 'NOT_VERIFIED' 'PASS' } 'SECURITY_AUDIT_EVIDENCE_INVALID'
ExpectFailure { New-SafeNuGetAuditEvidence 'invalid' $graphFixtures 'CURRENT_LATEST_SUPPORTED_PATCH' 'PASS' } 'SECURITY_AUDIT_EVIDENCE_INVALID'
$failedAudit=New-SafeNuGetAuditEvidence $commitFixture @() 'NOT_VERIFIED' 'FAIL' $true
if($failedAudit.errorCode -cne 'VULNERABILITIES_FOUND'){throw 'VULNERABILITY_STATUS_LOST'}
ExpectFailure { New-SafeNuGetAuditEvidence $commitFixture $graphFixtures 'CURRENT_LATEST_SUPPORTED_PATCH' 'PASS' $true } 'SECURITY_AUDIT_EVIDENCE_INVALID'

function NewProject([string]$Path, [string]$Framework, [object[]]$TopLevel, [object[]]$Transitive, [switch]$OmitTopLevel, [switch]$OmitTransitive) {
    $frameworkNode = [ordered]@{ framework=$Framework }
    if (-not $OmitTopLevel) { $frameworkNode.topLevelPackages=@($TopLevel) }
    if (-not $OmitTransitive) { $frameworkNode.transitivePackages=@($Transitive) }
    @{ path=$Path; frameworks=@($frameworkNode) }
}

function NewReport([object[]]$Projects, [switch]$IncludeProblems, [object[]]$Problems) {
    $report = [ordered]@{ version=1; projects=@($Projects) }
    if ($IncludeProblems) { $report.problems=@($Problems) }
    ConvertTo-Json -InputObject $report -Depth 30 -Compress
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
$partialProjectsJson = NewReport -Projects @((NewProject $app 'net10.0-windows' @() $appPackages -OmitTopLevel))
ExpectFailure { ConvertFrom-NuGetAuditReport $partialProjectsJson @($app,$core) $frameworks $root } 'REPORT_PROJECT_SET_MISMATCH'

$missingFrameworkJson = NewReport -Projects @(@{ path=$app; frameworks=@() })
ExpectFailure { ConvertFrom-NuGetAuditReport $missingFrameworkJson @($app) @{ $appKey=@('net10.0-windows') } $root } 'REPORT_FRAMEWORKS_MISSING'

# The .NET 10 SDK omits topLevelPackages for this project after a clean restore: it has no evaluated PackageReference items.
$appWithoutDirectJson = NewReport -Projects @((NewProject $app 'net10.0-windows' @() $appPackages -OmitTopLevel))
$appInventory = ConvertFrom-NuGetAuditReport $appWithoutDirectJson @($app) @{ $appKey=@('net10.0-windows') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $appGraphMap
if ($appInventory.findings.Count -ne 0) { throw 'APP_INVENTORY_REPORTED_FINDINGS' }
$null = Assert-RequiredAppPackages $appInventory $root

# An empty project graph permits both package groups to be omitted, or present as empty arrays.
$coreWithoutPackagesJson = NewReport -Projects @((NewProject $core 'net10.0' @() @() -OmitTopLevel -OmitTransitive))
$coreInventory = ConvertFrom-NuGetAuditReport $coreWithoutPackagesJson @($core) @{ $coreKey=@('net10.0') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $emptyGraphMap
if ($coreInventory.findings.Count -ne 0) { throw 'EMPTY_PROJECT_INVENTORY_REPORTED_FINDINGS' }
$coreEmptyArraysJson = NewReport -Projects @((NewProject $core 'net10.0' @() @()))
$null = ConvertFrom-NuGetAuditReport $coreEmptyArraysJson @($core) @{ $coreKey=@('net10.0') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $emptyGraphMap

# Missing top-level data is still fatal when evaluated references and assets require a direct package.
$infraMissingTopJson = NewReport -Projects @((NewProject $infra 'net10.0' @() @(@{id='DocumentFormat.OpenXml';resolvedVersion='3.3.0'}) -OmitTopLevel))
ExpectFailure { ConvertFrom-NuGetAuditReport $infraMissingTopJson @($infra) @{ $infraKey=@('net10.0') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $directGraphMap } 'INVENTORY_GROUP_MISSING'
$infraMissingDirectJson = NewReport -Projects @((NewProject $infra 'net10.0' @(@{id='PDFtoImage';resolvedVersion='5.4.0'}) @(@{id='DocumentFormat.OpenXml';resolvedVersion='3.3.0'})))
ExpectFailure { ConvertFrom-NuGetAuditReport $infraMissingDirectJson @($infra) @{ $infraKey=@('net10.0') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $directGraphMap } 'INVENTORY_DIRECT_PACKAGE_MISSING'

# Missing packages in present groups fail against the restored graph.
$infraMissingTransitiveJson = NewReport -Projects @((NewProject $infra 'net10.0' @(@{id='PdfPig';resolvedVersion='0.1.15'},@{id='PDFtoImage';resolvedVersion='5.4.0'}) @()))
ExpectFailure { ConvertFrom-NuGetAuditReport $infraMissingTransitiveJson @($infra) @{ $infraKey=@('net10.0') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $directGraphMap } 'INVENTORY_TRANSITIVE_PACKAGE_MISSING'
$infraMissingTransitiveGroupJson = NewReport -Projects @((NewProject $infra 'net10.0' @(@{id='PdfPig';resolvedVersion='0.1.15'},@{id='PDFtoImage';resolvedVersion='5.4.0'}) @() -OmitTransitive))
ExpectFailure { ConvertFrom-NuGetAuditReport $infraMissingTransitiveGroupJson @($infra) @{ $infraKey=@('net10.0') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $directGraphMap } 'INVENTORY_GROUP_MISSING'
$appRequiredPackageMissingJson = NewReport -Projects @((NewProject $app 'net10.0-windows' @() @($appPackages | Where-Object id -ne 'PdfPig') -OmitTopLevel))
ExpectFailure { ConvertFrom-NuGetAuditReport $appRequiredPackageMissingJson @($app) @{ $appKey=@('net10.0-windows') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $appGraphMap } 'INVENTORY_TRANSITIVE_PACKAGE_MISSING'
$appWrongVersion = @($appPackages | ForEach-Object { if ($_.id -eq 'PdfPig') { @{id=$_.id;resolvedVersion='0.1.14'} } else { $_ } })
$appWrongVersionJson = NewReport -Projects @((NewProject $app 'net10.0-windows' @() $appWrongVersion -OmitTopLevel))
ExpectFailure { ConvertFrom-NuGetAuditReport $appWrongVersionJson @($app) @{ $appKey=@('net10.0-windows') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $appGraphMap } 'INVENTORY_PACKAGE_VERSION_MISMATCH'

# Null or malformed group shapes are not interpreted as an empty inventory.
$nullGroupJson = '{"version":1,"projects":[{"path":"'+$core+'","frameworks":[{"framework":"net10.0","topLevelPackages":null,"transitivePackages":[]}]}]}'
ExpectFailure { ConvertFrom-NuGetAuditReport $nullGroupJson @($core) @{ $coreKey=@('net10.0') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $emptyGraphMap } 'INVENTORY_GROUP_INVALID'
$wrongGroupJson = '{"version":1,"projects":[{"path":"'+$core+'","frameworks":[{"framework":"net10.0","topLevelPackages":"none","transitivePackages":[]}]}]}'
ExpectFailure { ConvertFrom-NuGetAuditReport $wrongGroupJson @($core) @{ $coreKey=@('net10.0') } $root -RequirePackageInventory -ExpectedPackageGraphsByProjectFramework $emptyGraphMap } 'INVENTORY_GROUP_INVALID'

$cleanReportJson = NewReport -IncludeProblems -Problems @() -Projects @((NewProject $app 'net10.0-windows' @() $appPackages -OmitTopLevel))
$cleanReport = ConvertFrom-NuGetAuditReport $cleanReportJson @($app) @{ $appKey=@('net10.0-windows') } $root
if ($cleanReport.findings.Count -ne 0) { throw 'CLEAN_REPORT_REPORTED_FINDINGS' }
$problemJson = NewReport -IncludeProblems -Problems @(@{level='error';text='feed unavailable'}) -Projects @()
ExpectFailure { ConvertFrom-NuGetAuditReport $problemJson @($app) @{ $appKey=@('net10.0-windows') } $root } 'REPORT_HAS_PROBLEMS'
ExpectFailure { Assert-AuditCommandExitCode 1 'synthetic-feed-query' } 'COMMAND_FAILED'
$vulnerablePackage = @{ id='PdfPig'; resolvedVersion='0.1.15'; vulnerabilities=@(@{ severity='High'; advisoryurl='https://example.invalid/advisory' }) }
$vulnerableJson = NewReport -IncludeProblems -Problems @() -Projects @((NewProject $app 'net10.0-windows' @($vulnerablePackage) @()))
$vulnerable = ConvertFrom-NuGetAuditReport $vulnerableJson @($app) @{ $appKey=@('net10.0-windows') } $root
if ($vulnerable.findings.Count -ne 1 -or $vulnerable.findings[0].severity -ne 'High') { throw 'VULNERABILITY_NOT_DETECTED' }

$validRuntimeMetadata = '{"latest-runtime":"10.0.15","latest-release":"10.0.15","releases":[{"release-version":"10.0.15","runtime":{"version":"10.0.15","files":[{"rid":"win-x64","name":"dotnet-runtime-win-x64.zip"}]},"windowsdesktop":{"version":"10.0.15","files":[{"rid":"win-x64","name":"windowsdesktop-runtime-win-x64.zip"}]}}]}'
$metadata = Assert-RuntimeReleaseMetadata $validRuntimeMetadata '10.0.15'
if ($metadata.status -ne 'CURRENT_LATEST_SUPPORTED_PATCH') { throw 'RUNTIME_PATCH_STATUS_INVALID' }
ExpectFailure { Assert-RuntimeReleaseMetadata '{"latest-runtime":"10.0.16"}' '10.0.15' } 'RUNTIME_SERVICING_MISMATCH'
ExpectFailure { Assert-RuntimeReleaseMetadata ($validRuntimeMetadata.Replace('"windowsdesktop":{"version":"10.0.15"','"windowsdesktop":{"version":"10.0.14"')) '10.0.15' } 'RUNTIME_PACK_METADATA_MISMATCH'
ExpectFailure { Assert-RuntimeReleaseMetadata '{bad' '10.0.15' } 'RUNTIME_RELEASE_METADATA_MALFORMED'

Write-Output 'NUGET_AUDIT_SYNTHETIC_TEST_PASS: clean App/Core inventories, evaluated direct graph, missing groups/packages, feed failures, vulnerabilities, required packages, and runtime metadata'
