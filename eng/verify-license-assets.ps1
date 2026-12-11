param(
    [string]$PublishDirectory = 'artifacts\win-x64-singlefile',
    [string]$CiEvidenceDirectory,
    [string]$TestedCommit,
    [string]$AuditDirectory = 'artifacts\license-audit'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$audit = if ([IO.Path]::IsPathRooted($AuditDirectory)) { $AuditDirectory } else { Join-Path $root $AuditDirectory }
$publish = if ([System.IO.Path]::IsPathRooted($PublishDirectory)) { $PublishDirectory } else { Join-Path $root $PublishDirectory }
$expectedDllHash = 'D3D9F4B7C9DABE3363F30779C5C3C715C47332749FA590E4B4A2B8B6780CB1C4'
$expectedArchiveHash = '88276459349B291C41F10422DAD0210F007C04D919C8FA56472B6B7C6406ADF4'
$checkedExecutableHash=$null
$licenseStates=[ordered]@{nugetSignatures='NOT_RUN';runtimeLicense='NOT_RUN';pdfiumArchive='NOT_RUN';pdfiumDll='NOT_RUN';provenance='NOT_RUN';attestation='NOT_RUN';trustedRoot='NOT_RUN';redistributionNotices='NOT_RUN'}
$activeLicenseStage=$null
if ($CiEvidenceDirectory) {
    $actualCommit=(& git -C $root rev-parse HEAD 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $TestedCommit -cnotmatch '^[0-9a-f]{40}$' -or $actualCommit -cne $TestedCommit) { throw 'LICENSE_COMMIT_INVALID' }
    if (Test-Path -LiteralPath $CiEvidenceDirectory) { throw 'LICENSE_EVIDENCE_DIRECTORY_EXISTS' }
}
function Write-LicensePublicEvidence([string]$Result) {
    if (-not $CiEvidenceDirectory) { return }
    . (Join-Path $PSScriptRoot 'ci-evidence-common.ps1')
    $record=[pscustomobject][ordered]@{schemaVersion=1;kind='license';testedCommit=$TestedCommit;executableSha256=$checkedExecutableHash;nugetSignatures=$licenseStates.nugetSignatures;runtimeLicense=$licenseStates.runtimeLicense;pdfiumArchive=$licenseStates.pdfiumArchive;pdfiumDll=$licenseStates.pdfiumDll;provenance=$licenseStates.provenance;attestation=$licenseStates.attestation;trustedRoot=$licenseStates.trustedRoot;redistributionNotices=$licenseStates.redistributionNotices;archiveSha256=$(if($licenseStates.pdfiumArchive -eq 'PASS'){$expectedArchiveHash}else{$null});dllSha256=$(if($licenseStates.pdfiumDll -eq 'PASS'){$expectedDllHash}else{$null});result=$Result;errorCode=$(if($Result -eq 'PASS'){'NONE'}else{'LICENSE_VERIFICATION_FAILED'})}
    Assert-LicenseEvidenceSchema $record $TestedCommit
    if (Test-Path -LiteralPath $CiEvidenceDirectory) { throw 'LICENSE_EVIDENCE_DIRECTORY_EXISTS' }
    New-Item -ItemType Directory -Path $CiEvidenceDirectory -ErrorAction Stop | Out-Null
    $record | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $CiEvidenceDirectory 'license-verification.summary.json') -Encoding utf8
}
try {

function Assert-Equal([string]$actual, [string]$expected, [string]$label) {
    if ($actual -ine $expected) { throw "$label mismatch. Expected '$expected', got '$actual'." }
}
function Get-RawSha256([string]$path) {
    (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
}
function Get-RawSha256FromBytes([byte[]]$bytes) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { [Convert]::ToHexString($sha.ComputeHash($bytes)) } finally { $sha.Dispose() }
}
function Get-CanonicalTextSha256FromText([string]$text) {
    $normalized = $text.Replace("`r`n", "`n").Replace("`r", "`n")
    $utf8 = [System.Text.UTF8Encoding]::new($false, $true)
    Get-RawSha256FromBytes ($utf8.GetBytes($normalized))
}
function Get-CanonicalTextSha256([string]$path) {
    $utf8 = [System.Text.UTF8Encoding]::new($false, $true)
    $text = $utf8.GetString([System.IO.File]::ReadAllBytes($path))
    Get-CanonicalTextSha256FromText $text
}
function Assert-TextAssetEqual([string]$sourcePath, [string]$targetPath, [string]$label) {
    $sourceRaw = Get-RawSha256 $sourcePath
    $targetRaw = Get-RawSha256 $targetPath
    if ($sourceRaw -ieq $targetRaw) {
        if (-not $CiEvidenceDirectory) { Write-Output "TEXT_CONTENT_VERIFIED: $label (raw SHA-256 exact match: $sourceRaw)" }
        return
    }
    $sourceCanonical = Get-CanonicalTextSha256 $sourcePath
    $targetCanonical = Get-CanonicalTextSha256 $targetPath
    if ($sourceCanonical -ine $targetCanonical) {
        throw "$label text content mismatch. Source canonical SHA-256 '$sourceCanonical', target canonical SHA-256 '$targetCanonical'; source raw SHA-256 '$sourceRaw', target raw SHA-256 '$targetRaw'."
    }
    if (-not $CiEvidenceDirectory) { Write-Output "TEXT_CONTENT_VERIFIED: $label (canonical SHA-256: $sourceCanonical)" }
    if ($sourceRaw -ine $targetRaw -and -not $CiEvidenceDirectory) {
        Write-Output "RAW_EOL_DIFFERENCE: $label (source raw SHA-256: $sourceRaw; target raw SHA-256: $targetRaw)"
    }
}
function Get-ZipEntryHash([string]$archivePath, [string]$entryName) {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($archivePath)
    try {
        $entry = $zip.GetEntry($entryName)
        if ($null -eq $entry) { throw "Missing archive entry '$entryName' in '$archivePath'." }
        $stream = $entry.Open()
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { [Convert]::ToHexString($sha.ComputeHash($stream)) } finally { $stream.Dispose(); $sha.Dispose() }
    } finally { $zip.Dispose() }
}

# Exercise the narrow text normalization and byte-exact binary hash rules before auditing assets.
$crlfSample = "A`r`nB`r`n"
$lfSample = "A`nB`n"
$changedSample = "A`nC`n"
Assert-Equal (Get-CanonicalTextSha256FromText $crlfSample) (Get-CanonicalTextSha256FromText $lfSample) 'Canonical text EOL self-test'
if ((Get-CanonicalTextSha256FromText $crlfSample) -ieq (Get-CanonicalTextSha256FromText $changedSample)) {
    throw 'Canonical text content-change self-test unexpectedly matched.'
}
$binarySample = [byte[]]@(0x41, 0x42)
$binarySampleChanged = [byte[]]@(0x41, 0x43)
if ((Get-RawSha256FromBytes $binarySample) -ieq (Get-RawSha256FromBytes $binarySampleChanged)) {
    throw 'Binary byte-change self-test unexpectedly matched.'
}
Write-Output 'LICENSE_TEXT_NORMALIZATION_SELF_TESTS_PASS'

New-Item -ItemType Directory -Force -Path $audit | Out-Null
[xml]$buildProps = Get-Content -Raw -LiteralPath (Join-Path $root 'Directory.Build.props')
[xml]$appProject = Get-Content -Raw -LiteralPath (Join-Path $root 'src\Pdf2Hwp.App\Pdf2Hwp.App.csproj')
$assetFrameworkName = $buildProps.Project.PropertyGroup | Where-Object TargetFramework | Select-Object -ExpandProperty TargetFramework -First 1
$appTargetFramework = $appProject.Project.PropertyGroup | Where-Object TargetFramework | Select-Object -ExpandProperty TargetFramework -First 1
$runtimePolicyVersion = $buildProps.Project.PropertyGroup | Where-Object RuntimeFrameworkVersion | Select-Object -ExpandProperty RuntimeFrameworkVersion -First 1
if (-not $assetFrameworkName -or -not $appTargetFramework) { throw 'TARGET_FRAMEWORK_MISSING' }
if (-not $runtimePolicyVersion) { throw 'AUDITED_RUNTIME_VERSION_MISSING' }
. (Join-Path $PSScriptRoot 'publish-bundle-common.ps1')
$sdk=(& dotnet --version 2>$null | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $sdk -cne '10.0.404') { throw 'LICENSE_SDK_INVALID' }
$dotnet=Get-Command dotnet -CommandType Application -ErrorAction Stop | Select-Object -First 1
$hostModel=Join-Path (Split-Path $dotnet.Source -Parent) 'sdk/10.0.404/Microsoft.NET.HostModel.dll'
$bundle=Get-CiPublishBundleFacts (Join-Path $publish 'PDF2HWP.exe') $hostModel -IncludeDeps
$checkedExecutableHash=(Get-FileHash -LiteralPath (Join-Path $publish 'PDF2HWP.exe') -Algorithm SHA256).Hash
$publishedDeps = $bundle.embeddedDeps
$publishedApp = $publishedDeps.targets.PSObject.Properties[$publishedDeps.runtimeTarget.name].Value.PSObject.Properties | Where-Object Name -like 'PDF2HWP/*' | Select-Object -First 1
$coreVersion = [string]$publishedApp.Value.dependencies.'runtimepack.Microsoft.NETCore.App.Runtime.win-x64'
$desktopVersion = [string]$publishedApp.Value.dependencies.'runtimepack.Microsoft.WindowsDesktop.App.Runtime.win-x64'
if (-not $coreVersion -or -not $desktopVersion) { throw 'Published runtime versions missing from deps.json.' }
foreach ($pair in @(@('Microsoft.NETCore.App.Runtime.win-x64',$coreVersion), @('Microsoft.WindowsDesktop.App.Runtime.win-x64',$desktopVersion))) {
    $rootPath = Join-Path $root "licenses\third-party\$($pair[0])"
    $versions = @(Get-ChildItem -LiteralPath $rootPath -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
    if ($pair[1] -notin $versions) { throw "RUNTIME_LICENSE_BUNDLE_MISMATCH: $($pair[0]) resolved=$($pair[1]) bundle=$($versions -join ',')" }
}
$downloads = @(
    @{ Name='pdfium-win-x64.tgz'; Uri='https://github.com/bblanchon/pdfium-binaries/releases/download/chromium%2F7961/pdfium-win-x64.tgz' },
    @{ Name='pdfium-attestation.json'; Uri='https://github.com/bblanchon/pdfium-binaries/releases/download/chromium%2F7961/pdfium-attestation.json' },
    @{ Name='bblanchon.PDFium.Win32.152.0.7961.nupkg'; Uri='https://api.nuget.org/v3-flatcontainer/bblanchon.pdfium.win32/152.0.7961/bblanchon.pdfium.win32.152.0.7961.nupkg' },
    @{ Name='pdfpig.0.1.15.nupkg'; Uri='https://api.nuget.org/v3-flatcontainer/pdfpig/0.1.15/pdfpig.0.1.15.nupkg' },
    @{ Name='pdftoimage.5.4.0.nupkg'; Uri='https://api.nuget.org/v3-flatcontainer/pdftoimage/5.4.0/pdftoimage.5.4.0.nupkg' },
    @{ Name='skiasharp.4.150.1.nupkg'; Uri='https://api.nuget.org/v3-flatcontainer/skiasharp/4.150.1/skiasharp.4.150.1.nupkg' },
    @{ Name='skiasharp.nativeassets.win32.4.150.1.nupkg'; Uri='https://api.nuget.org/v3-flatcontainer/skiasharp.nativeassets.win32/4.150.1/skiasharp.nativeassets.win32.4.150.1.nupkg' },
    @{ Name="microsoft.netcore.app.runtime.win-x64.$coreVersion.nupkg"; Uri="https://api.nuget.org/v3-flatcontainer/microsoft.netcore.app.runtime.win-x64/$coreVersion/microsoft.netcore.app.runtime.win-x64.$coreVersion.nupkg" },
    @{ Name="microsoft.windowsdesktop.app.runtime.win-x64.$desktopVersion.nupkg"; Uri="https://api.nuget.org/v3-flatcontainer/microsoft.windowsdesktop.app.runtime.win-x64/$desktopVersion/microsoft.windowsdesktop.app.runtime.win-x64.$desktopVersion.nupkg" })
foreach ($download in $downloads) {
    $path = Join-Path $audit $download.Name
    if (-not (Test-Path $path -PathType Leaf)) { Invoke-WebRequest -Uri $download.Uri -OutFile $path }
}
$releaseDirectory = Join-Path $audit 'release'
if (-not (Test-Path (Join-Path $releaseDirectory 'bin\pdfium.dll') -PathType Leaf)) {
    New-Item -ItemType Directory -Force -Path $releaseDirectory | Out-Null
    if ($CiEvidenceDirectory) { $null=@(& tar.exe -xzf (Join-Path $audit 'pdfium-win-x64.tgz') -C $releaseDirectory 2>&1) } else { & tar.exe -xzf (Join-Path $audit 'pdfium-win-x64.tgz') -C $releaseDirectory }
    if ($LASTEXITCODE -ne 0) { throw "Could not extract the official PDFium release archive (exit code $LASTEXITCODE)." }
}

$infraProject = Join-Path $root 'src\Pdf2Hwp.Infrastructure\Pdf2Hwp.Infrastructure.csproj'
[xml]$projectXml = Get-Content $infraProject -Raw
$projectPackages = @{}
foreach ($reference in $projectXml.SelectNodes('/Project/ItemGroup/PackageReference')) {
    $packageId = $reference.GetAttribute('Include')
    $packageVersion = $reference.GetAttribute('Version')
    if ($packageId) { $projectPackages[$packageId] = $packageVersion }
}
Assert-Equal $projectPackages['PdfPig'] '0.1.15' 'Direct PdfPig package version'
Assert-Equal $projectPackages['PDFtoImage'] '5.4.0' 'Direct PDFtoImage package version'

$assetsPath = Join-Path $root 'src\Pdf2Hwp.Infrastructure\obj\project.assets.json'
$assets = Get-Content $assetsPath -Raw | ConvertFrom-Json
foreach ($package in @('PDFtoImage/5.4.0','PdfPig/0.1.15','bblanchon.PDFium.Win32/152.0.7961','SkiaSharp/4.150.1','SkiaSharp.NativeAssets.Win32/4.150.1')) {
    if (-not $assets.libraries.PSObject.Properties.Name.Contains($package)) { throw "Resolved package missing from project.assets.json: $package" }
}
$assetFramework = $assets.project.frameworks.PSObject.Properties.Name | Where-Object { $_ -eq $assetFrameworkName } | Select-Object -First 1
$frameworkAssets = if ($assetFramework) { $assets.targets.PSObject.Properties[$assetFramework].Value } else { $null }
if ($null -eq $frameworkAssets) { throw "The $assetFrameworkName dependency target is missing from project.assets.json." }
if ($null -eq $frameworkAssets.'bblanchon.PDFium.Win32/152.0.7961'.runtimeTargets.'runtimes/win-x64/native/pdfium.dll') {
    throw 'The expected win-x64 PDFium native runtime asset is missing.'
}
$appDeps = $publishedDeps
$publishedPackages = @($appDeps.libraries.PSObject.Properties | Where-Object { $_.Value.type -in @('package','runtimepack') } | ForEach-Object Name)
foreach ($package in @('PdfPig/0.1.15','PDFtoImage/5.4.0','bblanchon.PDFium.Win32/152.0.7961','SkiaSharp/4.150.1','SkiaSharp.NativeAssets.Win32/4.150.1')) {
    if ($package -notin $publishedPackages) { throw "Resolved publish dependency missing from PDF2HWP.deps.json: $package" }
}
$appTargetName = $appDeps.runtimeTarget.name
$appTarget = $appDeps.targets.PSObject.Properties[$appTargetName].Value
$appEntry = $appTarget.PSObject.Properties | Where-Object Name -like 'PDF2HWP/*' | Select-Object -First 1
if ($null -eq $appEntry) { throw 'Published app dependency entry missing from PDF2HWP.deps.json.' }
foreach ($runtime in @(
    @{ Id='Microsoft.NETCore.App.Runtime.win-x64'; Resolved=[string]$appEntry.Value.dependencies.'runtimepack.Microsoft.NETCore.App.Runtime.win-x64' },
    @{ Id='Microsoft.WindowsDesktop.App.Runtime.win-x64'; Resolved=[string]$appEntry.Value.dependencies.'runtimepack.Microsoft.WindowsDesktop.App.Runtime.win-x64' }
)) {
    if (-not $runtime.Resolved) { throw "Published runtime package missing: $($runtime.Id)" }
    if ($runtime.Resolved -ne $runtimePolicyVersion) { throw "RUNTIME_VERSION_POLICY_MISMATCH: $($runtime.Id) policy=$runtimePolicyVersion resolved=$($runtime.Resolved)" }
    $bundleRoot = Join-Path $root "licenses\third-party\$($runtime.Id)"
    $noticeVersions = @(Get-ChildItem -LiteralPath $bundleRoot -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
    if ($runtime.Resolved -notin $noticeVersions) { throw "RUNTIME_LICENSE_BUNDLE_MISMATCH: $($runtime.Id) resolved=$($runtime.Resolved) bundle=$($noticeVersions -join ',')" }
    $expectedPackage = "runtimepack.$($runtime.Id)/$($runtime.Resolved)"
    if ($expectedPackage -notin $publishedPackages) { throw "RUNTIME_LICENSE_BUNDLE_MISMATCH: deps.json package $expectedPackage missing" }
    $runtime.Nupkg = Join-Path $audit ("$($runtime.Id.ToLowerInvariant()).$($runtime.Resolved).nupkg")
}

$archive = Join-Path $audit 'pdfium-win-x64.tgz'
$attestationPath = Join-Path $audit 'pdfium-attestation.json'
$nupkg = Join-Path $audit 'bblanchon.PDFium.Win32.152.0.7961.nupkg'
$releaseDll = Join-Path $releaseDirectory 'bin\pdfium.dll'
$projectDll = Join-Path $root "src\Pdf2Hwp.App\bin\Release\$appTargetFramework\win-x64\pdfium.dll"
foreach ($required in @($archive,$attestationPath,$nupkg,$releaseDll,$projectDll)) {
    if (-not (Test-Path $required -PathType Leaf)) { throw "Required local audit/build file is missing: $required" }
}
$activeLicenseStage='pdfiumArchive'
Assert-Equal (Get-RawSha256 $archive) $expectedArchiveHash 'Official PDFium release archive SHA-256'
$licenseStates.pdfiumArchive='PASS';$activeLicenseStage='provenance'
$payload = (Get-Content $attestationPath -Raw | ConvertFrom-Json).dsseEnvelope.payload
$statement = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json
$subject = $statement.subject | Where-Object name -eq 'pdfium-win-x64.tgz' | Select-Object -First 1
if ($null -eq $subject) { throw 'The attestation does not name pdfium-win-x64.tgz.' }
Assert-Equal $subject.digest.sha256 $expectedArchiveHash 'Attested PDFium release archive digest'
$activeLicenseStage='pdfiumDll'
Assert-Equal (Get-ZipEntryHash $nupkg 'runtimes/win-x64/native/pdfium.dll') $expectedDllHash 'NuGet package PDFium DLL SHA-256'
Assert-Equal (Get-RawSha256 $releaseDll) $expectedDllHash 'Official release archive PDFium DLL SHA-256'
Assert-Equal (Get-RawSha256 $projectDll) $expectedDllHash 'Project Release PDFium DLL SHA-256'
$licenseStates.pdfiumDll='PASS';$activeLicenseStage='provenance'
Assert-Equal (Get-Content (Join-Path $audit 'release\VERSION') -Raw).Trim() "MAJOR=152`nMINOR=0`nBUILD=7961`nPATCH=0" 'Official archive PDFium version'

$pdfiumLicenseSource = Join-Path $audit 'release\licenses'
$pdfiumLicenseTarget = Join-Path $root 'licenses\third-party\PDFium\152.0.7961\licenses'
$archiveLicenseNames = @(Get-ChildItem $pdfiumLicenseSource -File | Sort-Object Name | Select-Object -ExpandProperty Name)
if ($archiveLicenseNames.Count -ne 15) { throw "Expected 15 official PDFium component license files; found $($archiveLicenseNames.Count)." }
foreach ($name in $archiveLicenseNames) {
    $source = Join-Path $pdfiumLicenseSource $name
    $target = Join-Path $pdfiumLicenseTarget $name
    if (-not (Test-Path $target -PathType Leaf)) { throw "PDFium original notice was not preserved: $name" }
    Assert-TextAssetEqual $source $target "Preserved PDFium original '$name'"
}
$activeLicenseStage='nugetSignatures'

$nupkgPaths = @(
    (Join-Path $audit 'bblanchon.PDFium.Win32.152.0.7961.nupkg'),
    (Join-Path $audit 'pdfpig.0.1.15.nupkg'),
    (Join-Path $audit 'pdftoimage.5.4.0.nupkg'),
    (Join-Path $audit 'skiasharp.4.150.1.nupkg'),
    (Join-Path $audit 'skiasharp.nativeassets.win32.4.150.1.nupkg')
)
foreach ($runtimeId in @('runtimepack.Microsoft.NETCore.App.Runtime.win-x64','runtimepack.Microsoft.WindowsDesktop.App.Runtime.win-x64')) { $runtimeVersion=[string]$appEntry.Value.dependencies.$runtimeId; if (-not $runtimeVersion) { throw "Published runtime package missing: $runtimeId" }; $packageName=$runtimeId.Replace('runtimepack.','').ToLowerInvariant(); $nupkgPaths += Join-Path $audit "$packageName.$runtimeVersion.nupkg" }
foreach ($packagePath in $nupkgPaths) { if (-not (Test-Path $packagePath -PathType Leaf)) { throw "Package archive is missing for signature verification: $packagePath" } }
$verifyOutput = & dotnet nuget verify --all $nupkgPaths 2>&1
$verifyExitCode = $LASTEXITCODE
$verifyLog = Join-Path $audit 'nuget-package-signature-verification.log'
$verifyOutput | Set-Content $verifyLog
if ($verifyExitCode -ne 0) { throw "NuGet package signature verification failed with exit code $verifyExitCode. See artifacts/license-audit/nuget-package-signature-verification.log." }
$licenseStates.nugetSignatures='PASS';$activeLicenseStage='runtimeLicense'

foreach ($runtime in @(
    @{ Id='Microsoft.NETCore.App.Runtime.win-x64'; Version=$coreVersion; Files=@('LICENSE.TXT','THIRD-PARTY-NOTICES.TXT') },
    @{ Id='Microsoft.WindowsDesktop.App.Runtime.win-x64'; Version=$desktopVersion; Files=@('LICENSE') }
)) {
    $packageName = $runtime.Id.ToLowerInvariant()
    $packagePath = Join-Path $audit "$packageName.$($runtime.Version).nupkg"
    foreach ($file in $runtime.Files) {
        $sourcePath = Join-Path $root "licenses\third-party\$($runtime.Id)\$($runtime.Version)\$file"
        if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) { throw "RUNTIME_LICENSE_FILE_MISSING: $sourcePath" }
        Assert-Equal (Get-RawSha256 $sourcePath) (Get-ZipEntryHash $packagePath $file) "Official runtime package original $($runtime.Id)/$file SHA-256"
    }
}
$licenseStates.runtimeLicense='PASS';$activeLicenseStage='redistributionNotices'

$noticeSource = Join-Path $root 'THIRD_PARTY_NOTICES.md'
$licensesSource = Join-Path $root 'licenses\third-party'
$noticeOutput = Join-Path $publish 'THIRD_PARTY_NOTICES.md'
$licensesOutput = Join-Path $publish 'licenses\third-party'
if (-not (Test-Path $noticeOutput -PathType Leaf)) { throw 'Published package does not contain THIRD_PARTY_NOTICES.md.' }
Assert-TextAssetEqual $noticeSource $noticeOutput 'Published THIRD_PARTY_NOTICES.md'
foreach ($sourceFile in Get-ChildItem $licensesSource -Recurse -File) {
    $relative = $sourceFile.FullName.Substring($licensesSource.Length).TrimStart('\')
    $publishedFile = Join-Path $licensesOutput $relative
    if (-not (Test-Path $publishedFile -PathType Leaf)) { throw "Published package is missing original license/notice: $relative" }
    Assert-TextAssetEqual $sourceFile.FullName $publishedFile "Published original license/notice '$relative'"
}
$licenseStates.redistributionNotices='PASS';$activeLicenseStage='attestation'

$gh = Get-Command gh -ErrorAction SilentlyContinue
if ($null -eq $gh) { throw 'GitHub CLI is required to cryptographically verify the downloaded release attestation.' }
$env:GH_CONFIG_DIR = Join-Path $audit 'gh-config'
$attestationLog = Join-Path $audit 'pdfium-attestation-verification.log'
$ghOutput = & gh attestation verify $archive --bundle $attestationPath --repo bblanchon/pdfium-binaries --signer-workflow bblanchon/pdfium-binaries/.github/workflows/build-all.yml --source-ref refs/heads/master 2>&1
$ghExitCode = $LASTEXITCODE
$ghOutput | Set-Content $attestationLog
if ($ghExitCode -ne 0) { throw "PDFium release attestation verification failed with exit code $ghExitCode. See artifacts/license-audit/pdfium-attestation-verification.log." }
$licenseStates.provenance='PASS';$licenseStates.attestation='PASS';$licenseStates.trustedRoot='PASS';$activeLicenseStage=$null
Write-LicensePublicEvidence 'PASS'

Write-Output 'LICENSE_ASSETS_VERIFIED'
Write-Output "PDFium archive SHA-256: $expectedArchiveHash"
Write-Output "PDFium DLL SHA-256 (NuGet/release/project): $expectedDllHash"
Write-Output "PDFium component license files: $($archiveLicenseNames.Count)"
Write-Output "NuGet packages with verified signatures: $($nupkgPaths.Count)"
if (-not $CiEvidenceDirectory) { Write-Output "Published notice bundle: $noticeOutput + $licensesOutput" }
} catch {
    if ($CiEvidenceDirectory) {
        if ($activeLicenseStage -and $licenseStates[$activeLicenseStage] -eq 'NOT_RUN') { $licenseStates[$activeLicenseStage]='FAIL' }
        try { Write-LicensePublicEvidence 'FAIL' } catch { }
        Write-Error 'LICENSE_VERIFICATION_FAILED' -ErrorAction Continue
        exit 1
    }
    throw
}
