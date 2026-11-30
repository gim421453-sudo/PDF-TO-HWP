param([string]$PackagePath)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'store-common.ps1')
if ([string]::IsNullOrWhiteSpace($PackagePath) -or -not (Test-Path -LiteralPath $PackagePath -PathType Leaf)) { throw 'STORE_PACKAGE_NOT_BUILT' }
if ([IO.Path]::GetExtension($PackagePath) -ine '.msix') { throw 'STORE_PACKAGE_FORMAT_UNSUPPORTED: only a single .msix is supported' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $PackagePath).Path)
try {
    $names = @($zip.Entries | ForEach-Object { $_.FullName.Replace('\','/') })
    function RequireEntry([string]$name) { if ($names -inotcontains $name) { throw "STORE_PACKAGE_ENTRY_MISSING: $name" } }
    RequireEntry 'AppxManifest.xml'
    $entry = $zip.Entries | Where-Object { $_.FullName -ieq 'AppxManifest.xml' } | Select-Object -First 1
    $reader = [IO.StreamReader]::new($entry.Open())
    try { [xml]$m = $reader.ReadToEnd() } finally { $reader.Dispose() }
    $ns = [Xml.XmlNamespaceManager]::new($m.NameTable)
    $ns.AddNamespace('f','http://schemas.microsoft.com/appx/manifest/foundation/windows10')
    $ns.AddNamespace('u','http://schemas.microsoft.com/appx/manifest/uap/windows10')
    $identity = $m.SelectSingleNode('/f:Package/f:Identity',$ns)
    $props = $m.SelectSingleNode('/f:Package/f:Properties',$ns)
    $app = $m.SelectSingleNode('/f:Package/f:Applications/f:Application',$ns)
    if (-not $identity -or -not $props -or -not $app) { throw 'STORE_MANIFEST_INVALID' }
    Assert-StoreVersion ($identity.GetAttribute('Version'))
    Assert-StoreIdentity ($identity.GetAttribute('Name')) ($identity.GetAttribute('Publisher')) ($props.SelectSingleNode('f:PublisherDisplayName',$ns).InnerText)
    if ($identity.GetAttribute('ProcessorArchitecture') -ine 'x64') { throw 'STORE_ARCHITECTURE_INVALID' }
    $exe = $app.GetAttribute('Executable').Replace('\','/')
    if ([IO.Path]::GetFileName($exe) -ine 'PDF2HWP.exe') { throw 'STORE_EXECUTABLE_INVALID' }
    RequireEntry $exe
    $visual = $app.SelectSingleNode('u:VisualElements',$ns)
    if (-not $visual) { throw 'STORE_VISUALS_MISSING' }
    foreach ($ref in @($props.SelectSingleNode('f:Logo',$ns).InnerText, $visual.GetAttribute('Square44x44Logo'), $visual.GetAttribute('Square150x150Logo'))) {
        if ([string]::IsNullOrWhiteSpace($ref) -or $ref -match '(^|[/\\])\.\.([/\\]|$)') { throw 'STORE_VISUALS_INVALID' }
        RequireEntry ($ref.Replace('\','/'))
        if ($ref -match '(?i)placeholder|development') { throw 'STORE_VISUAL_ASSETS_REQUIRED' }
    }
    RequireEntry 'THIRD_PARTY_NOTICES.md'
    [xml]$buildProps = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..\Directory.Build.props')
    $runtimeVersion = $buildProps.SelectSingleNode("/Project/PropertyGroup[contains(@Condition, 'RuntimeIdentifier')]/RuntimeFrameworkVersion").InnerText
    if (-not $runtimeVersion) { throw 'AUDITED_RUNTIME_VERSION_MISSING' }
    foreach ($file in @(
        'licenses/third-party/PDFium/152.0.7961/LICENSE',
        'licenses/third-party/PDFium/152.0.7961/licenses/abseil.txt',
        'licenses/third-party/PDFium/152.0.7961/licenses/pdfium.txt',
        'licenses/third-party/SkiaSharp/4.150.1/THIRD-PARTY-NOTICES.txt',
        "licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/$runtimeVersion/LICENSE.TXT",
        "licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/$runtimeVersion/THIRD-PARTY-NOTICES.TXT",
        "licenses/third-party/Microsoft.WindowsDesktop.App.Runtime.win-x64/$runtimeVersion/LICENSE"
    )) { RequireEntry $file }
    $bad = @($names | Where-Object { $_ -match '(?i)(^|/)(artifacts|diagnostic|fixtures?|tests?|\.git)(/|$)|\.pdb$|(^|/)\.env($|\.)|\.(pfx|p12|pem|key)$|(^|/)(credentials|secrets?)(\.|/|$)|\.hwpx$' })
    if ($bad.Count) { throw "STORE_PROHIBITED_FILES: $($bad -join ', ')" }
    Write-Output 'STORE_PACKAGE_VERIFIED'
    if (-not (Get-Command appcert.exe -ErrorAction SilentlyContinue)) { Write-Output 'WACK_NOT_RUN' } else { Write-Output 'WACK_AVAILABLE_NOT_RUN' }
} finally { $zip.Dispose() }
