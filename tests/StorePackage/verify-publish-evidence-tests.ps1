$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'eng/ci-evidence-common.ps1')
. (Join-Path $root 'eng/publish-bundle-common.ps1')
$commit='0123456789abcdef0123456789abcdef01234567'
$dir=Join-Path ([IO.Path]::GetTempPath()) ('pdf2hwp-publish-fixture-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir -ErrorAction Stop|Out-Null
$count=0
function ExpectRejected([scriptblock]$action) { try { & $action } catch { $script:count++; return }; throw 'PUBLISH_TEST_EXPECTED_REJECTION' }
try {
    $exe=Join-Path $dir 'fixture.exe'
    [IO.File]::WriteAllText($exe,'synthetic executable fixture')
    $e=[ordered]@{schemaVersion=1;kind='publish';testedCommit=$commit;sdkVersion='10.0.404';runtimeVersion='10.0.15';targetFramework='net10.0-windows';architecture='win-x64';selfContained=$true;singleFile=$true;executableSize=(Get-Item -LiteralPath $exe).Length;executableSha256=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash;result='PASS';errorCode='NONE'}
    Assert-PublishEvidenceSchema ([pscustomobject]$e) $commit $exe; $count++
    $dotnet=Get-Command dotnet -CommandType Application | Select-Object -First 1
    $hostModel=Join-Path (Split-Path $dotnet.Source -Parent) 'sdk/10.0.404/Microsoft.NET.HostModel.dll'
    ExpectRejected { Assert-PublishEvidence ([pscustomobject]$e) $commit $exe $hostModel }
    $e.executableSha256='0'*64; ExpectRejected { Assert-PublishEvidenceSchema ([pscustomobject]$e) $commit $exe }
    $e.executableSha256=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash; $e.executableSize++
    ExpectRejected { Assert-PublishEvidenceSchema ([pscustomobject]$e) $commit $exe }
    $e.executableSize=(Get-Item -LiteralPath $exe).Length; $e.singleFile=$false
    ExpectRejected { Assert-PublishEvidenceSchema ([pscustomobject]$e) $commit $exe }
    $e.singleFile=$true; ExpectRejected { Assert-PublishEvidenceSchema ([pscustomobject]$e) $commit (Join-Path $dir 'missing.exe') }
    $e.selfContained=$false; ExpectRejected { Assert-PublishEvidenceSchema ([pscustomobject]$e) $commit $exe }; $e.selfContained=$true
    $e.result='FAIL';$e.errorCode='PUBLISH_FAILED';$e.sdkVersion=$null;$e.runtimeVersion=$null;$e.targetFramework=$null;$e.architecture=$null;$e.selfContained=$null;$e.singleFile=$null;$e.executableSize=$null;$e.executableSha256=$null
    Assert-PublishEvidenceSchema ([pscustomobject]$e) $commit $exe; $count++
    $e.errorCode='NONE'; ExpectRejected { Assert-PublishEvidenceSchema ([pscustomobject]$e) $commit $exe }
Write-Output "PUBLISH_EVIDENCE_SYNTHETIC_PASS: cases=$count"
} finally { Remove-Item -LiteralPath $exe -Force -ErrorAction SilentlyContinue;Remove-Item -LiteralPath $dir -Force -ErrorAction SilentlyContinue }
