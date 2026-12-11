$ErrorActionPreference = 'Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$workflow=Get-Content -LiteralPath (Join-Path $root '.github/workflows/verify-dotnet10.yml') -Raw
$dispatch=Get-Content -LiteralPath (Join-Path $root '.github/workflows/windows-store-verification.yml') -Raw
$count=0
function Check([bool]$condition) { if (-not $condition) { throw "WORKFLOW_SECURITY_POLICY_FAILED: case=$($script:count + 1)" }; $script:count++ }
Check ($dispatch -match '(?m)^  workflow_dispatch:' -and $dispatch -notmatch '(?m)^  (push|pull_request|schedule):')
Check ($dispatch -match 'feat/store-msix' -and $workflow -match "CI_TARGET_REF -cne 'feat/store-msix'")
Check (@([regex]::Matches($workflow,'runs-on: windows-2025')).Count -eq 4)
Check ($workflow -match '(?m)^  contents: read\r?$' -and $dispatch -match '(?m)^  contents: read\r?$')
Check (@([regex]::Matches($workflow,'ref: \$\{\{ needs\.resolve-target\.outputs\.tested_commit \}\}')).Count -eq 3)
Check (@([regex]::Matches($workflow,'(?m)^\s+uses: actions/(checkout|setup-dotnet|upload-artifact)@[0-9a-f]{40}')).Count -eq 11)
Check ($workflow -notmatch '(?i)continue-on-error|dotnet --info|\.trx|\.log|nuget-vulnerability-report|\.exe\s*$' -and $workflow -notmatch '(?m)^\s+if:.*always\(')
Check (@([regex]::Matches($workflow,'retention-days: 7')).Count -eq 4)
foreach ($kind in @('canonical','nuget','publish','license')) {
    $condition="steps.${kind}_gate.outcome == 'success' && steps.${kind}_gate.conclusion == 'success' && steps.${kind}_gate.outputs.approved == 'true'"
    Check ($workflow.Contains($condition))
    Check ($workflow.Contains("path: artifacts/ci-public/$kind/$kind-verification.summary.json"))
    Check ($workflow.Contains("invoke-ci-evidence-gate.ps1 -Kind $kind *> `$null"))
}
foreach ($script in @('verify.ps1','audit-nuget-vulnerabilities.ps1','publish-win-x64.ps1','verify-license-assets.ps1')) {
    $matches=@($workflow -split "`n" | Where-Object { $_.Contains("& pwsh -NoProfile -File ./eng/$script ") -and $_.Contains('*> $null') })
    Check ($matches.Count -eq 1)
}
Check (@([regex]::Matches($workflow,'(?m)^\s+GH_TOKEN:')).Count -eq 2)
foreach ($case in @(
    @{outcome='failure';conclusion='failure';approved='true'},
    @{outcome='skipped';conclusion='skipped';approved='true'},
    @{outcome='cancelled';conclusion='cancelled';approved='true'},
    @{outcome='success';conclusion='success';approved=''}
)) {
    Check (-not ($case.outcome -ceq 'success' -and $case.conclusion -ceq 'success' -and $case.approved -ceq 'true'))
}
Write-Output "WORKFLOW_SECURITY_POLICY_PASS: cases=$count"
