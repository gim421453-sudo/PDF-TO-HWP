$script:CiEvidenceFields = @('schemaVersion','kind','testedCommit','sdkVersion','result','errorCode','restoreStatus','buildStatus','testStatus','totalTests','executedTests','passedTests','failedTests','skippedTests')

function Assert-CiEvidence([object]$Evidence, [string]$ExpectedCommit) {
    if ($null -eq $Evidence -or $Evidence -isnot [System.Management.Automation.PSCustomObject]) { throw 'EVIDENCE_SCHEMA_INVALID' }
    $names = @($Evidence.PSObject.Properties.Name)
    if ($names.Count -ne $script:CiEvidenceFields.Count -or @(Compare-Object $names $script:CiEvidenceFields).Count -ne 0) { throw 'EVIDENCE_FIELDS_INVALID' }
    if ($Evidence.schemaVersion -isnot [int] -and $Evidence.schemaVersion -isnot [long]) { throw 'EVIDENCE_VERSION_INVALID' }
    if ($Evidence.schemaVersion -ne 1) { throw 'EVIDENCE_VERSION_INVALID' }
    if ($ExpectedCommit -cnotmatch '^[0-9a-f]{40}$' -or $Evidence.testedCommit -cne $ExpectedCommit) { throw 'EVIDENCE_COMMIT_INVALID' }
    if ($Evidence.kind -cne 'canonical' -or $Evidence.sdkVersion -cne '10.0.404') { throw 'EVIDENCE_IDENTITY_INVALID' }
    if ($Evidence.result -cnotin @('PASS','FAIL') -or $Evidence.errorCode -cnotin @('NONE','TEST_FAILED','RESTORE_FAILED','BUILD_FAILED','NOT_RUN')) { throw 'EVIDENCE_RESULT_INVALID' }
    foreach ($status in @($Evidence.restoreStatus,$Evidence.buildStatus,$Evidence.testStatus)) { if ($status -cnotin @('PASS','FAIL','NOT_RUN')) { throw 'EVIDENCE_STATUS_INVALID' } }
    foreach ($name in @('totalTests','executedTests','passedTests','failedTests','skippedTests')) {
        $v = $Evidence.$name
        if ($null -ne $v -and (($v -isnot [int] -and $v -isnot [long]) -or $v -lt 0 -or $v -gt 1000000)) { throw 'EVIDENCE_COUNT_INVALID' }
    }
    if ($Evidence.result -ceq 'PASS' -and ($Evidence.restoreStatus -cne 'PASS' -or $Evidence.buildStatus -cne 'PASS' -or $Evidence.testStatus -cne 'PASS' -or $Evidence.errorCode -cne 'NONE' -or $null -eq $Evidence.executedTests -or $Evidence.executedTests -lt 122 -or $Evidence.failedTests -ne 0 -or $Evidence.skippedTests -ne 0 -or $Evidence.totalTests -ne $Evidence.executedTests -or $Evidence.passedTests -ne $Evidence.executedTests)) { throw 'EVIDENCE_PASS_INCONSISTENT' }
}

function New-CanonicalEvidence([string]$Commit, [string]$Sdk, [int]$RestoreExit, [int]$BuildExit, [int]$TestExit, [string]$TestStatus, [string]$TrxPath) {
    $counts = $null
    if (-not [string]::IsNullOrWhiteSpace($TrxPath) -and (Test-Path -LiteralPath $TrxPath -PathType Leaf)) {
        try { $counts = Get-TestResultCounts $TrxPath } catch { $counts = $null }
    }
    $passed = $RestoreExit -eq 0 -and $BuildExit -eq 0 -and $TestExit -eq 0 -and $TestStatus -ceq 'TEST_EXECUTION_VERIFIED'
    $restore = if ($RestoreExit -eq 0) {'PASS'} elseif ($RestoreExit -eq -1) {'NOT_RUN'} else {'FAIL'}
    $build = if ($BuildExit -eq 0) {'PASS'} elseif ($BuildExit -eq -1) {'NOT_RUN'} else {'FAIL'}
    $test = if ($passed) {'PASS'} elseif ($TestExit -eq -1) {'NOT_RUN'} else {'FAIL'}
    $errorCode = if ($passed) {'NONE'} elseif ($restore -ne 'PASS') {'RESTORE_FAILED'} elseif ($build -ne 'PASS') {'BUILD_FAILED'} elseif ($test -eq 'NOT_RUN') {'NOT_RUN'} else {'TEST_FAILED'}
    $evidence = [pscustomobject][ordered]@{
        schemaVersion=1;kind='canonical';testedCommit=$Commit;sdkVersion=$Sdk
        result=$(if($passed){'PASS'}else{'FAIL'});errorCode=$errorCode
        restoreStatus=$restore;buildStatus=$build;testStatus=$test
        totalTests=$(if($null -ne $counts){$counts.total}else{$null})
        executedTests=$(if($null -ne $counts){$counts.executed}else{$null})
        passedTests=$(if($null -ne $counts){$counts.passed}else{$null})
        failedTests=$(if($null -ne $counts){$counts.failed}else{$null})
        skippedTests=$(if($null -ne $counts){$counts.notExecuted}else{$null})
    }
    Assert-CiEvidence $evidence $Commit
    return $evidence
}

function Assert-CiEvidenceFields([object]$Object, [string[]]$Fields) {
    if ($null -eq $Object -or $Object -isnot [System.Management.Automation.PSCustomObject]) { throw 'EVIDENCE_SCHEMA_INVALID' }
    $names = @($Object.PSObject.Properties.Name)
    if ($names.Count -ne $Fields.Count -or @(Compare-Object -CaseSensitive $names $Fields).Count -ne 0) { throw 'EVIDENCE_FIELDS_INVALID' }
}

function Assert-NuGetEvidence([object]$Evidence, [string]$ExpectedCommit, [hashtable]$ActualGraphs) {
    Assert-CiEvidenceFields $Evidence @('schemaVersion','kind','testedCommit','runtimeVersion','runtimeServicing','result','errorCode','graphs')
    if (($Evidence.schemaVersion -isnot [int] -and $Evidence.schemaVersion -isnot [long]) -or $Evidence.schemaVersion -ne 1 -or $Evidence.kind -cne 'nuget' -or $ExpectedCommit -cnotmatch '^[0-9a-f]{40}$' -or $Evidence.testedCommit -cne $ExpectedCommit -or $Evidence.runtimeVersion -cne '10.0.15' -or $Evidence.runtimeServicing -cnotin @('CURRENT_LATEST_SUPPORTED_PATCH','NOT_VERIFIED') -or $Evidence.result -cnotin @('PASS','FAIL') -or $Evidence.errorCode -cnotin @('NONE','VULNERABILITIES_FOUND','AUDIT_NOT_VERIFIED') -or $Evidence.graphs -isnot [array]) { throw 'EVIDENCE_SCHEMA_INVALID' }
    $allowed=@('src/pdf2hwp.app/pdf2hwp.app.csproj|net10.0-windows','src/pdf2hwp.core/pdf2hwp.core.csproj|net10.0','src/pdf2hwp.infrastructure/pdf2hwp.infrastructure.csproj|net10.0','tests/pdf2hwp.tests/pdf2hwp.tests.csproj|net10.0')
    $keys=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $hasFindings=$false
    foreach($graph in $Evidence.graphs) {
        Assert-CiEvidenceFields $graph @('project','framework','graphMatch','packages','findings')
        if ($graph.graphMatch -isnot [bool] -or -not $graph.graphMatch -or $graph.packages -isnot [array] -or $graph.findings -isnot [array]) { throw 'EVIDENCE_GRAPH_INVALID' }
        $key="$($graph.project)|$($graph.framework)"
        if ($key -cnotin $allowed -or -not $keys.Add($key) -or -not $ActualGraphs.ContainsKey($key)) { throw 'EVIDENCE_GRAPH_INVALID' }
        $actual=$ActualGraphs[$key]
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach($p in $graph.packages) {
            Assert-CiEvidenceFields $p @('id','version','classification')
            if ($p.id -isnot [string] -or $p.id -cnotmatch '^[a-z0-9][a-z0-9._-]{0,99}$' -or $p.version -isnot [string] -or $p.version.Length -gt 64 -or $p.version -cnotmatch '^[0-9]+\.[0-9]+\.[0-9]+(?:[.-][0-9A-Za-z.-]+)?$' -or -not $seen.Add($p.id) -or -not $actual.packageVersions.ContainsKey($p.id) -or $actual.packageVersions[$p.id] -cne $p.version) { throw 'EVIDENCE_PACKAGE_INVALID' }
            $expectedClass=if($p.id -in @($actual.directPackageIds)){'direct'}else{'transitive'}
            if ($p.classification -cne $expectedClass) { throw 'EVIDENCE_PACKAGE_INVALID' }
        }
        if ($seen.Count -ne $actual.packageVersions.Count) { throw 'EVIDENCE_GRAPH_MISMATCH' }
        foreach($finding in $graph.findings) {
            Assert-CiEvidenceFields $finding @('package','version','severity','advisory')
            if ($finding.package -isnot [string] -or -not $actual.packageVersions.ContainsKey($finding.package) -or $actual.packageVersions[$finding.package] -cne $finding.version -or $finding.severity -cnotin @('Low','Moderate','High','Critical') -or $finding.advisory -isnot [string] -or $finding.advisory -cnotmatch '^GHSA-[23456789cfghjmpqrvwx]{4}-[23456789cfghjmpqrvwx]{4}-[23456789cfghjmpqrvwx]{4}$') { throw 'EVIDENCE_FINDING_INVALID' }
            $hasFindings=$true
        }
    }
    if ($Evidence.result -ceq 'PASS' -and ($Evidence.errorCode -cne 'NONE' -or $Evidence.runtimeServicing -cne 'CURRENT_LATEST_SUPPORTED_PATCH' -or $keys.Count -ne 4 -or $hasFindings)) { throw 'EVIDENCE_PASS_INCONSISTENT' }
    if ($Evidence.result -ceq 'FAIL' -and ($Evidence.errorCode -ceq 'NONE' -or ($hasFindings -and $Evidence.errorCode -cne 'VULNERABILITIES_FOUND'))) { throw 'EVIDENCE_FAIL_INCONSISTENT' }
}

function Assert-PublishEvidenceSchema([object]$Evidence, [string]$ExpectedCommit, [string]$ExecutablePath) {
    Assert-CiEvidenceFields $Evidence @('schemaVersion','kind','testedCommit','sdkVersion','runtimeVersion','targetFramework','architecture','selfContained','singleFile','executableSize','executableSha256','result','errorCode')
    if (($Evidence.schemaVersion -isnot [int] -and $Evidence.schemaVersion -isnot [long]) -or $Evidence.schemaVersion -ne 1 -or $Evidence.kind -cne 'publish' -or $ExpectedCommit -cnotmatch '^[0-9a-f]{40}$' -or $Evidence.testedCommit -cne $ExpectedCommit -or $Evidence.result -cnotin @('PASS','FAIL') -or $Evidence.errorCode -cnotin @('NONE','PUBLISH_FAILED')) { throw 'EVIDENCE_PUBLISH_INVALID' }
    if ($Evidence.result -ceq 'FAIL') {
        if ($Evidence.errorCode -cne 'PUBLISH_FAILED' -or $null -ne $Evidence.sdkVersion -or $null -ne $Evidence.runtimeVersion -or $null -ne $Evidence.targetFramework -or $null -ne $Evidence.architecture -or $null -ne $Evidence.selfContained -or $null -ne $Evidence.singleFile -or $null -ne $Evidence.executableSize -or $null -ne $Evidence.executableSha256) { throw 'EVIDENCE_PUBLISH_INVALID' }
        return
    }
    if ($Evidence.errorCode -cne 'NONE' -or $Evidence.sdkVersion -cne '10.0.404' -or $Evidence.runtimeVersion -cne '10.0.15' -or $Evidence.targetFramework -cne 'net10.0-windows' -or $Evidence.architecture -cne 'win-x64' -or $Evidence.selfContained -isnot [bool] -or $Evidence.singleFile -isnot [bool] -or -not $Evidence.selfContained -or -not $Evidence.singleFile -or ($Evidence.executableSize -isnot [int] -and $Evidence.executableSize -isnot [long]) -or $Evidence.executableSize -le 0 -or $Evidence.executableSha256 -isnot [string] -or $Evidence.executableSha256 -cnotmatch '^[0-9A-F]{64}$') { throw 'EVIDENCE_PUBLISH_INVALID' }
    $exe=Get-Item -LiteralPath $ExecutablePath -Force -ErrorAction Stop
    $parent=$exe.Directory
    while ($null -ne $parent) { if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'EVIDENCE_PATH_REPARSE' }; $parent=$parent.Parent }
    if ($exe.PSIsContainer -or ($exe.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $exe.Length -ne $Evidence.executableSize -or (Get-FileHash -LiteralPath $exe.FullName -Algorithm SHA256).Hash -cne $Evidence.executableSha256) { throw 'EVIDENCE_PUBLISH_EXECUTABLE_MISMATCH' }
}

function Assert-PublishEvidence([object]$Evidence, [string]$ExpectedCommit, [string]$ExecutablePath, [string]$HostModelPath) {
    Assert-PublishEvidenceSchema $Evidence $ExpectedCommit $ExecutablePath
    if ($Evidence.result -ceq 'PASS') {
        $facts=Get-CiPublishBundleFacts $ExecutablePath $HostModelPath
        if (-not $facts.singleFile -or -not $facts.selfContained -or $facts.architecture -cne $Evidence.architecture -or $facts.coreRuntime -cne $Evidence.runtimeVersion -or $facts.desktopRuntime -cne $Evidence.runtimeVersion) { throw 'EVIDENCE_PUBLISH_OUTPUT_MISMATCH' }
    }
}

function Assert-LicenseEvidenceSchema([object]$Evidence, [string]$ExpectedCommit) {
    $fields=@('schemaVersion','kind','testedCommit','executableSha256','nugetSignatures','runtimeLicense','pdfiumArchive','pdfiumDll','provenance','attestation','trustedRoot','redistributionNotices','archiveSha256','dllSha256','result','errorCode')
    Assert-CiEvidenceFields $Evidence $fields
    if (($Evidence.schemaVersion -isnot [int] -and $Evidence.schemaVersion -isnot [long]) -or $Evidence.schemaVersion -ne 1 -or $Evidence.kind -cne 'license' -or $ExpectedCommit -cnotmatch '^[0-9a-f]{40}$' -or $Evidence.testedCommit -cne $ExpectedCommit -or $Evidence.result -cnotin @('PASS','FAIL') -or $Evidence.errorCode -cnotin @('NONE','LICENSE_VERIFICATION_FAILED')) { throw 'EVIDENCE_LICENSE_INVALID' }
    $statuses=@($Evidence.nugetSignatures,$Evidence.runtimeLicense,$Evidence.pdfiumArchive,$Evidence.pdfiumDll,$Evidence.provenance,$Evidence.attestation,$Evidence.trustedRoot,$Evidence.redistributionNotices)
    foreach ($status in $statuses) { if ($status -cnotin @('PASS','FAIL','NOT_RUN')) { throw 'EVIDENCE_LICENSE_INVALID' } }
    if ($null -ne $Evidence.executableSha256 -and ($Evidence.executableSha256 -isnot [string] -or $Evidence.executableSha256 -cnotmatch '^[0-9A-F]{64}$')) { throw 'EVIDENCE_LICENSE_INVALID' }
    if ($Evidence.result -ceq 'PASS' -and ($Evidence.errorCode -cne 'NONE' -or $null -eq $Evidence.executableSha256 -or @($statuses | Where-Object { $_ -cne 'PASS' }).Count -ne 0 -or $Evidence.archiveSha256 -cne '88276459349B291C41F10422DAD0210F007C04D919C8FA56472B6B7C6406ADF4' -or $Evidence.dllSha256 -cne 'D3D9F4B7C9DABE3363F30779C5C3C715C47332749FA590E4B4A2B8B6780CB1C4')) { throw 'EVIDENCE_LICENSE_INCONSISTENT' }
    if ($Evidence.result -ceq 'FAIL' -and ($Evidence.errorCode -cne 'LICENSE_VERIFICATION_FAILED' -or @($statuses | Where-Object { $_ -cne 'PASS' }).Count -eq 0)) { throw 'EVIDENCE_LICENSE_INCONSISTENT' }
    if ($null -ne $Evidence.archiveSha256 -and $Evidence.archiveSha256 -cne '88276459349B291C41F10422DAD0210F007C04D919C8FA56472B6B7C6406ADF4') { throw 'EVIDENCE_LICENSE_INVALID' }
    if ($null -ne $Evidence.dllSha256 -and $Evidence.dllSha256 -cne 'D3D9F4B7C9DABE3363F30779C5C3C715C47332749FA590E4B4A2B8B6780CB1C4') { throw 'EVIDENCE_LICENSE_INVALID' }
}

function Assert-CiEvidenceFile([string]$Directory, [string]$ExpectedCommit, [ValidateSet('canonical','nuget','publish','license')][string]$Kind='canonical', [hashtable]$ActualGraphs=@{}, [string]$ExecutablePath, [string]$HostModelPath) {
    $dir = Get-Item -LiteralPath $Directory -Force -ErrorAction Stop
    if (-not $dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'EVIDENCE_DIRECTORY_INVALID' }
    $parent = $dir
    while ($null -ne $parent) { if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'EVIDENCE_PATH_REPARSE' }; $parent = $parent.Parent }
    $items = @(Get-ChildItem -LiteralPath $dir.FullName -Force)
    $fileName = switch ($Kind) { 'canonical' {'canonical-verification.summary.json'} 'nuget' {'nuget-verification.summary.json'} 'publish' {'publish-verification.summary.json'} 'license' {'license-verification.summary.json'} }
    $maxBytes = if ($Kind -ceq 'canonical') { 16384 } else { 1048576 }
    if ($items.Count -ne 1 -or $items[0].Name -cne $fileName -or $items[0].PSIsContainer -or ($items[0].Attributes -band [IO.FileAttributes]::ReparsePoint) -or $items[0].Length -gt $maxBytes) { throw 'EVIDENCE_FILE_INVALID' }
    $bytes = [IO.File]::ReadAllBytes($items[0].FullName)
    try { $json = [Text.UTF8Encoding]::new($false,$true).GetString($bytes) | ConvertFrom-Json -ErrorAction Stop } catch { throw 'EVIDENCE_JSON_INVALID' }
    switch ($Kind) { 'canonical' { Assert-CiEvidence $json $ExpectedCommit } 'nuget' { Assert-NuGetEvidence $json $ExpectedCommit $ActualGraphs } 'publish' { Assert-PublishEvidence $json $ExpectedCommit $ExecutablePath $HostModelPath } 'license' { Assert-LicenseEvidenceSchema $json $ExpectedCommit } }
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
}

function Get-CiFileIdentity([IO.FileStream]$Stream) {
    if (-not $IsWindows) { throw 'EVIDENCE_FILE_ID_PLATFORM_UNSUPPORTED' }
    if (-not ('Pdf2HwpEvidenceFileId' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class Pdf2HwpEvidenceFileId {
    [StructLayout(LayoutKind.Sequential)]
    public struct Information {
        public uint Attributes, CreationLow, CreationHigh, AccessLow, AccessHigh, WriteLow, WriteHigh;
        public uint VolumeSerial, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
    }
    [DllImport("kernel32.dll", SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool GetFileInformationByHandle(SafeFileHandle handle, out Information information);
    public static string Identity(SafeFileHandle handle) {
        Information info;
        if (!GetFileInformationByHandle(handle, out info)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
        return String.Format("{0:X8}:{1:X8}{2:X8}", info.VolumeSerial, info.IndexHigh, info.IndexLow);
    }
}
'@
    }
    return [Pdf2HwpEvidenceFileId]::Identity($Stream.SafeFileHandle)
}

function Assert-CiEvidenceSnapshot([string]$Directory, [string]$ExpectedCommit, [string]$ExpectedHash) {
    if ($ExpectedHash -cnotmatch '^[0-9A-F]{64}$') { throw 'EVIDENCE_SNAPSHOT_HASH_INVALID' }
    $actual=Assert-CiEvidenceFile $Directory $ExpectedCommit 'canonical'
    if ($actual -cne $ExpectedHash) { throw 'EVIDENCE_SNAPSHOT_CHANGED' }
}

function Assert-CiStagedFile([string]$Directory, [string]$Name, [string]$ExpectedHash, [string]$ExpectedIdentity, [long]$ExpectedSize) {
    if ($Name -cnotin @('canonical-verification.summary.json','nuget-verification.summary.json','publish-verification.summary.json','license-verification.summary.json') -or $ExpectedHash -cnotmatch '^[0-9A-F]{64}$' -or $ExpectedIdentity -cnotmatch '^[0-9A-F]{8}:[0-9A-F]{16}$' -or $ExpectedSize -le 0 -or $ExpectedSize -gt 1048576) { throw 'EVIDENCE_FINAL_METADATA_INVALID' }
    $dir = Get-Item -LiteralPath $Directory -Force -ErrorAction Stop
    if (-not $dir.PSIsContainer) { throw 'EVIDENCE_DIRECTORY_INVALID' }
    $parent = $dir
    while ($null -ne $parent) { if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'EVIDENCE_PATH_REPARSE' }; $parent = $parent.Parent }
    $items = @(Get-ChildItem -LiteralPath $dir.FullName -Force)
    if ($items.Count -ne 1 -or $items[0].Name -cne $Name -or $items[0].PSIsContainer -or ($items[0].Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'EVIDENCE_FILE_INVALID' }
    $handle = [IO.File]::Open($items[0].FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        if ($handle.Length -ne $ExpectedSize -or (Get-CiFileIdentity $handle) -cne $ExpectedIdentity -or [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($handle)) -cne $ExpectedHash) { throw 'EVIDENCE_FINAL_MISMATCH' }
    } finally { $handle.Dispose() }
}
