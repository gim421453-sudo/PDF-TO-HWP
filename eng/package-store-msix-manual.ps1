param(
    [string]$PublishDirectory = 'artifacts\win-x64-singlefile',
    [string]$OutputDirectory = 'artifacts\store-msix-manual'
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'store-common.ps1')
$root = Split-Path $PSScriptRoot -Parent
if ($env:OS -ne 'Windows_NT') { throw 'STORE_PACKAGING_TOOLS_MISSING: Windows required' }
$kitRoot = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10'
$makeappx = Get-ChildItem (Join-Path $kitRoot 'bin') -Filter MakeAppx.exe -Recurse -ErrorAction SilentlyContinue | Where-Object FullName -Match '\\x64\\' | Sort-Object FullName -Descending | Select-Object -First 1
if (-not $makeappx) { throw 'STORE_PACKAGING_TOOLS_MISSING: Windows SDK x64 MakeAppx.exe required' }

$project = Join-Path $root 'src\Pdf2Hwp.StorePackage'
$manifestPath = Join-Path $project 'Package.appxmanifest'
[xml]$manifest = Get-Content -Raw -LiteralPath $manifestPath
Assert-StoreVersion $manifest.Package.Identity.Version
Assert-StoreIdentity $manifest.Package.Identity.Name $manifest.Package.Identity.Publisher $manifest.Package.Properties.PublisherDisplayName
Assert-StoreVisualAssets (Join-Path $project 'Assets')
Assert-StorePrivacyAndSupport (Join-Path $root 'docs/store/PRIVACY_POLICY.md') (Join-Path $root 'docs/store/STORE_LISTING_KO.md')

$publish = if ([IO.Path]::IsPathRooted($PublishDirectory)) { $PublishDirectory } else { Join-Path $root $PublishDirectory }
$exe = Join-Path $publish 'PDF2HWP.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'EXE_PUBLISH_REQUIRED' }
$out = if ([IO.Path]::IsPathRooted($OutputDirectory)) { $OutputDirectory } else { Join-Path $root $OutputDirectory }
New-Item -ItemType Directory -Force -Path $out | Out-Null
$run = Join-Path $out ([Guid]::NewGuid().ToString('N'))
$layout = Join-Path $run 'layout'
New-Item -ItemType Directory -Force -Path $layout | Out-Null
Copy-Item -Path (Join-Path $publish '*') -Destination $layout -Recurse -Force
Copy-Item -LiteralPath $manifestPath -Destination (Join-Path $layout 'AppxManifest.xml')
New-Item -ItemType Directory -Force -Path (Join-Path $layout 'Assets') | Out-Null
Copy-Item -Path (Join-Path $project 'Assets\*.png') -Destination (Join-Path $layout 'Assets') -Force

$package = Join-Path $run 'PDF2HWP.msix'
# Keep MakeAppx's semantic validation enabled: intentionally omit /nv.
& $makeappx.FullName pack /v /h SHA256 /d $layout /p $package
if ($LASTEXITCODE -ne 0) { throw "MAKEAPPX_PACK_FAILED: $LASTEXITCODE" }
& (Join-Path $PSScriptRoot 'verify-store-package.ps1') -PackagePath $package
if ($LASTEXITCODE -ne 0) { throw 'STORE_VERIFY_FAILED' }

$uploadContents = Join-Path $run 'upload'
New-Item -ItemType Directory -Path $uploadContents | Out-Null
Copy-Item -LiteralPath $package -Destination $uploadContents
$upload = Join-Path $run 'PDF2HWP.msixupload'
[IO.Compression.ZipFile]::CreateFromDirectory($uploadContents, $upload, [IO.Compression.CompressionLevel]::Optimal, $false)
$zip = [IO.Compression.ZipFile]::OpenRead($upload)
try {
    $entries = @($zip.Entries | Where-Object { $_.FullName -match '\.msix$' })
    if ($entries.Count -ne 1) { throw 'STORE_UPLOAD_INVALID: expected exactly one .msix' }
} finally { $zip.Dispose() }
Write-Output "STORE_PACKAGE: $package"
Write-Output "STORE_UPLOAD: $upload"
Write-Output 'STORE_UPLOAD_SYMBOLS_OMITTED: Partner Center crash symbol analytics will be unavailable unless a matching .appxsym is added.'
Write-Output 'STORE_TEST_INSTALL_REQUIRES_SIGNATURE: no test certificate was created or trusted.'
