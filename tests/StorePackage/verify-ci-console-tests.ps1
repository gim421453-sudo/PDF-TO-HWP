$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$parent=[IO.Path]::GetFullPath((Join-Path $root 'artifacts')).TrimEnd('\')+'\'
$base=Join-Path $parent ('console-test-'+[guid]::NewGuid().ToString('N'))
if (-not ([IO.Path]::GetFullPath($base)).StartsWith($parent,[StringComparison]::OrdinalIgnoreCase)) { throw 'TEST_PATH_INVALID' }
New-Item -ItemType Directory -Path (Join-Path $base 'eng') -Force | Out-Null
$oldToken=$env:GH_TOKEN
try {
    $workflow=Get-Content -LiteralPath (Join-Path $root '.github/workflows/verify-dotnet10.yml') -Raw
    $env:GH_TOKEN='synthetic-gh-token-do-not-print'
    $fixture=@'
Write-Output 'synthetic-stdout-secret'
[Console]::Error.WriteLine('synthetic-stderr-secret')
Write-Output $env:GH_TOKEN
throw 'synthetic-exception-secret C:\Users\synthetic\private'
'@
    $count=0
    Push-Location $base
    try {
        foreach($script in @('verify.ps1','audit-nuget-vulnerabilities.ps1','publish-win-x64.ps1','verify-license-assets.ps1')) {
            Set-Content -LiteralPath (Join-Path $base "eng/$script") -Value $fixture -Encoding utf8
            $pattern='(?ms)^          (& pwsh -NoProfile -File ./eng/'+[regex]::Escape($script)+' [^\r\n]*\r?\n          if \(\$LASTEXITCODE -ne 0\) \{ throw ''[^'']+'' \}\r?\n          Write-Output ''[^'']+'')'
            $match=[regex]::Match($workflow,$pattern)
            if(-not $match.Success) { throw 'CONSOLE_WORKFLOW_CALL_MISSING' }
            $output=@(& pwsh -NoProfile -Command $match.Groups[1].Value 2>&1 | ForEach-Object { [string]$_ })
            $joined=$output -join "`n"
            if($LASTEXITCODE -eq 0 -or $joined -match 'synthetic-|C:\\Users|do-not-print') { throw 'CONSOLE_SECRET_DISCLOSURE_OR_FAILURE_LOST' }
            $count++
        }
    } finally { Pop-Location }
    Write-Output "CI_CONSOLE_SYNTHETIC_PASS: cases=$count"
} finally {
    $env:GH_TOKEN=$oldToken
    if (-not ([IO.Path]::GetFullPath($base)).StartsWith($parent,[StringComparison]::OrdinalIgnoreCase)) { throw 'TEST_CLEANUP_PATH_INVALID' }
    Remove-Item -LiteralPath $base -Recurse -Force
}
