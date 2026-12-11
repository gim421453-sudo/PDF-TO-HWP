$ErrorActionPreference='Stop'
$root=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'eng/ci-evidence-common.ps1')
$commit='0123456789abcdef0123456789abcdef01234567'
$e=[ordered]@{schemaVersion=1;kind='license';testedCommit=$commit;executableSha256=('A'*64);nugetSignatures='PASS';runtimeLicense='PASS';pdfiumArchive='PASS';pdfiumDll='PASS';provenance='PASS';attestation='PASS';trustedRoot='PASS';redistributionNotices='PASS';archiveSha256='88276459349B291C41F10422DAD0210F007C04D919C8FA56472B6B7C6406ADF4';dllSha256='D3D9F4B7C9DABE3363F30779C5C3C715C47332749FA590E4B4A2B8B6780CB1C4';result='PASS';errorCode='NONE'}
$count=0
function ExpectRejected([scriptblock]$action){try{& $action}catch{$script:count++;return};throw 'LICENSE_SCHEMA_EXPECTED_REJECTION'}
Assert-LicenseEvidenceSchema ([pscustomobject]$e) $commit;$count++
$e.attestation='NOT_RUN';ExpectRejected { Assert-LicenseEvidenceSchema ([pscustomobject]$e) $commit }
$e.result='FAIL';$e.errorCode='LICENSE_VERIFICATION_FAILED';Assert-LicenseEvidenceSchema ([pscustomobject]$e) $commit;$count++
$e.archiveSha256='0'*64;ExpectRejected { Assert-LicenseEvidenceSchema ([pscustomobject]$e) $commit }
$e.archiveSha256=$null;$e.dllSha256=$null;$e.trustedRoot='UNKNOWN';ExpectRejected { Assert-LicenseEvidenceSchema ([pscustomobject]$e) $commit }
$e.trustedRoot='NOT_RUN';$e['unexpected']='synthetic';ExpectRejected { Assert-LicenseEvidenceSchema ([pscustomobject]$e) $commit }
$e.Remove('unexpected')
$e.executableSha256='synthetic-secret';ExpectRejected { Assert-LicenseEvidenceSchema ([pscustomobject]$e) $commit }
$e.executableSha256=$null;$e.testedCommit='invalid';ExpectRejected { Assert-LicenseEvidenceSchema ([pscustomobject]$e) $commit }
$e.testedCommit=$commit;$e.Remove('attestation');ExpectRejected { Assert-LicenseEvidenceSchema ([pscustomobject]$e) $commit }
Write-Output "LICENSE_SCHEMA_SYNTHETIC_PASS: cases=$count; cryptographic verification not exercised"
