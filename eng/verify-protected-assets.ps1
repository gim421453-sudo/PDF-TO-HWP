param(
    [string]$OutputPath = 'artifacts\ci-evidence\protected-assets.sha256'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$output = if ([System.IO.Path]::IsPathRooted($OutputPath)) { $OutputPath } else { Join-Path $root $OutputPath }
$expected = @(
    [pscustomobject]@{ Path='artifacts/compatibility-tests/23-visual-fidelity-a4-portrait-3pages-e2e.hwpx'; SHA256='CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED' },
    [pscustomobject]@{ Path='artifacts/reference-hancom/hancom-minimal-reference.hwpx'; SHA256='CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D' },
    [pscustomobject]@{ Path='artifacts/hwpx-diff/20260909-020850/golden-hancom-minimal-reference.hwpx'; SHA256='CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D' }
)
$rows = [System.Collections.Generic.List[string]]::new()
foreach ($asset in $expected) {
    $path = Join-Path $root ($asset.Path -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "PROTECTED_ASSET_MISSING: $($asset.Path)" }
    $actual = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    if ($actual -ine $asset.SHA256) { throw "PROTECTED_ASSET_HASH_MISMATCH: $($asset.Path) expected=$($asset.SHA256) actual=$actual" }
    $rows.Add("$actual  $($asset.Path)")
}
$manifestPath = Join-Path $root 'docs\handoff\DIAGNOSTIC_ASSETS.csv'
$manifest = @(Import-Csv -LiteralPath $manifestPath)
if ($manifest.Count -ne 17) { throw "DIAGNOSTIC_MANIFEST_COUNT_MISMATCH: expected=17 actual=$($manifest.Count)" }
foreach ($asset in $manifest) {
    if ([System.IO.Path]::IsPathRooted($asset.Path)) { throw "DIAGNOSTIC_PATH_OUTSIDE_REPOSITORY: $($asset.Path)" }
    $path = [System.IO.Path]::GetFullPath((Join-Path $root $asset.Path))
    if (-not $path.StartsWith($root + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "DIAGNOSTIC_PATH_OUTSIDE_REPOSITORY: $($asset.Path)"
    }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "DIAGNOSTIC_ASSET_MISSING: $($asset.Path)" }
    $file = Get-Item -LiteralPath $path
    $actual = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    if ($file.Length -ne [long]$asset.Bytes -or $actual -ine $asset.SHA256) {
        throw "DIAGNOSTIC_ASSET_MISMATCH: $($asset.Path)"
    }
    $rows.Add("$actual  $($asset.Path)")
}
New-Item -ItemType Directory -Force -Path (Split-Path $output -Parent) | Out-Null
Set-Content -LiteralPath $output -Value $rows -Encoding utf8
Write-Output "PROTECTED_ASSETS_VERIFIED: protected=3 diagnostic=$($manifest.Count)"
