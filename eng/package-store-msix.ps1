param([string]$OutputDirectory = 'artifacts\store-msix')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'store-common.ps1')
$root = Split-Path $PSScriptRoot -Parent
if ($env:OS -ne 'Windows_NT') { throw 'STORE_PACKAGING_TOOLS_MISSING: Windows required' }
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (-not (Test-Path -LiteralPath $vswhere)) { throw 'STORE_PACKAGING_TOOLS_MISSING: Visual Studio Installer vswhere missing' }
$installations = @(& $vswhere -all -products '*' -format json | ConvertFrom-Json)
$vs = $installations | Where-Object { $_.installationPath } | Select-Object -First 1
if (-not $vs) { throw 'STORE_PACKAGING_TOOLS_MISSING: Visual Studio installation missing' }
$msbuild = Join-Path $vs.installationPath 'MSBuild\Current\Bin\MSBuild.exe'
$bridge = Join-Path $vs.installationPath 'MSBuild\Microsoft\DesktopBridge\Microsoft.DesktopBridge.targets'
if (-not (Test-Path $msbuild) -or -not (Test-Path $bridge)) { throw 'STORE_PACKAGING_TOOLS_MISSING: install Visual Studio workload component "Windows Application Packaging Project" (DesktopBridge/MSIX Packaging Tools)' }
$kitRoot = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10'
$makeappx = Get-ChildItem (Join-Path $kitRoot 'bin') -Filter MakeAppx.exe -Recurse -ErrorAction SilentlyContinue | Where-Object FullName -Match '\\x64\\' | Select-Object -First 1
$signtool = Get-ChildItem (Join-Path $kitRoot 'bin') -Filter SignTool.exe -Recurse -ErrorAction SilentlyContinue | Where-Object FullName -Match '\\x64\\' | Select-Object -First 1
$wack = Join-Path $kitRoot 'App Certification Kit\appcert.exe'
if (-not $makeappx -or -not $signtool -or -not (Test-Path $wack)) { throw 'STORE_PACKAGING_TOOLS_MISSING: Windows 10/11 SDK MSIX tools (MakeAppx, SignTool) and Windows App Certification Kit required' }
$project = Join-Path $root 'src\Pdf2Hwp.StorePackage'
[xml]$buildProps = Get-Content -Raw -LiteralPath (Join-Path $root 'Directory.Build.props')
$runtimeVersion = $buildProps.SelectSingleNode("/Project/PropertyGroup[contains(@Condition, 'RuntimeIdentifier')]/RuntimeFrameworkVersion").InnerText
if (-not $runtimeVersion) { throw 'AUDITED_RUNTIME_VERSION_MISSING' }
[xml]$manifest = Get-Content -Raw -LiteralPath (Join-Path $project 'Package.appxmanifest')
Assert-StoreVersion $manifest.Package.Identity.Version
Assert-StoreIdentity $manifest.Package.Identity.Name $manifest.Package.Identity.Publisher $manifest.Package.Properties.PublisherDisplayName
Assert-StoreVisualAssets (Join-Path $project 'Assets')
Assert-StorePrivacyAndSupport (Join-Path $root 'docs/store/PRIVACY_POLICY.md') (Join-Path $root 'docs/store/STORE_LISTING_KO.md')
$out = if ([IO.Path]::IsPathRooted($OutputDirectory)) { $OutputDirectory } else { Join-Path $root $OutputDirectory }
New-Item -ItemType Directory -Force -Path $out | Out-Null
# Dedicated output directory per invocation: do not reuse an old package as evidence.
$run = Join-Path $out ([Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $run | Out-Null
& $msbuild (Join-Path $project 'Pdf2Hwp.StorePackage.wapproj') /restore /m:1 /p:Configuration=Release /p:Platform=x64 /p:RuntimeIdentifier=win-x64 "/p:RuntimeFrameworkVersion=$runtimeVersion" /p:AppxBundle=Never /p:AppxPackageSigningEnabled=false /p:UapAppxPackageBuildMode=StoreUpload "/p:AppxPackageDir=$run\"
if ($LASTEXITCODE -ne 0) { throw "STORE_BUILD_FAILED: $LASTEXITCODE" }
$packages = @(Get-ChildItem -LiteralPath $run -Recurse -File -Filter '*.msix')
if ($packages.Count -ne 1) { throw "STORE_PACKAGE_NOT_BUILT: expected one .msix, got $($packages.Count); inspect build output (including any .msixupload)" }
& (Join-Path $PSScriptRoot 'verify-store-package.ps1') -PackagePath $packages[0].FullName
if ($LASTEXITCODE -ne 0) { throw 'STORE_VERIFY_FAILED' }
Write-Output "STORE_PACKAGE: $($packages[0].FullName)"
