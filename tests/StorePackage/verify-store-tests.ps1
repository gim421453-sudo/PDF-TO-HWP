$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'eng/store-common.ps1')
function ExpectFailure([scriptblock]$action, [string]$token) {
    try { & $action } catch { if ($_.Exception.Message -like "*$token*") { return }; throw }
    throw "Expected failure: $token"
}
Assert-StoreVersion '1.0.0.0'
foreach ($v in @('0.1.0.0','1.0.0.1','1.0.0','1.65536.0.0')) { ExpectFailure { Assert-StoreVersion $v } 'STORE_VERSION_INVALID' }
ExpectFailure { Assert-StoreIdentity 'PLACEHOLDER.PDF2HWP' 'CN=PLACEHOLDER' 'PLACEHOLDER' } 'STORE_IDENTITY_REQUIRED'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$dir = Join-Path ([IO.Path]::GetTempPath()) ('pdf2hwp-store-selftest-' + [guid]::NewGuid().ToString('N'))
if (Test-Path -LiteralPath $dir) { throw 'STORE_SELF_TEST_TEMP_COLLISION' }
$cleanupRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
if (-not ([IO.Path]::GetFullPath($dir)).StartsWith($cleanupRoot,[StringComparison]::OrdinalIgnoreCase)) { throw 'STORE_SELF_TEST_TEMP_PATH_INVALID' }
New-Item -ItemType Directory -Path $dir -ErrorAction Stop | Out-Null
try {
ExpectFailure { Assert-StoreAssets $dir } 'STORE_VISUAL_ASSETS_REQUIRED'
$manifest = (Get-Content -Raw (Join-Path $root 'src/Pdf2Hwp.StorePackage/Package.appxmanifest')).Replace('PLACEHOLDER.PDF2HWP','Example.TestApp').Replace('CN=PLACEHOLDER','CN=TestOnly').Replace('<PublisherDisplayName>PLACEHOLDER','<PublisherDisplayName>TestOnly')
[xml]$buildProps = Get-Content -Raw -LiteralPath (Join-Path $root 'Directory.Build.props')
$runtimeVersion = $buildProps.SelectSingleNode("/Project/PropertyGroup[contains(@Condition, 'RuntimeIdentifier')]/RuntimeFrameworkVersion").InnerText
if (-not $runtimeVersion) { throw 'AUDITED_RUNTIME_VERSION_MISSING' }
$required = @(
    'PDF2HWP.exe','Assets/StoreLogo.png','Assets/Square44x44Logo.png','Assets/Square150x150Logo.png','THIRD_PARTY_NOTICES.md',
    'licenses/third-party/PDFium/152.0.7961/LICENSE',
    'licenses/third-party/PDFium/152.0.7961/licenses/abseil.txt',
    'licenses/third-party/PDFium/152.0.7961/licenses/pdfium.txt',
    'licenses/third-party/SkiaSharp/4.150.1/THIRD-PARTY-NOTICES.txt',
    "licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/$runtimeVersion/LICENSE.TXT",
    "licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/$runtimeVersion/THIRD-PARTY-NOTICES.TXT",
    "licenses/third-party/Microsoft.WindowsDesktop.App.Runtime.win-x64/$runtimeVersion/LICENSE"
)
function NewFixture([string]$name, [string]$variant) {
    $path = Join-Path $dir $name
    $zip = [IO.Compression.ZipFile]::Open($path,[IO.Compression.ZipArchiveMode]::Create)
    try {
        $items = @('AppxManifest.xml') + $required
        if ($variant -eq 'prohibited') { $items += 'artifacts/diagnostic/test.hwpx' }
        foreach ($item in $items) {
            if ($variant -eq 'missing' -and $item -eq 'THIRD_PARTY_NOTICES.md') { continue }
            $stream = [IO.StreamWriter]::new($zip.CreateEntry($item).Open())
            try { $stream.Write($(if ($item -eq 'AppxManifest.xml') { $manifest } else { 'fixture only' })) } finally { $stream.Dispose() }
        }
    } finally { $zip.Dispose() }
    return $path
}
$verify = Join-Path $root 'eng/verify-store-package.ps1'
$null = & $verify -PackagePath (NewFixture 'valid.msix' 'valid')
ExpectFailure { & $verify -PackagePath (NewFixture 'prohibited.msix' 'prohibited') } 'STORE_PROHIBITED_FILES'
ExpectFailure { & $verify -PackagePath (NewFixture 'missing.msix' 'missing') } 'STORE_PACKAGE_ENTRY_MISSING'
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output 'STORE_VERIFIER_SELF_TEST_PASS: synthetic fixtures only; no actual package validated'
