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

function Get-RestorePackageGraph([string]$ProjectPath, [string]$Framework) {
    if (-not (Test-Path -LiteralPath $ProjectPath -PathType Leaf)) { throw 'SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_PROJECT_MISSING' }
    $assetsPath = Join-Path (Split-Path -Parent $ProjectPath) 'obj/project.assets.json'
    if (-not (Test-Path -LiteralPath $assetsPath -PathType Leaf)) { throw "SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_MISSING: $assetsPath" }
    try { $assets = Get-Content -LiteralPath $assetsPath -Raw | ConvertFrom-Json -ErrorAction Stop }
    catch { throw 'SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_MALFORMED' }
    $frameworkProperty = $assets.project.frameworks.PSObject.Properties | Where-Object {
        $_.Name -ceq $Framework -or [string]$_.Value.targetAlias -ceq $Framework
    } | Select-Object -First 1
    if ($null -eq $frameworkProperty -or $null -eq $frameworkProperty.Value) { throw "SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_FRAMEWORK_MISSING: $Framework" }
    $frameworkNode = $frameworkProperty.Value

    $msbuildOutput = @(& dotnet msbuild $ProjectPath "-property:TargetFramework=$Framework" '-getItem:PackageReference' 2>&1)
    $msbuildExit = $LASTEXITCODE
    if ($msbuildExit -ne 0) { throw "SECURITY_AUDIT_NOT_VERIFIED: EVALUATED_PACKAGE_REFERENCES_FAILED: $ProjectPath/$Framework exit=$msbuildExit" }
    try { $evaluated = (($msbuildOutput | ForEach-Object { [string]$_ }) -join [Environment]::NewLine) | ConvertFrom-Json -ErrorAction Stop }
    catch { throw "SECURITY_AUDIT_NOT_VERIFIED: EVALUATED_PACKAGE_REFERENCES_MALFORMED: $ProjectPath/$Framework" }
    $itemProperty = $evaluated.Items.PSObject.Properties['PackageReference']
    if ($null -eq $itemProperty -or $itemProperty.Value -isnot [System.Array]) { throw "SECURITY_AUDIT_NOT_VERIFIED: EVALUATED_PACKAGE_REFERENCES_MISSING: $ProjectPath/$Framework" }
    $directIds = @($itemProperty.Value | ForEach-Object { [string]$_.Identity } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
    $directIdsLower = @($directIds | ForEach-Object { $_.ToLowerInvariant() })

    $dependencyProperty = $frameworkNode.PSObject.Properties['dependencies']
    if ($null -eq $dependencyProperty -or $dependencyProperty.Value -isnot [System.Management.Automation.PSCustomObject]) {
        if ($directIds.Count -gt 0) { throw "SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_DEPENDENCIES_MISSING: $ProjectPath/$Framework" }
        $frameworkDependencies = @()
    } else { $frameworkDependencies = @($dependencyProperty.Value.PSObject.Properties) }
    $autoReferencedIds = @($frameworkDependencies | Where-Object { $_.Value.autoReferenced -eq $true } | ForEach-Object { $_.Name.ToLowerInvariant() })
    $graphDependencyIds = @($frameworkDependencies | Where-Object { $_.Value.target -eq 'Package' } | ForEach-Object { $_.Name.ToLowerInvariant() })
    foreach ($directId in $directIdsLower) {
        if ($directId -notin $graphDependencyIds) { throw "SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_DIRECT_PACKAGE_MISSING: $ProjectPath/$Framework/$directId" }
    }

    $libraryProperty = $assets.libraries.PSObject.Properties
    if ($null -eq $libraryProperty) { throw 'SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_LIBRARIES_MISSING' }
    $packageVersions = @{}
    $frameworkName = [string]$frameworkNode.framework
    $frameworkAliases = @($frameworkProperty.Name)
    if (-not [string]::IsNullOrWhiteSpace([string]$frameworkNode.targetAlias)) { $frameworkAliases += [string]$frameworkNode.targetAlias }
    $frameworkAliases = @($frameworkAliases | Sort-Object -Unique)
    $targetProperties = @(
        foreach ($targetProperty in $assets.targets.PSObject.Properties) {
            $targetName = [string]$targetProperty.Name
            if ($targetName -ceq $frameworkName -or $targetName.StartsWith($frameworkName + '/',[StringComparison]::OrdinalIgnoreCase)) { $targetProperty; continue }
            foreach ($frameworkAlias in $frameworkAliases) {
                if ($targetName -ceq $frameworkAlias -or $targetName.StartsWith($frameworkAlias + '/',[StringComparison]::OrdinalIgnoreCase)) { $targetProperty; break }
            }
        }
    )
    if ($targetProperties.Count -eq 0) { throw "SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_TARGET_MISSING: $ProjectPath/$Framework" }
    foreach ($target in $targetProperties) {
        foreach ($library in $target.Value.PSObject.Properties) {
            if ($library.Name -notmatch '^(?<id>.+)/(?<version>[^/]+)$') { throw 'SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_LIBRARY_KEY_INVALID' }
            $id = $Matches.id
            $version = $Matches.version
            $metadata = $assets.libraries.PSObject.Properties[$library.Name]
            if ($null -eq $metadata -or [string]$metadata.Value.type -cne 'package') { continue }
            $key = $id.ToLowerInvariant()
            if ($key -notin $autoReferencedIds) {
                if ($packageVersions.ContainsKey($key) -and $packageVersions[$key] -cne $version) { throw "SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_PACKAGE_VERSION_CONFLICT: $id" }
                $packageVersions[$key] = $version
            }
        }
    }
    foreach ($directId in $directIdsLower) {
        if (-not $packageVersions.ContainsKey($directId)) { throw "SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_PACKAGE_UNRESOLVED: $ProjectPath/$Framework/$directId" }
    }
    [pscustomobject]@{ directPackageIds=$directIdsLower; packageVersions=$packageVersions; autoReferencedPackageIds=$autoReferencedIds }
}

function ConvertFrom-NuGetAuditReport([string]$JsonText, [string[]]$ExpectedProjectPaths, [hashtable]$ExpectedFrameworksByProject, [string]$Root, [switch]$RequirePackageInventory, [hashtable]$ExpectedPackageGraphsByProjectFramework) {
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
            $graphKey = "$projectPath|$([string]$framework.framework)"
            $graph = if ($null -ne $ExpectedPackageGraphsByProjectFramework) { $ExpectedPackageGraphsByProjectFramework[$graphKey] } else { $null }
            if ($RequirePackageInventory -and $null -eq $graph) {
                throw "SECURITY_AUDIT_NOT_VERIFIED: RESTORE_GRAPH_EXPECTED: $graphKey"
            }
            foreach ($packageGroup in @('topLevelPackages','transitivePackages')) {
                $groupProperty = $framework.PSObject.Properties[$packageGroup]
                $expectedCount = 0
                if ($null -ne $graph) {
                    if ($packageGroup -eq 'topLevelPackages') { $expectedCount = @($graph.directPackageIds).Count }
                    else { $expectedCount = @($graph.packageVersions.Keys | Where-Object { $_ -notin @($graph.directPackageIds) }).Count }
                }
                if ($RequirePackageInventory -and $null -eq $groupProperty -and $expectedCount -gt 0) {
                    throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_GROUP_MISSING: $projectPath/$($framework.framework)/$packageGroup expected=$expectedCount"
                }
                if ($null -ne $groupProperty -and ($null -eq $groupProperty.Value -or $groupProperty.Value -isnot [System.Array])) {
                    throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_GROUP_INVALID: $projectPath/$($framework.framework)/$packageGroup"
                }
                $packagesInGroup = if ($null -eq $groupProperty) { @() } else { @($groupProperty.Value) }
                foreach ($package in $packagesInGroup) {
                    if ([string]::IsNullOrWhiteSpace([string]$package.id) -or [string]::IsNullOrWhiteSpace([string]$package.resolvedVersion)) {
                        throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_PACKAGE_INVALID: $projectPath/$($framework.framework)"
                    }
                    if ($RequirePackageInventory -and $null -ne $graph) {
                        $packageKey = ([string]$package.id).ToLowerInvariant()
                        if (-not $graph.packageVersions.ContainsKey($packageKey)) {
                            if ($packageKey -notin @($graph.autoReferencedPackageIds)) { throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_PACKAGE_NOT_IN_RESTORE_GRAPH: $projectPath/$($framework.framework)/$($package.id)" }
                        } elseif ($graph.packageVersions[$packageKey] -cne [string]$package.resolvedVersion) {
                            throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_PACKAGE_VERSION_MISMATCH: $projectPath/$($framework.framework)/$($package.id)"
                        }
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
            if ($RequirePackageInventory -and $null -ne $graph) {
                $topLevelProperty = $framework.PSObject.Properties['topLevelPackages']
                $transitiveProperty = $framework.PSObject.Properties['transitivePackages']
                $topLevelIds = if ($null -eq $topLevelProperty) { @() } else { @($topLevelProperty.Value | ForEach-Object { ([string]$_.id).ToLowerInvariant() }) }
                $transitiveIds = if ($null -eq $transitiveProperty) { @() } else { @($transitiveProperty.Value | ForEach-Object { ([string]$_.id).ToLowerInvariant() }) }
                foreach ($directId in @($graph.directPackageIds)) {
                    if ($directId -notin $topLevelIds) { throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_DIRECT_PACKAGE_MISSING: $projectPath/$($framework.framework)/$directId" }
                }
                foreach ($packageId in @($graph.packageVersions.Keys | Where-Object { $_ -notin @($graph.directPackageIds) })) {
                    if ($packageId -notin $transitiveIds) { throw "SECURITY_AUDIT_NOT_VERIFIED: INVENTORY_TRANSITIVE_PACKAGE_MISSING: $projectPath/$($framework.framework)/$packageId" }
                }
            }
        }
    }
    [pscustomobject]@{ report=$report; findings=@($findings); projectPaths=$actualPaths }
}

function New-SafeNuGetGraphEvidence([string]$Project, [string]$Framework, [object]$Graph, [object[]]$Findings) {
    $allowedProjects = @('src/pdf2hwp.app/pdf2hwp.app.csproj','src/pdf2hwp.core/pdf2hwp.core.csproj','src/pdf2hwp.infrastructure/pdf2hwp.infrastructure.csproj','tests/pdf2hwp.tests/pdf2hwp.tests.csproj')
    if ($Project -cnotin $allowedProjects -or $Framework -cnotin @('net10.0','net10.0-windows')) { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
    if ($null -eq $Graph -or $Graph.packageVersions -isnot [hashtable]) { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
    $packages = @(
        foreach ($id in @($Graph.packageVersions.Keys | Sort-Object)) {
            $version = [string]$Graph.packageVersions[$id]
            if ($id -cnotmatch '^[a-z0-9][a-z0-9._-]{0,99}$' -or $version -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+(?:[.-][0-9A-Za-z.-]+)?$' -or $version.Length -gt 64) { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
            [pscustomobject]@{id=$id;version=$version;classification=$(if($id -in @($Graph.directPackageIds)){'direct'}else{'transitive'})}
        }
    )
    $safeFindings = @(
        foreach ($finding in $Findings) {
            $id = ([string]$finding.package).ToLowerInvariant()
            $uri = $null
            if ($finding.project -cne $Project -or $finding.framework -cne $Framework -or -not $Graph.packageVersions.ContainsKey($id) -or $Graph.packageVersions[$id] -cne [string]$finding.version -or $finding.severity -cnotin @('Low','Moderate','High','Critical') -or -not [uri]::TryCreate([string]$finding.advisoryUrl,[UriKind]::Absolute,[ref]$uri)) { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
            if ($uri.Scheme -cne 'https' -or $uri.Host -cne 'github.com' -or $uri.UserInfo -or $uri.Query -or $uri.Fragment -or $uri.AbsolutePath -cnotmatch '^/advisories/(GHSA-[23456789cfghjmpqrvwx]{4}-[23456789cfghjmpqrvwx]{4}-[23456789cfghjmpqrvwx]{4})$') { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
            [pscustomobject]@{package=$id;version=[string]$finding.version;severity=[string]$finding.severity;advisory=$Matches[1]}
        }
    )
    [pscustomobject]@{project=$Project;framework=$Framework;graphMatch=$true;packages=$packages;findings=$safeFindings}
}

function New-SafeNuGetAuditEvidence([string]$Commit, [object[]]$Graphs, [string]$RuntimeStatus, [string]$Result, [bool]$VulnerabilitiesDetected = $false) {
    if ($Commit -cnotmatch '^[0-9a-f]{40}$' -or $RuntimeStatus -cnotin @('CURRENT_LATEST_SUPPORTED_PATCH','NOT_VERIFIED') -or $Result -cnotin @('PASS','FAIL')) { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
    $expected=@('src/pdf2hwp.app/pdf2hwp.app.csproj|net10.0-windows','src/pdf2hwp.core/pdf2hwp.core.csproj|net10.0','src/pdf2hwp.infrastructure/pdf2hwp.infrastructure.csproj|net10.0','tests/pdf2hwp.tests/pdf2hwp.tests.csproj|net10.0')
    $rebuilt = @(
        foreach ($entry in $Graphs) {
            if ($null -eq $entry -or $entry.graphMatch -cne $true -or $entry.packages -isnot [array] -or $entry.findings -isnot [array]) { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
            $versions=@{}; $direct=@()
            foreach ($package in $entry.packages) {
                if ($package.classification -cnotin @('direct','transitive') -or $versions.ContainsKey([string]$package.id)) { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
                $versions[[string]$package.id]=[string]$package.version
                if ($package.classification -ceq 'direct') { $direct += [string]$package.id }
            }
            $mappedFindings=@(foreach($finding in $entry.findings) {
                if ([string]$finding.advisory -cnotmatch '^GHSA-[23456789cfghjmpqrvwx]{4}-[23456789cfghjmpqrvwx]{4}-[23456789cfghjmpqrvwx]{4}$') { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
                [pscustomobject]@{project=[string]$entry.project;framework=[string]$entry.framework;package=[string]$finding.package;version=[string]$finding.version;severity=[string]$finding.severity;advisoryUrl="https://github.com/advisories/$($finding.advisory)"}
            })
            New-SafeNuGetGraphEvidence ([string]$entry.project) ([string]$entry.framework) ([pscustomobject]@{packageVersions=$versions;directPackageIds=$direct}) $mappedFindings
        }
    )
    $keys=@($rebuilt | ForEach-Object { "$($_.project)|$($_.framework)" })
    if (@($keys | Sort-Object -Unique).Count -ne $keys.Count -or @($keys | Where-Object { $_ -cnotin $expected }).Count -gt 0) { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
    $findings=@($rebuilt | ForEach-Object { $_.findings } | Where-Object { $null -ne $_ })
    if ($Result -ceq 'PASS' -and ($keys.Count -ne $expected.Count -or $RuntimeStatus -cne 'CURRENT_LATEST_SUPPORTED_PATCH' -or $findings.Count -ne 0 -or $VulnerabilitiesDetected)) { throw 'SECURITY_AUDIT_EVIDENCE_INVALID' }
    [pscustomobject][ordered]@{ schemaVersion=1;kind='nuget';testedCommit=$Commit;runtimeVersion='10.0.15';runtimeServicing=$RuntimeStatus;result=$Result;errorCode=$(if($Result -eq 'PASS'){'NONE'}elseif($findings.Count -gt 0 -or $VulnerabilitiesDetected){'VULNERABILITIES_FOUND'}else{'AUDIT_NOT_VERIFIED'});graphs=@($rebuilt) }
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
