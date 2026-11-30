function ConvertTo-AuditProjectPath([string]$path, [string]$root) {
    if ([string]::IsNullOrWhiteSpace($path)) { throw 'SECURITY_AUDIT_NOT_VERIFIED: PROJECT_PATH_MISSING' }
    $rootFull = [IO.Path]::GetFullPath($root)
    if ([IO.Path]::IsPathRooted($path)) { $full = [IO.Path]::GetFullPath($path) }
    else { $full = [IO.Path]::GetFullPath((Join-Path $rootFull $path)) }
    $relative = [IO.Path]::GetRelativePath($rootFull, $full).Replace('\','/')
    if ($relative -eq '..' -or $relative.StartsWith('../',[StringComparison]::Ordinal) -or [IO.Path]::IsPathRooted($relative)) {
        throw 'SECURITY_AUDIT_NOT_VERIFIED: PROJECT_PATH_OUTSIDE_REPOSITORY'
    }
    $relative.ToLowerInvariant()
}

function Get-SolutionPackageProjects([string]$SolutionPath, [string]$Root) {
    if (-not (Test-Path -LiteralPath $SolutionPath -PathType Leaf)) { throw 'SECURITY_AUDIT_NOT_VERIFIED: SOLUTION_MISSING' }
    $projects = [System.Collections.Generic.List[string]]::new()
    foreach ($line in Get-Content -LiteralPath $SolutionPath) {
        if ($line -match '^Project\("[^"]+"\)\s*=\s*"[^"]+"\s*,\s*"([^"]+\.csproj)"') {
            $projects.Add((ConvertTo-AuditProjectPath $Matches[1] $Root))
        }
    }
    $unique = @($projects | Sort-Object -Unique)
    if ($unique.Count -eq 0 -or $unique.Count -ne $projects.Count) { throw 'SECURITY_AUDIT_NOT_VERIFIED: SOLUTION_PROJECT_SET_INVALID' }
    foreach ($project in $unique) {
        if (-not (Test-Path -LiteralPath (Join-Path $Root ($project -replace '/', '\')) -PathType Leaf)) {
            throw "SECURITY_AUDIT_NOT_VERIFIED: SOLUTION_PROJECT_MISSING: $project"
        }
    }
    return $unique
}

function Get-ProjectTargetFrameworks([string]$ProjectPath, [string]$FallbackFramework) {
    [xml]$project = Get-Content -LiteralPath $ProjectPath -Raw
    $values = @($project.Project.PropertyGroup | ForEach-Object {
        if ($_.TargetFrameworks) { [string]$_.TargetFrameworks -split ';' }
        elseif ($_.TargetFramework) { [string]$_.TargetFramework }
    } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($values.Count -eq 0 -and -not [string]::IsNullOrWhiteSpace($FallbackFramework)) { $values = @($FallbackFramework) }
    $values = @($values | Sort-Object -Unique)
    if ($values.Count -eq 0 -or @($values | Where-Object { $_ -match '\$\(' }).Count -gt 0) {
        throw 'SECURITY_AUDIT_NOT_VERIFIED: PROJECT_FRAMEWORKS_UNRESOLVED'
    }
    return $values
}

function Assert-AuditCommandExitCode([int]$ExitCode, [string]$AuditName) {
    if ($ExitCode -ne 0) { throw "SECURITY_AUDIT_NOT_VERIFIED: COMMAND_FAILED: $AuditName exit=$ExitCode" }
}

function ConvertFrom-NuGetAuditReport([string]$JsonText, [string[]]$ExpectedProjectPaths, [hashtable]$ExpectedFrameworksByProject, [string]$Root, [switch]$RequirePackageInventory) {
    if ([string]::IsNullOrWhiteSpace($JsonText)) { throw 'SECURITY_AUDIT_NOT_VERIFIED: REPORT_MISSING' }
    try { $report = $JsonText | ConvertFrom-Json -ErrorAction Stop }
    catch { throw 'SECURITY_AUDIT_NOT_VERIFIED: REPORT_MALFORMED_JSON' }
    if ($null -eq $report -or [int]$report.version -ne 1) { throw 'SECURITY_AUDIT_NOT_VERIFIED: REPORT_VERSION_UNSUPPORTED' }

    $problemsProperty = $report.PSObject.Properties['problems']
    if ($null -ne $problemsProperty) {
        if ($problemsProperty.Value -isnot [System.Array] -and $null -ne $problemsProperty.Value) {
            throw 'SECURITY_AUDIT_NOT_VERIFIED: REPORT_PROBLEMS_INVALID'
        }
        if (@($problemsProperty.Value).Count -gt 0) { throw 'SECURITY_AUDIT_NOT_VERIFIED: REPORT_HAS_PROBLEMS' }
    }

    $projectsProperty = $report.PSObject.Properties['projects']
    if ($null -eq $projectsProperty -or $projectsProperty.Value -isnot [System.Array]) {
        throw 'SECURITY_AUDIT_NOT_VERIFIED: REPORT_PROJECTS_MISSING'
    }
    $actualPaths = @($projectsProperty.Value | ForEach-Object { ConvertTo-AuditProjectPath ([string]$_.path) $Root })
    $expectedPaths = @($ExpectedProjectPaths | ForEach-Object { ConvertTo-AuditProjectPath $_ $Root })
    if ($actualPaths.Count -ne $expectedPaths.Count -or (@(Compare-Object ($actualPaths | Sort-Object -Unique) ($expectedPaths | Sort-Object -Unique)).Count -ne 0)) {
        throw 'SECURITY_AUDIT_NOT_VERIFIED: REPORT_PROJECT_SET_MISMATCH'
    }

    $findings = [System.Collections.Generic.List[object]]::new()
    foreach ($project in @($projectsProperty.Value)) {
        $projectPath = ConvertTo-AuditProjectPath ([string]$project.path) $Root
        $frameworksProperty = $project.PSObject.Properties['frameworks']
        if ($null -eq $frameworksProperty -or $frameworksProperty.Value -isnot [System.Array]) {
            throw "SECURITY_AUDIT_NOT_VERIFIED: REPORT_FRAMEWORKS_MISSING: $projectPath"
        }
        if ($frameworksProperty.Value.Count -eq 0) { throw "SECURITY_AUDIT_NOT_VERIFIED: REPORT_FRAMEWORKS_MISSING: $projectPath" }
        $expectedFrameworks = @($ExpectedFrameworksByProject[$projectPath])
        if ($expectedFrameworks.Count -eq 0) { throw "SECURITY_AUDIT_NOT_VERIFIED: EXPECTED_FRAMEWORKS_MISSING: $projectPath" }
        $actualFrameworks = @($frameworksProperty.Value | ForEach-Object { [string]$_.framework })
        if ($actualFrameworks.Count -ne $expectedFrameworks.Count -or @($actualFrameworks | Sort-Object -Unique).Count -ne $actualFrameworks.Count) {
            throw "SECURITY_AUDIT_NOT_VERIFIED: REPORT_FRAMEWORK_SET_MISMATCH: $projectPath actual=$($actualFrameworks -join ',') expected=$($expectedFrameworks -join ',')"
        }
        foreach ($expectedFramework in $expectedFrameworks) {
            if ($expectedFramework -notin $actualFrameworks) { throw "SECURITY_AUDIT_NOT_VERIFIED: REPORT_FRAMEWORK_MISSING: $projectPath/$expectedFramework" }
        }

        foreach ($framework in @($frameworksProperty.Value)) {
            foreach ($packageGroup in @('topLevelPackages','transitivePackages')) {
                $groupProperty = $framework.PSObject.Properties[$packageGroup]
                if ($RequirePackageInventory -and $packageGroup -eq 'topLevelPackages' -and $null -eq $groupProperty) {
                    throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_GROUP_MISSING: $projectPath/$($framework.framework)/$packageGroup"
                }
                if ($null -ne $groupProperty -and $groupProperty.Value -isnot [System.Array]) {
                    throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_GROUP_INVALID: $projectPath/$($framework.framework)/$packageGroup"
                }
                foreach ($package in @($groupProperty.Value)) {
                    if ([string]::IsNullOrWhiteSpace([string]$package.id) -or [string]::IsNullOrWhiteSpace([string]$package.resolvedVersion)) {
                        throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_PACKAGE_INVALID: $projectPath/$($framework.framework)"
                    }
                    $vulnerabilitiesProperty = $package.PSObject.Properties['vulnerabilities']
                    if ($null -eq $vulnerabilitiesProperty) { continue }
                    if ($vulnerabilitiesProperty.Value -isnot [System.Array]) { throw 'SECURITY_AUDIT_NOT_VERIFIED: VULNERABILITIES_INVALID' }
                    foreach ($vulnerability in @($vulnerabilitiesProperty.Value)) {
                        if ($null -eq $vulnerability -or [string]::IsNullOrWhiteSpace([string]$vulnerability.advisoryurl) -or [string]::IsNullOrWhiteSpace([string]$vulnerability.severity)) {
                            throw 'SECURITY_AUDIT_NOT_VERIFIED: VULNERABILITY_ENTRY_INVALID'
                        }
                        $findings.Add([pscustomobject]@{
                            project = $projectPath
                            framework = [string]$framework.framework
                            package = [string]$package.id
                            version = [string]$package.resolvedVersion
                            severity = [string]$vulnerability.severity
                            advisoryUrl = [string]$vulnerability.advisoryurl
                        })
                    }
                }
            }
        }
    }
    [pscustomobject]@{ report=$report; findings=@($findings); projectPaths=$actualPaths }
}

function Assert-RequiredAppPackages([object]$AuditResult, [string]$Root) {
    $appProject = 'src/pdf2hwp.app/pdf2hwp.app.csproj'
    $app = @($AuditResult.report.projects | Where-Object { (ConvertTo-AuditProjectPath ([string]$_.path) $Root) -eq $appProject })
    if ($app.Count -ne 1) { throw 'SECURITY_AUDIT_NOT_VERIFIED: APP_PROJECT_MISSING_FROM_INVENTORY' }
    $packages = @($app[0].frameworks | ForEach-Object { @($_.topLevelPackages) + @($_.transitivePackages) })
    $ids = @($packages | ForEach-Object { [string]$_.id })
    $required = @('bblanchon.PDFium.Win32','PDFtoImage','PdfPig','SkiaSharp','SkiaSharp.NativeAssets.Win32')
    foreach ($id in $required) { if ($id -notin $ids) { throw "SECURITY_AUDIT_NOT_VERIFIED: REQUIRED_APP_PACKAGE_MISSING: $id" } }
    return $required
}

function Assert-RuntimeReleaseMetadata([string]$JsonText, [string]$PinnedRuntimeVersion) {
    if ([string]::IsNullOrWhiteSpace($JsonText)) { throw 'SECURITY_AUDIT_NOT_VERIFIED: RUNTIME_RELEASE_METADATA_MISSING' }
    try { $metadata = $JsonText | ConvertFrom-Json -ErrorAction Stop }
    catch { throw 'SECURITY_AUDIT_NOT_VERIFIED: RUNTIME_RELEASE_METADATA_MALFORMED' }
    $latest = [string]$metadata.'latest-runtime'
    $latestRelease = @($metadata.releases | Where-Object { [string]$_.'release-version' -ceq $latest })
    if ($latest -notmatch '^10\.0\.\d+$' -or $latest -cne $PinnedRuntimeVersion -or [string]$metadata.'latest-release' -cne $latest -or $latestRelease.Count -ne 1) {
        throw "SECURITY_AUDIT_NOT_VERIFIED: RUNTIME_SERVICING_MISMATCH: pinned=$PinnedRuntimeVersion latest=$latest"
    }
    $coreRuntimeVersion = [string]$latestRelease[0].runtime.version
    $desktopRuntimeVersion = [string]$latestRelease[0].windowsdesktop.version
    $coreWinX64 = @($latestRelease[0].runtime.files | Where-Object { $_.rid -eq 'win-x64' -and $_.name -like 'dotnet-runtime-*' })
    $desktopWinX64 = @($latestRelease[0].windowsdesktop.files | Where-Object { $_.rid -eq 'win-x64' -and $_.name -like 'windowsdesktop-runtime-*' })
    if ($coreRuntimeVersion -cne $PinnedRuntimeVersion -or $desktopRuntimeVersion -cne $PinnedRuntimeVersion -or $coreWinX64.Count -eq 0 -or $desktopWinX64.Count -eq 0) {
        throw "SECURITY_AUDIT_NOT_VERIFIED: RUNTIME_PACK_METADATA_MISMATCH: pinned=$PinnedRuntimeVersion core=$coreRuntimeVersion windowsDesktop=$desktopRuntimeVersion"
    }
    [pscustomobject]@{ pinned=$PinnedRuntimeVersion; latest=$latest; coreRuntime=$coreRuntimeVersion; windowsDesktopRuntime=$desktopRuntimeVersion; status='CURRENT_LATEST_SUPPORTED_PATCH' }
}
