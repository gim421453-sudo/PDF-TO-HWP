param([string]$OutputDirectory = 'artifacts\win-x64-singlefile', [string]$CiEvidenceDirectory, [string]$TestedCommit)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if ($CiEvidenceDirectory) {
    $actualCommit=(& git -C $root rev-parse HEAD 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $TestedCommit -cnotmatch '^[0-9a-f]{40}$' -or $actualCommit -cne $TestedCommit) { throw 'PUBLISH_COMMIT_INVALID' }
    if (Test-Path -LiteralPath $CiEvidenceDirectory) { throw 'PUBLISH_EVIDENCE_DIRECTORY_EXISTS' }
}
try {
$out = if ([System.IO.Path]::IsPathRooted($OutputDirectory)) { $OutputDirectory } else { Join-Path $root $OutputDirectory }
$project = Join-Path $root 'src\Pdf2Hwp.App\Pdf2Hwp.App.csproj'
$runtimeVersion = ([xml](Get-Content (Join-Path $root 'Directory.Build.props') -Raw)).Project.PropertyGroup | Where-Object RuntimeFrameworkVersion | Select-Object -ExpandProperty RuntimeFrameworkVersion -First 1
if (-not $runtimeVersion) { throw 'AUDITED_RUNTIME_VERSION_MISSING' }
$publishArgs=@('publish',$project,'-c','Release','-r','win-x64','--self-contained','true','-p:PublishSingleFile=true','-p:IncludeNativeLibrariesForSelfExtract=true','-p:PublishTrimmed=false','-p:DebugSymbols=false','-p:DebugType=None','-p:CopyOutputSymbolsToPublishDirectory=false','-p:CopyDebugSymbolFilesFromPackages=false','-p:NuGetAudit=false','-p:RestoreIgnoreFailedSources=true','-m:1','-nr:false','-p:UseSharedCompilation=false',"-p:RuntimeFrameworkVersion=$runtimeVersion",'-o',$out)
if ($CiEvidenceDirectory) { $null=@(& dotnet @publishArgs 2>&1) } else { & dotnet @publishArgs }
if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed with exit code $LASTEXITCODE." }
$expected = Join-Path $out 'PDF2HWP.exe'
if (-not (Test-Path $expected)) {
    $legacy = Join-Path $out 'Pdf2Hwp.App.exe'
    if (Test-Path $legacy) { Copy-Item $legacy $expected -Force }
}
if (-not (Test-Path $expected)) { throw 'Publish output executable PDF2HWP.exe was not created.' }
$noticeSource = Join-Path $root 'THIRD_PARTY_NOTICES.md'
$licensesSource = Join-Path $root 'licenses\third-party'
if (-not (Test-Path $noticeSource -PathType Leaf)) { throw 'THIRD_PARTY_NOTICES.md is required for a redistributable package.' }
if (-not (Test-Path $licensesSource -PathType Container)) { throw 'The original third-party license bundle is missing.' }
Copy-Item -LiteralPath $noticeSource -Destination (Join-Path $out 'THIRD_PARTY_NOTICES.md') -Force
$licenseOutput = Join-Path $out 'licenses\third-party'
New-Item -ItemType Directory -Force -Path $licenseOutput | Out-Null
Copy-Item -Path (Join-Path $licensesSource '*') -Destination $licenseOutput -Recurse -Force
$requiredNotices = @(
    "licenses\third-party\Microsoft.NETCore.App.Runtime.win-x64\$runtimeVersion\LICENSE.TXT",
    "licenses\third-party\Microsoft.NETCore.App.Runtime.win-x64\$runtimeVersion\THIRD-PARTY-NOTICES.TXT",
    "licenses\third-party\Microsoft.WindowsDesktop.App.Runtime.win-x64\$runtimeVersion\LICENSE",
    'licenses\third-party\PDFium\152.0.7961\LICENSE',
    'licenses\third-party\PDFium\152.0.7961\licenses\abseil.txt',
    'licenses\third-party\PDFium\152.0.7961\licenses\pdfium.txt',
    'licenses\third-party\SkiaSharp\4.150.1\THIRD-PARTY-NOTICES.txt'
)
foreach ($relativePath in $requiredNotices) {
    if (-not (Test-Path (Join-Path $out $relativePath) -PathType Leaf)) {
        throw "Required license/notice file was not packaged: $relativePath"
    }
}
if (-not $CiEvidenceDirectory) { Get-Item $expected,(Join-Path $out 'THIRD_PARTY_NOTICES.md') | Select-Object FullName,Length }
if ($CiEvidenceDirectory) {
    . (Join-Path $PSScriptRoot 'ci-evidence-common.ps1')
    . (Join-Path $PSScriptRoot 'publish-bundle-common.ps1')
    $sdk=(& dotnet --version 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $sdk -cne '10.0.404') { throw 'PUBLISH_SDK_INVALID' }
    $dotnet=Get-Command dotnet -CommandType Application -ErrorAction Stop | Select-Object -First 1
    $hostModel=Join-Path (Split-Path $dotnet.Source -Parent) 'sdk/10.0.404/Microsoft.NET.HostModel.dll'
    $facts=Get-CiPublishBundleFacts $expected $hostModel
    $exe=Get-Item -LiteralPath $expected -Force
    $evidence=[pscustomobject][ordered]@{
        schemaVersion=1;kind='publish';testedCommit=$TestedCommit;sdkVersion=$sdk;runtimeVersion=$facts.coreRuntime
        targetFramework='net10.0-windows';architecture=$facts.architecture;selfContained=$facts.selfContained;singleFile=$facts.singleFile
        executableSize=$exe.Length;executableSha256=(Get-FileHash -LiteralPath $expected -Algorithm SHA256).Hash;result='PASS';errorCode='NONE'
    }
    Assert-PublishEvidence $evidence $TestedCommit $expected $hostModel
    New-Item -ItemType Directory -Path $CiEvidenceDirectory -ErrorAction Stop | Out-Null
    $evidence | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $CiEvidenceDirectory 'publish-verification.summary.json') -Encoding utf8
    $null=& pwsh -NoProfile -File (Join-Path $PSScriptRoot 'verify-ci-evidence.ps1') -Directory $CiEvidenceDirectory -ExpectedCommit $TestedCommit -Kind publish -ExecutablePath $expected 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'PUBLISH_EVIDENCE_VERIFICATION_FAILED' }
}
} catch {
    if ($CiEvidenceDirectory) {
        if (-not (Test-Path -LiteralPath $CiEvidenceDirectory)) {
            try {
                New-Item -ItemType Directory -Path $CiEvidenceDirectory -ErrorAction Stop | Out-Null
                $failure=[ordered]@{schemaVersion=1;kind='publish';testedCommit=$TestedCommit;sdkVersion=$null;runtimeVersion=$null;targetFramework=$null;architecture=$null;selfContained=$null;singleFile=$null;executableSize=$null;executableSha256=$null;result='FAIL';errorCode='PUBLISH_FAILED'}
                $failure | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $CiEvidenceDirectory 'publish-verification.summary.json') -Encoding utf8
            } catch { }
        }
        Write-Error 'PUBLISH_FAILED' -ErrorAction Continue
        exit 1
    }
    throw
}
