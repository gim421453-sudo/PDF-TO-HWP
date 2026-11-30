$ErrorActionPreference = 'Stop'
function Assert-StoreVersion([string]$value) {
    if ($value -notmatch '^([0-9]+)\.([0-9]+)\.([0-9]+)\.([0-9]+)$') { throw 'STORE_VERSION_INVALID' }
    $parts = $value.Split('.') | ForEach-Object { [uint64]::Parse($_) }
    if ($parts[0] -eq 0 -or $parts[3] -ne 0 -or @($parts | Where-Object { $_ -gt 65535 }).Count) { throw 'STORE_VERSION_INVALID' }
}
function Assert-StoreIdentity([string]$name, [string]$publisher, [string]$display) {
    foreach ($value in @($name,$publisher,$display)) { if ([string]::IsNullOrWhiteSpace($value) -or $value -match '(?i)placeholder|todo|replace') { throw 'STORE_IDENTITY_REQUIRED' } }
}
function Assert-StoreAssets([string]$root) {
    foreach ($name in @('StoreLogo.png','Square44x44Logo.png','Square150x150Logo.png')) {
        if (-not (Test-Path -LiteralPath (Join-Path $root $name) -PathType Leaf)) { throw "STORE_VISUAL_ASSETS_REQUIRED: $name" }
    }
}

function Assert-StorePrivacyAndSupport([string]$policyPath, [string]$listingPath) {
    if (-not (Test-Path $policyPath) -or (Get-Content -Raw $policyPath) -notmatch 'https://') { throw 'PRIVACY_POLICY_URL_REQUIRED' }
    if (-not (Test-Path $listingPath) -or (Get-Content -Raw $listingPath) -match '\[.{1,60}(지원|Support).{0,30}(입력|필요)|contact.{0,20}(required|placeholder)') { throw 'SUPPORT_CONTACT_REQUIRED' }
}
function Assert-StoreVisualAssets([string]$root) {
    Assert-StoreAssets $root
    foreach ($name in @('StoreLogo.png','Square44x44Logo.png','Square150x150Logo.png')) {
        $bytes=[IO.File]::ReadAllBytes((Join-Path $root $name))
        if ($bytes.Length -lt 24 -or $bytes[0] -ne 137 -or [Text.Encoding]::ASCII.GetString($bytes,1,3) -ne 'PNG' -or [Text.Encoding]::ASCII.GetString($bytes,12,4) -ne 'IHDR') { throw 'STORE_VISUAL_ASSETS_REQUIRED: invalid PNG' }
    }
}
