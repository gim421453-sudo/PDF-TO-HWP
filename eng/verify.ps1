param([string]$Configuration = 'Release', [string]$CiEvidenceDirectory, [string]$TestedCommit)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'verify-test-results.ps1')
if ($CiEvidenceDirectory) {
    . (Join-Path $PSScriptRoot 'ci-evidence-common.ps1')
    $actualCommit = (& git -C $root rev-parse HEAD 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $TestedCommit -cnotmatch '^[0-9a-f]{40}$' -or $actualCommit -cne $TestedCommit) { throw 'CI_TESTED_COMMIT_INVALID' }
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$out = Join-Path $root "artifacts\verification\$stamp"
New-Item -ItemType Directory -Force -Path $out | Out-Null
$env:HTTP_PROXY = $null; $env:HTTPS_PROXY = $null; $env:ALL_PROXY = $null; $env:GIT_HTTP_PROXY = $null; $env:GIT_HTTPS_PROXY = $null
$common = @('-m:1','-nr:false','-tl:off','-p:UseSharedCompilation=false','-p:NuGetAudit=false','-p:RestoreIgnoreFailedSources=true')
function Invoke-Logged([string]$name, [string[]]$arguments, [int]$timeoutSeconds = 180) {
    $stdout = Join-Path $out "$name.stdout.log"
    $stderr = Join-Path $out "$name.stderr.log"
    $process = Start-Process -FilePath 'dotnet' -ArgumentList $arguments -PassThru -NoNewWindow -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    if (-not $process.WaitForExit($timeoutSeconds * 1000)) {
        try { $process.Kill($true) } catch { }
        $process.WaitForExit()
        $code = 124
        Set-Content (Join-Path $out "$name.log") "TIMEOUT after $timeoutSeconds seconds`n$(Get-Content $stdout -Raw -ErrorAction SilentlyContinue)`n$(Get-Content $stderr -Raw -ErrorAction SilentlyContinue)"
    } else {
        $code = $process.ExitCode
        Set-Content (Join-Path $out "$name.log") "$(Get-Content $stdout -Raw -ErrorAction SilentlyContinue)`n$(Get-Content $stderr -Raw -ErrorAction SilentlyContinue)"
    }
    Set-Content (Join-Path $out "$name.exitcode.txt") $code
    return $code
}
$restore = Invoke-Logged restore (@('msbuild', "$root\PDF2HWP.sln",'-t:Restore','-v:diag',"-bl:$out\restore.binlog") + $common)
$build = if ($restore -eq 0) { Invoke-Logged build (@('msbuild', "$root\PDF2HWP.sln",'-t:Build',"-p:Configuration=$Configuration",'-v:diag',"-bl:$out\build.binlog") + $common) } else { -1 }
$targetFramework = ([xml](Get-Content (Join-Path $root 'Directory.Build.props') -Raw)).Project.PropertyGroup | Where-Object TargetFramework | Select-Object -ExpandProperty TargetFramework -First 1
if (-not $targetFramework) { throw 'TARGET_FRAMEWORK_MISSING' }
$dll = Join-Path $root "tests\Pdf2Hwp.Tests\bin\$Configuration\$targetFramework\Pdf2Hwp.Tests.dll"
$test = -1
$testResult = 'TEST_EXECUTION_BLOCKED'
if ($build -eq 0 -and (Test-Path $dll)) {
    $test = Invoke-Logged test @('vstest',$dll,'--logger:trx;LogFileName=test.trx',"--ResultsDirectory:$out")
    if ($test -eq 124) { $testResult = 'TEST_EXECUTION_TIMEOUT'; $test = 1 }
    else {
        try { $testResult = Get-TestResultStatus -TrxPath (Join-Path $out 'test.trx') }
        catch {
            $testResult = $_.Exception.Message
            if ($testResult -eq 'TESTS_NOT_EXECUTED') {
                $testLog = Get-Content (Join-Path $out 'test.log') -Raw -ErrorAction SilentlyContinue
                if ($testLog -match '0x800711C7|애플리케이션 제어 정책|Application Control policy|could not load dependent assembly') { $testResult = 'TEST_EXECUTION_BLOCKED' }
                elseif ($testLog -match 'vstest\.console.{0,100}(?:90 seconds|90초).{0,100}testhost.{0,100}(?:connect|연결하지 못)|testhost.{0,100}(?:connection timeout|연결 시간 초과)') { $testResult = 'TEST_EXECUTION_TIMEOUT' }
            }
            $test = 1
        }
    }
}
Write-Output $testResult
$summary = [ordered]@{ timestamp=(Get-Date).ToString('o'); sdk=(dotnet --version); restoreExitCode=$restore; buildExitCode=$build; testExitCode=$test; testResult=$testResult; result=if($restore -eq 0 -and $build -eq 0 -and $test -eq 0 -and $testResult -eq 'TEST_EXECUTION_VERIFIED'){'PASS'}else{'FAIL'} }
$summary | ConvertTo-Json | Set-Content (Join-Path $out 'verification-summary.json')
if ($CiEvidenceDirectory) {
    $sdk = (& dotnet --version 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $sdk -cne '10.0.404') { throw 'CI_SDK_INVALID' }
    $evidence = New-CanonicalEvidence $TestedCommit $sdk $restore $build $test $testResult (Join-Path $out 'test.trx')
    New-Item -ItemType Directory -Path $CiEvidenceDirectory -Force | Out-Null
    $evidence | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $CiEvidenceDirectory 'canonical-verification.summary.json') -Encoding utf8
    $null = Assert-CiEvidenceFile $CiEvidenceDirectory $TestedCommit
}
if ($summary.result -eq 'PASS') { exit 0 }; exit 1
