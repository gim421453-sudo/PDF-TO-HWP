param(
    [string]$ReportPath = 'artifacts\ci-evidence\nuget-vulnerability-report.json'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$solution = Join-Path $root 'PDF2HWP.sln'
$appProject = Join-Path $root 'src\Pdf2Hwp.App\Pdf2Hwp.App.csproj'
[xml]$buildProps = Get-Content -Raw -LiteralPath (Join-Path $root 'Directory.Build.props')
$runtimeVersion = $buildProps.Project.PropertyGroup | Where-Object RuntimeFrameworkVersion | Select-Object -ExpandProperty RuntimeFrameworkVersion -First 1
[xml]$appProjectXml = Get-Content -Raw -LiteralPath $appProject
$appFramework = $appProjectXml.Project.PropertyGroup | Where-Object TargetFramework | Select-Object -ExpandProperty TargetFramework -First 1
if (-not $runtimeVersion -or -not $appFramework) { throw 'SECURITY_AUDIT_POLICY_MISSING' }
$reportPathResolved = if ([System.IO.Path]::IsPathRooted($ReportPath)) { $ReportPath } else { Join-Path $root $ReportPath }
New-Item -ItemType Directory -Force -Path (Split-Path $reportPathResolved -Parent) | Out-Null
$logPath = [System.IO.Path]::ChangeExtension($reportPathResolved, '.log')
$summaryPath = [System.IO.Path]::ChangeExtension($reportPathResolved, '.summary.json')
$findings = [System.Collections.Generic.List[object]]::new()
$allReports = [ordered]@{}
$log = [System.Collections.Generic.List[string]]::new()

function Invoke-PackageAudit([string]$name, [string[]]$arguments, [int]$expectedProjects) {
    $log.Add("=== $name ===")
    $output = @(& dotnet @arguments 2>&1)
    $exitCode = $LASTEXITCODE
    $output | ForEach-Object { $log.Add([string]$_) }
    if ($exitCode -ne 0) { throw "SECURITY_AUDIT_NOT_VERIFIED: $name exited $exitCode" }
    $jsonText = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    try { $report = $jsonText | ConvertFrom-Json -ErrorAction Stop }
    catch { throw "SECURITY_AUDIT_NOT_VERIFIED: $name returned invalid JSON" }
    if ($null -eq $report.projects -or @($report.projects).Count -lt $expectedProjects) {
        throw "SECURITY_AUDIT_NOT_VERIFIED: $name did not report all expected projects"
    }
    if (@($report.problems).Count -gt 0) { throw "SECURITY_AUDIT_NOT_VERIFIED: $name report contains problems" }
    foreach ($project in @($report.projects)) {
        foreach ($framework in @($project.frameworks)) {
            foreach ($packageGroup in @('topLevelPackages','transitivePackages')) {
                foreach ($package in @($framework.$packageGroup)) {
                    foreach ($vulnerability in @($package.vulnerabilities)) {
                        if ($null -ne $vulnerability) {
                            $findings.Add([pscustomobject]@{
                                audit = $name
                                project = $project.path
                                framework = $framework.framework
                                package = $package.id
                                version = $package.resolvedVersion
                                severity = $vulnerability.severity
                                advisory = $vulnerability.url
                                fixedVersion = $vulnerability.fixedVersion
                            })
                        }
                    }
                }
            }
        }
    }
    $allReports[$name] = $report
    return @($report.projects).Count
}

try {
    $restoreLog = @(& dotnet restore $solution --runtime win-x64 "-p:RuntimeFrameworkVersion=$runtimeVersion" -p:NuGetAudit=false -m:1 2>&1)
    $restoreExit = $LASTEXITCODE
    $log.Add('=== RID restore prerequisite (NuGetAudit disabled only for this dependency-resolution step) ===')
    $restoreLog | ForEach-Object { $log.Add([string]$_) }
    if ($restoreExit -ne 0) { throw "SECURITY_AUDIT_NOT_VERIFIED: win-x64 restore exited $restoreExit" }

    $projectCount = Invoke-PackageAudit 'solution-direct-and-transitive' @('package','list','--project',$solution,'--no-restore','--vulnerable','--include-transitive','--format','json','--output-version','1') 1
    $null = Invoke-PackageAudit 'app-win-x64-runtime' @('package','list','--project',$appProject,'--framework',"$($appFramework)\win-x64",'--no-restore','--vulnerable','--include-transitive','--format','json','--output-version','1') 1
    $status = if ($findings.Count -eq 0) { 'VERIFIED_NO_KNOWN_VULNERABILITIES' } else { 'VULNERABILITIES_FOUND' }
    $log | Set-Content -LiteralPath $logPath -Encoding utf8
    $allReports | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $reportPathResolved -Encoding utf8
    @{ status=$status; sdk=(dotnet --version); runtimeFrameworkVersion=$runtimeVersion; solutionProjects=$projectCount; findings=$findings } |
        ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $summaryPath -Encoding utf8
    if ($findings.Count -gt 0) { throw "NUGET_VULNERABILITIES_FOUND: $($findings.Count) package entries; see $summaryPath" }
    Write-Output "SECURITY_AUDIT_VERIFIED: solutionProjects=$projectCount runtimeFramework=10.0.15 vulnerablePackages=0"
} catch {
    $log.Add("AUDIT_STATUS=$($_.Exception.Message)")
    $log | Set-Content -LiteralPath $logPath -Encoding utf8
    if (-not (Test-Path $summaryPath)) {
        @{ status='SECURITY_AUDIT_NOT_VERIFIED'; reason=$_.Exception.Message; sdk=(dotnet --version); findings=$findings } |
            ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $summaryPath -Encoding utf8
    }
    throw
}
