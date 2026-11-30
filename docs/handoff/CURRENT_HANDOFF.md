# Current Project Handoff

## 최신 세션 — Microsoft Store 배포 준비 Phase 2F (2026-12-01)

- 목표: PR #1의 CI 실행 전 리뷰 문제를 수정했다. 시작 branch `feat/store-msix`, 시작 HEAD `60cb16f8f35d43a75e2acb4c6cdc325c30b2e4f9`; 구현 commit `4ee808f4f06a7c92d82aa7374c6c8755dfdcdd14` (`ci: align Windows Store review safeguards`)를 feature remote에 일반 push했다. 이 핸드오프 갱신 commit은 해당 구현 commit 뒤에 이어진다.
- P1-01: reusable workflow의 resolver가 checkout 전에 `feat/store-msix`만 허용하고 branch를 한 번 checkout한다. `git rev-parse HEAD`가 정확히 40자리 SHA인지 검사해 job output으로 전달한다. `canonical-verification`, `publish-license-verification`, `nuget-security-audit`는 모두 같은 immutable SHA를 checkout하고 실제 HEAD를 비교한 뒤 각 결과에 `TESTED_COMMIT`을 기록한다. 각각 `fetch-depth: 2`로 대상 commit과 부모의 whitespace를 검사한다.
- P1-02: `GH_TOKEN: ${{ github.token }}`은 PDFium attestation/license 검증 step에만 제공한다. workflow 권한은 `contents: read`, checkout credential persistence는 비활성이다. token을 출력/산출물에 넣지 않으며 PAT나 secret을 추가하지 않았다. Sigstore trusted-root 검증은 그대로 둔다.
- P1-03: 감사 프로젝트를 솔루션의 네 `.csproj` 경로와 각 TFM으로 식별해 direct/transitive NuGet 인벤토리 및 취약점 조회를 수행하도록 바꿨다. DesktopBridge `.wapproj`는 PackageReference 그래프가 없어 제외하고 이유를 결과에 기록하며 참조된 앱 프로젝트는 따로 감사한다. 앱 인벤토리에서 PDFium, PDFtoImage, PdfPig, SkiaSharp, SkiaSharp.NativeAssets.Win32를 확인한다. 실험에서 `net10.0-windows/win-x64` RID selector는 exit 0에도 JSON `problems`를 반환해 제거했다. self-contained Core 및 WindowsDesktop runtime 버전은 Microsoft release metadata에서 최신 release와 win-x64 runtime 자산을 대조하고, 게시/서명/라이선스는 독립 publish/license job이 검사한다. 이는 runtime pack의 NuGet advisory feed 조회를 의미하지 않는다. live feed/runtime 감사는 아직 실행하지 않았으므로 상태 `SECURITY_AUDIT_NOT_VERIFIED`를 유지한다.
- P2-01: `global.json`과 workflow SDK를 `10.0.404`로 고정하고 `rollForward: disable`로 정합화했다. SDK 11 자동 선택은 허용하지 않는다. 배포 runtime pin `10.0.15`는 바꾸지 않았다.
- 문서: `CHANGELOG.md`, `docs/deployment/WINDOWS_CI.md`, `docs/deployment/MICROSOFT_STORE.md`에 새 SHA 계약, SDK 정책, 감사 범위와 runtime 제한을 기록했다. 새 NuGet 합성 회귀 스크립트는 누락/오류 JSON, 일부 프로젝트·framework 누락, `problems` 누락/빈/오류, feed 명령 실패, 취약점 탐지, 필수 앱 패키지, runtime metadata를 검사한다.
- 로컬 검증 PASS: PyYAML 6.0.3 YAML parse 및 정책 검사, PowerShell 7.6.9 parse, TRX self-test, Store verifier synthetic self-test, NuGet audit synthetic self-test, 보호 hash 검사, `git diff --check`. 보호 자료: sample #23 `CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED`; Golden `CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D`; diagnostic manifest 17개 모두 통과.
- CI 등록 branch `ci/register-windows-store-verification`의 수정 commit `ceaef5e1d78baf141f1a47c6fde161e3800c3d50` (`ci: verify Windows jobs against one target SHA`)를 일반 push했다. feature HEAD는 `4ee808f4f06a7c92d82aa7374c6c8755dfdcdd14`, CI 등록 branch HEAD는 `ceaef5e1d78baf141f1a47c6fde161e3800c3d50`이며 두 local branch가 각각 origin과 일치한다. 두 workflow의 blob SHA도 branch 간 일치: dispatcher `b11b49933cb46cd2393dddd277c4187f1de11a3d`, reusable `c88f180eecea06fe379f3c196adf00c1519e42a6`.
- PR #1은 [기존 Draft PR](https://github.com/gim421453-sudo/PDF-TO-HWP/pull/1), base `main` SHA `c462f0a22777630034f7cb3c615c47fad8ee1bc8`, head `ci/register-windows-store-verification` SHA `ceaef5e1d78baf141f1a47c6fde161e3800c3d50`, open/draft/미병합이다. GitHub API에서 base 대비 changed_files 2개가 `.github/workflows/verify-dotnet10.yml`, `.github/workflows/windows-store-verification.yml`뿐임을 확인하고 PR 설명을 최신 검사 흐름으로 갱신했다. mergeable state는 `clean`으로 조회됐다.
- `main` 원격 SHA `c462f0a22777630034f7cb3c615c47fad8ee1bc8`는 수정 전 그대로였으며, 직접 push/merge하지 않는다. GitHub Actions 및 실제 취약점 feed 감사는 실행하지 않았다. `WINDOWS_CI_VERIFIED`를 선언하지 않는다.
- 기존 미해결 상태 유지: 이전 canonical 실행은 Restore/Release Build 통과 후 testhost timeout 및 0 tests (`TEST_EXECUTION_TIMEOUT`); 실제 NuGet 취약점 feed 및 Sigstore 검증은 완료되지 않음 (`SECURITY_AUDIT_NOT_VERIFIED`, `LICENSE_PROVENANCE_NOT_VERIFIED`); 실제 Store package/WACK는 실행 안 됨 (`STORE_PACKAGE_NOT_BUILT`, `WACK_NOT_RUN`); Hancom 수동 3페이지 검증 필수 (`HANCOM_3PAGE_MANUAL_REQUIRED`).
- 다음 작업: PR #1 설명 및 파일 범위를 확인하고 사용자의 review/merge 승인 대기. 사용자가 명시 지시하기 전 merge 또는 Actions 실행은 하지 않는다. 이후 Windows CI를 실행해 세 job의 동일 `TESTED_COMMIT`, 실제 122+ tests, runtime/package/license gates 결과를 확인한다.
- 교차 기기 준비도 `READY_WITH_WARNINGS`: 구현 및 handoff/배포 문서를 원격 feature branch에 반영하고 CI 등록 branch를 원격에 반영했으나, workflow-only PR은 draft이며 CI, live feed, publish/license provenance와 수동 Store/Hancom 검증이 남았다.

Last updated: 2026-12-01 (Asia/Seoul)
Status: CI_REVIEW_FIXES_READY / CI_NOT_RUN / READY_WITH_WARNINGS / TEST_EXECUTION_TIMEOUT / SECURITY_AUDIT_NOT_VERIFIED / LICENSE_PROVENANCE_NOT_VERIFIED / STORE_PACKAGE_NOT_BUILT / WACK_NOT_RUN / HANCOM_3PAGE_MANUAL_REQUIRED

## 최신 세션 — Microsoft Store 배포 준비 Phase 2D (Windows CI 독립 검증) (2026-11-30)

- 목표: Phase 1~2C 변경을 보존하며 Windows GitHub Actions 수동 검증을 준비한다. Windows/App Control/Smart App Control/registry/Hancom 설정을 변경하지 않았고, workflow 실행·push·PR·merge·commit·git add도 하지 않았다. 브랜치 `feat/store-msix`, 시작/현재 HEAD `c462f0a22777630034f7cb3c615c47fad8ee1bc8`.
- 원격 확인: GitHub repo metadata에서 저장소 `gim421453-sudo/PDF-TO-HWP`는 public, default branch `main`, 원격 main HEAD `c462f0a22777630034f7cb3c615c47fad8ee1bc8`. GitHub branch 검색에서 `feat/store-msix` 없음. default branch의 `.github/workflows` 조회가 404라 현재 등록된 workflow가 없다. Actions 활성 설정/사용량 endpoint는 연결 인터페이스로 조회할 수 없어 Actions 활성 여부와 실제 사용량은 `NOT VERIFIED`. Git fetch/pull은 하지 않았다.
- SDK/runtime: 현재 `dotnet --version`은 `10.0.404`; `global.json`의 `10.0.403` + `latestPatch`가 선택한 값이다. Release win-x64 앱의 Core/Desktop runtime은 별도 pin `10.0.15`. SDK patch/runtime patch를 혼동하지 않는다. 기존 `DOTNET_10_SDK_UPDATE_REQUIRED`는 현재 기기에 SDK 10.0.404가 확인되어 해소됨.
- Workflow: `.github/workflows/windows-store-verification.yml`은 `workflow_dispatch`만 제공하고 `.github/workflows/verify-dotnet10.yml` reusable workflow를 호출한다. 세 독립 job은 (1) protected hash/state + canonical restore/build/TRX/tests, (2) EXE publish/license/NuGet signature/PDFium provenance, (3) 직접·전이 NuGet vulnerability audit(RID `win-x64` runtime 포함)이다. GitHub Actions refs는 official tag SHA로 고정: checkout v4.2.2 `11bd71901bbe5b1630ceea73d27597364c9af683`, setup-dotnet v4.3.1 `67a3573c9a986a3f9c594539f4ab511d57bb3ce9`, upload-artifact v4.6.2 `ea165f8d65b6e75b540449e92b4886f43607fa02`. `permissions: contents: read`; 저장 secrets, Store credentials, certificate 없음. 공식 Windows 2025 image에 GitHub CLI가 포함됨. Runner `windows-2025`, job timeout 20/30분. 실패 시 업로드만 `if: always()`이며 필수 검사에는 `continue-on-error` 없음.
- 산출물: artifacts allowlist는 toolchain/테스트 commit/protected hash manifest, verification summary/TRX/text logs/exit codes, license 검사 logs, NuGet vulnerability JSON/summary만 7일 보존한다. EXE/publish 폴더, `.nupkg`/NuGet cache, 사용자 데이터, PDF/HWPX, 진단 문서, protected sample/Golden, workspace 전체를 업로드하지 않는다. `.gitignore`에는 `artifacts/ci-evidence/`, `ci-publish/`, `store-phase2b/c/d-publish/`만 추가해 생성물을 계속 제외한다. 기존 산출물을 삭제하지 않았다.
- 보호 상태 사전·최종 검사: 샘플 #23 SHA-256 `CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED`; Golden `artifacts/reference-hancom/hancom-minimal-reference.hwpx`와 `artifacts/hwpx-diff/20260909-020850/golden-hancom-minimal-reference.hwpx` SHA-256 `CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D`. `eng/verify-protected-assets.ps1`: 보호 파일 3개 및 diagnostic manifest 17개 `PROTECTED_ASSETS_VERIFIED`, hash/길이 mismatch 0. 보호 자료는 읽기/hash만 했다.
- 로컬 검증 PASS: workflow 두 파일 PyYAML parse + trigger/permissions/job/runner/action SHA/timeout/retention/artifact policy 검사; PowerShell 12개 parse; TRX self-test; Store verifier synthetic self-test; protected assets; `git diff --check`. synthetic tests는 실제 패키지를 검증하지 않는다.
- canonical 결과: `artifacts/verification/20261130-114208/verification-summary.json`: SDK 10.0.404, Restore 0, Release Build 0, Test exit 1, 결과 `FAIL`; summary의 원시 `testResult`는 `TESTS_NOT_EXECUTED`. `test.log`는 testhost에 90초 연결 실패 후 중단, TRX 실행 0을 보여 현재 실행은 `TEST_EXECUTION_TIMEOUT`/회귀 미검증으로 해석한다. 이 실행 로그에는 App Control 원인 코드가 없어 이번 차단을 정책 탓으로 단정하지 않는다. 앞선 Phase 2C의 App Control `0x800711C7` 이력은 별도로 유지한다. `eng/verify.ps1`의 타임아웃 분류를 보완했고 현재 로그와 새 정규식 일치 확인. `DOTNET10_MIGRATION_VERIFIED` 선언 금지.
- publish/runtime: `eng/publish-win-x64.ps1 -OutputDirectory artifacts/store-phase2d-publish` 성공. EXE 165,915,118 bytes. 생성된 runtimeconfig에서 `Microsoft.NETCore.App` 및 `Microsoft.WindowsDesktop.App` 모두 10.0.15. 최신 license verifier는 PDFium component 원문 및 publish bundle canonical hash 대조와 NuGet signature 조회까지 진행했으나, `gh attestation verify`가 `no valid Sigstore verifiers could be initialized`로 실패. NuGet signature log에도 revocation endpoint 접근 경고가 있다. 따라서 Phase2D의 전체 `LICENSE_ASSETS_VERIFIED`는 FAIL/NOT VERIFIED이며 Phase2C 과거 통과를 이번 환경의 재현 성공으로 취급하지 않는다.
- 보안 감사: `eng/audit-nuget-vulnerabilities.ps1`는 Microsoft 권장 `dotnet package list --vulnerable --include-transitive --format json` 절차를 solution 및 `net10.0-windows\win-x64` target에 적용한다. restore prerequisite와 lookup은 별도 audit job이며 runtime은 중앙 props에서 읽는다. 로컬에서 결과 feed `https://api.nuget.org/v3/index.json` DNS lookup 실패로 `SECURITY_AUDIT_NOT_VERIFIED` (exit 1). 취약점 0건/무취약으로 보고하지 않는다. `.NET restore`에서 observed NU1900 source failure가 확인되어 일반 `verify/publish`의 기존 `NuGetAudit=false`를 보완하는 독립 online audit를 유지한다.
- .NET 10 정적 호환성 검토: WPF/XAML, PDFium/SkiaSharp/PdfPig/PDFtoImage, P/Invoke, LocalAppData, temp/cache, cancellation, output atomic move, crop/rotation, HWPX background generation을 `src`/프로젝트 설정에서 점검. 커스텀 PDFium/SkiaSharp P/Invoke loader는 없고 third-party renderer/package가 사용되며, 확인된 Win32 P/Invoke는 미리보기 파일 metadata용 `GetFileInformationByHandleEx`. WPF 설정·최근 항목·기록·preview cache는 사용자 LocalAppData를, conversion/preview는 `%TEMP%\PDF2HWP` 계열을 사용한다. 취소 token과 임시 산출 후 `File.Move` atomic publish 경로 및 crop/rotation 코드는 존재하며 compile은 됐지만 관련 tests가 실행되지 않아 동작 PASS 아님. .NET 10 single-file native-loading 변경은 PDFium/SkiaSharp 실제 렌더링에서 확인 필요. UI smoke를 실행하지 않아 개인 설정/cache에 접근하지 않았다.
- 원격/비용/등록: GitHub 공식 runner 자료상 `windows-2025`는 표준 x64 runner이며 public repo의 표준 hosted compute는 무료. 계정 Actions usage/quota, artifact-storage 총량과 Actions enablement는 접근할 수 없어 `CI_BUDGET_UNVERIFIED` 유지. `workflow_dispatch`를 수동 실행하려면 workflow 파일이 기본 브랜치에 있어야 함. 제품 변경을 main으로 합치지 않기 위해 `.github/workflows/windows-store-verification.yml` + reusable 구현 파일만 대상으로 하는 CI-only draft PR/등록 방식을 문서화했다. 실제 등록 PR은 생성하지 않았다.
- Store 상태: `STORE_PACKAGE_NOT_BUILT`; MakeAppx/MSIX/WAP 빌드와 설치는 수행 안 함, `WACK_NOT_RUN`, `HANCOM_3PAGE_MANUAL_REQUIRED` 유지. 정식 Partner Center identity/assets/Privacy URL/support contact 누락 상태 유지.
- 변경 파일: `.github/workflows/{windows-store-verification.yml,verify-dotnet10.yml}`, `eng/{audit-nuget-vulnerabilities.ps1,verify-protected-assets.ps1,verify.ps1}`, `.gitignore`, `docs/deployment/{WINDOWS_CI.md,DEPLOYMENT.md,MICROSOFT_STORE.md}`, `docs/store/STORE_RELEASE_CHECKLIST.md`, `CHANGELOG.md`, 본 handoff. 기존 Phase1~2C 작업도 미커밋으로 유지. 생성 publish 산출물은 ignore됨. `AGENTS.md` 및 `docs/recovery/` 변경 없음. `git-rollback.cmd` 없음.
- 권장 commit 분리(실제 commit 안 함): (1) Store manifest/WAP/MakeAppx/verifier/self-tests/docs 기반, (2) test/TRX fail-closed verifier, (3) .NET10 TFM/runtime/license provenance, (4) Windows CI, NuGet security audit/protected hash checks와 CI docs. 의존성이 높은 runtime props/license verifier와 migration은 한 단위로 유지하고, workflow는 앞 단계 스크립트들이 같은 branch에 있는 뒤 적용한다.
- 현재 정확한 다음 작업: 사용자 검토 후 feature 변경을 사용자가 Git에 반영해 원격 `feat/store-msix`를 만든다. 별도 등록 branch에서 위 두 workflow 파일만 포함한 draft PR을 검토/merge해 기본 브랜치에 dispatcher를 등록한다. 그 후 Actions UI에서 **Windows Store verification**을 선택하고 branch를 `feat/store-msix`로 지정한다. CLI 형식: `gh workflow run windows-store-verification.yml --ref feat/store-msix`, 이어서 `gh run watch`. 이번 단계에서는 해당 명령을 실행하지 않는다.
- 교차 기기 `READY_WITH_WARNINGS`: 현재 작업 트리만 수정됐고 commit/push/PR하지 않아 원격/다른 기기 동기화는 확인되지 않았다. 최종 상태 `WINDOWS_CI_PREPARED`, `CI_NOT_RUN`; CI 성공이나 .NET migration 완료가 아니다.

## 최신 세션 — Microsoft Store 배포 준비 Phase 2C (.NET 10 LTS 및 패키징) (2026-11-30)

- 목표: Phase 1/2A/2B 변경을 보존하면서 .NET 8에서 지원 중인 .NET 10 LTS로 이관하고, 현재 환경에서 가능한 빌드·테스트·라이선스·Store 패키징 준비를 검증한다. Phase 2C 범위의 미커밋 변경을 계속 보존했다. 현재 브랜치 `feat/store-msix`, HEAD `c462f0a22777630034f7cb3c615c47fad8ee1bc8`; add/commit/push/pull/fetch 및 브랜치 전환은 하지 않았다.
- 프레임워크/SDK: 공통 대상과 WPF 앱을 `net10.0` / `net10.0-windows`로 올렸다. Release win-x64 runtime pin은 Core/Desktop `10.0.15`. `global.json`은 SDK `10.0.403`과 `latestPatch`를 사용한다. 현재 환경에서 선택된 SDK는 `10.0.403`; 공식 최신 SDK `10.0.404`는 설치되어 있지 않아 `DOTNET_10_SDK_UPDATE_REQUIRED`로 남긴다. NuGet 의존성 버전은 올리지 않았다. .NET 10은 LTS이며 지원 종료일은 2028-11-14이다.
- 라이선스/공급망: Core 및 WindowsDesktop 10.0.15 runtime NuGet 패키지의 Microsoft author/NuGet.org repository 서명을 `dotnet nuget verify --all`로 확인했다. 패키지 SHA-256: Core `7423F58917342B9E4BF276FB164D5726D2C90FE2FE989C552B9E39056256A035`, Desktop `A036C174BAC57A716E21DEDCCF96459804E4D8D8C31A08E3A8DE649BF7684497`. 서명된 nupkg에서 원문 license/notice를 추출해 `licenses/third-party/*/10.0.15/`에 보존했고, 검증 스크립트는 원문 ZIP entry와 보존 파일의 SHA-256까지 대조한다. 이전 8.0.27 및 8.0.34 자료는 유지했다.
- 구현/문서: TFM, SDK 고정, canonical 검증 경로, 라이선스 검사, Store package 검증 경로를 중앙 framework/runtime 값에 맞췄다. MakeAppx를 사용하는 수동 `.msixupload` 경로와 SDK10 검증 workflow(dispatch 수동 실행)를 추가했다. README, CHANGELOG, 배포/Store 문서를 갱신했다. 세부 파일은 현재 `git status`/`git diff`에서 확인한다. `DEVLOG_AUTO_UPDATE=false`이므로 개발일지는 수정하지 않았다. 영구 운영 규칙 변경은 없어 `AGENTS.md`는 수정하지 않았다.
- 검증 PASS: SDK 선택 `10.0.403`; 솔루션 Restore와 Release Build 0; 각 프로젝트의 동적 TFM 조회는 net10.0 계열; win-x64 self-contained publish 성공 (`artifacts/store-phase2c-publish/`); 실제 runtimeconfig/deps에서 Core/Desktop 10.0.15; `eng/verify-license-assets.ps1 -PublishDirectory artifacts/store-phase2c-publish` 결과 `LICENSE_ASSETS_VERIFIED`; PowerShell 10개 스크립트 파싱; Phase2A TRX synthetic self-test; Store verifier synthetic fixtures; `git diff --check`. Synthetic 검증은 실제 Store package를 검증하지 않는다.
- canonical 검증: `eng/verify.ps1` 결과 `artifacts/verification/20261129-232044/verification-summary.json`: Restore 0, Build 0, Test `TEST_EXECUTION_BLOCKED` (exit 1), 전체 FAIL. Windows App Control이 testhost 실행을 `0x800711C7`로 차단했고 TRX는 0 tests다. 정책을 변경/우회하지 않았다. 따라서 테스트 PASS나 122개 회귀 통과로 보고하지 않는다.
- Store 패키징: Windows SDK x64 MakeAppx/SignTool/WACK 도구는 존재한다. Visual Studio DesktopBridge/Windows Application Packaging Project 구성요소가 없어 WAP 경로는 `STORE_PACKAGING_TOOLS_MISSING`. 수동 MakeAppx 스크립트 사전 검사는 manifest placeholder로 `STORE_IDENTITY_REQUIRED`; 정식 Partner Center identity, 이미지 자산, 공개 Privacy URL, 지원 연락처가 없어 MakeAppx 실행 및 실제 `.msix`/`.msixupload` 생성은 NOT RUN. WACK도 NOT RUN. `HANCOM_3PAGE_MANUAL_REQUIRED` 유지.
- 앱 호환성/사용자 데이터: WPF UI smoke는 `Environment.GetFolderPath(LocalApplicationData)`를 이 실행에서 저장소 격리 경로로 돌릴 수 있음을 입증하지 못해 NOT RUN. 사용자 설정/최근 항목/캐시에 접근하지 않도록 앱을 실행하지 않았다. .NET 10 single-file native library 로딩 변경은 PDFium/SkiaSharp 런타임 변환 경로에서 확인이 필요하다. 정적 검토와 빌드는 했으나 실제 PDF 변환, JSON edge case, 패키지 내 실행은 NOT VERIFIED.
- 보호 자료: 샘플 #23 `artifacts/compatibility-tests/23-visual-fidelity-a4-portrait-3pages-e2e.hwpx` SHA-256 `CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED`; Golden 참조 `artifacts/reference-hancom/hancom-minimal-reference.hwpx` 및 `artifacts/hwpx-diff/20260909-020850/golden-hancom-minimal-reference.hwpx` SHA-256 `CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D`. 진단 manifest 17개 모두 경로/길이/hash 일치. 보호 파일은 수정하지 않았다.
- 현재 작업 상태: 기존 Phase 1/2A/2B 및 Phase2C 파일이 모두 미커밋이며 미추적 publish 산출물도 있다. 이 PC에서 `.\git-rollback.cmd`는 찾지 못했다. 원격 최신 여부는 이번에 fetch하지 않아 NOT VERIFIED. 커밋·푸시 권한 요청은 이번 단계 범위가 아니므로 수행하지 않는다.
- 다음 정확한 작업: 승인된 개발 환경에 .NET SDK 10.0.404를 설치한 뒤 SDK 선택을 확인하고 canonical `eng/verify.ps1`를 다시 실행한다. Windows App Control을 바꾸지 말고 테스트가 다시 차단되면 동일하게 BLOCKED로 둔다. 이후 격리된 Windows 사용자/프로필에서 WPF 시작 및 실제 변환을 검증하고, Partner Center identity·정식 자산·Privacy URL·지원 연락처 확보 및 DesktopBridge 구성 후 실제 MSIX 생성, package verifier, WACK를 실행한다. 마지막에 Hancom 3-page 수동 검증이 필요하다.
- 교차 기기 준비도 `READY_WITH_WARNINGS`: 필수 변경과 handoff는 현재 작업 트리에 있으나 미커밋/미푸시 상태이고 원격 동기화를 확인하지 않았다. `DOTNET10_MIGRATION_PARTIALLY_VERIFIED` 상태를 유지하며 Store 제출/호환성 완료를 선언하지 않는다.

## 최신 세션 — Microsoft Store 배포 준비 Phase 2B (2026-11-29)

- 요청 범위 내 Phase1/2A 미커밋 작업을 보존하고 이어서 수정. 브랜치 `feat/store-msix`, HEAD `c462f0a...`; add/commit/push 금지.
- 실제 publish deps/runtimeconfig, restore assets, SDK를 재확인: SDK 목록 8.0.427, 10.0.403, 11.0.100; 선택 SDK 11.0.100; win-x64 self-contained 앱 runtime Core/Desktop 모두 8.0.34. NuGet package cache에서도 동일 버전 확인. 프로젝트 대상은 net8.0-windows. Microsoft 공식 지원 자료 및 NuGet 목록에 8.0.34(2026-11-10) 표시. .NET 8 지원 종료도 2026-11-10으로 표시됨: Store release blocker; 프레임워크 이관은 이번에 실행하지 않음.
- NuGet 공식 source의 두 `.nupkg`에 대해 `dotnet nuget verify --all` PASS, Microsoft author와 NuGet.org repository signature 확인. Core package SHA-256 `8924CFEF40729B5E5EB75112146626C0B81E45D29436917D32C311C3F795D205`, WindowsDesktop `3F522C10D9FD93F42035BFB9AD8EE8300AD8B634C5D00E409BFF99DFBCEC548F`; package 내 원문 license 파일 SHA-256은 `THIRD_PARTY_NOTICES.md`에 기록. Core LICENSE.TXT + THIRD-PARTY-NOTICES.TXT, WindowsDesktop LICENSE를 `licenses/third-party/*/8.0.34/`에 추가. WindowsDesktop package에는 별도 third-party notice가 없음. 이전 8.0.27 원문은 유지. LICENSE_ASSETS_VERIFIED 실행으로 PDFium attestation/provenance, 7개 NuGet signatures, publish에 포함된 원문 license/notice가 검증됨.
- `Directory.Build.props` Release + win-x64 조건에 runtime 8.0.34 pin을 추가. EXE publish script와 MSIX packaging script 모두 공통 pin에서 버전 읽고, 필요한 런타임 LICENSE/NOTICE 경로를 적용하도록 변경. Debug/다른 RID는 조건 범위 밖. 실제 MSIX는 tooling 부재라 검증 안 됨.
- `eng/verify-license-assets.ps1`: publish runtime, restore asset/runtime package 목록과 각 bundle 정합성 및 실제 publish output을 확인. 최초 재실행에서 assets target/runtimepack 항목 처리 오류를 발견·수정 후 전체 `LICENSE_ASSETS_VERIFIED` PASS. PDFium 원문 일부는 압축 해제/checkout 줄바꿈 차이가 있으나 canonical 내용 hash 일치로 검증됨.
- 일반 EXE publish: `eng/publish-win-x64.ps1 -OutputDirectory artifacts/store-phase2b-publish` PASS. 출력 EXE 187,833,430 bytes와 notice/libraries 생성. 실제 publish deps/runtimeconfig Core/Desktop 8.0.34 확인.
- 테스트: `eng/verify.ps1` 실행 결과 `artifacts/verification/20261129-212759/verification-summary.json`; restore/build 0, VSTest가 `0x800711C7` 앱 제어 정책으로 테스트 DLL 로드 차단; TRX counters 0 executed, dotnet 프로세스 exit 0. verifier는 이를 `TEST_EXECUTION_BLOCKED`로 분류해 전체 결과 FAIL. 각 dotnet 단계에 180초 제한 및 timeout 로그를 추가. Phase2A 합성 TRX 회귀 tests PASS; Store verifier synthetic tests PASS(실제 MSIX를 검증하지 않음).
- Store: no-package verifier는 `STORE_PACKAGE_NOT_BUILT`; `eng/package-store-msix.ps1`는 `STORE_PACKAGING_TOOLS_MISSING` (Visual Studio `Windows Application Packaging Project`/DesktopBridge 누락). 실제 MSIX/WACK NOT RUN. MSIX 스크립트도 공통 runtime pin을 넘기도록 수정했으나 내부 내용은 미검증.
- 최종 정적/자체 검증: 변경 PowerShell 스크립트 파싱 PASS, TRX self-test PASS, Store 합성 verifier PASS(실 package 검증 아님), `git diff --check` PASS. 현재 브랜치 `feat/store-msix`, HEAD `c462f0a22777630034f7cb3c615c47fad8ee1bc8`; 커밋/푸시 없음. `artifacts/store-phase2b-publish/`는 이번 실행으로 생성된 미추적 결과물이며 사용자 데이터가 아니다.
- 보호 샘플 #23, Golden, 진단 자료, Windows 설정, 사용자 데이터 수정 없음. 기존 8.0.27 자료 그대로 유지.
- Store gates: Partner identity, 정식 assets, Privacy URL, support contact, Hancom 수동 검증 미해결. 추가 blocker는 .NET 8 지원 종료. 최종 Phase2B `STORE_PHASE2B_BLOCKED`.
- 다음: .NET 8 지원 종료 blockers를 해소할 지원 중인 LTS target migration 계획/승인 후 runtime 원문·signature·hash 재감사, 122개 이상 전체 테스트를 보안 정책을 변경하지 않는 허용 환경에서 실행. 그 다음 DesktopBridge가 설치된 격리 환경에서 실제 MSIX 내부 고지·runtime contents와 WACK 검증. Partner Center identity, 정식 Store 이미지, 공개 Privacy URL, 지원 연락처와 Hancom 3-page 수동 확인은 계속 필요.
- 보호 확인: sample #23 SHA-256 `CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED`, Golden SHA-256 `CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D`, 진단 assets manifest 17개 길이/해시 모두 일치. 보호 자료/Windows 설정/사용자 데이터 수정 없음.
- 교차 기기 `READY_WITH_WARNINGS`: Phase1/2A/2B 변경과 이번 publish 출력은 미커밋·미푸시라 다른 장치 동기화가 확인되지 않음. 원격 fetch/push하지 않음.

## 최신 세션 — Microsoft Store 배포 준비 Phase 2A (2026-11-29)

- 브랜치 `feat/store-msix`, 시작 HEAD `c462f0a22777630034f7cb3c615c47fad8ee1bc8`, Phase 1 변경 보존. add/commit/push 안 함.
- `eng/verify.ps1`가 TRX 결과를 확인하도록 수정. MinimumExpectedTests=122, 결과 누락/잘못된 XML/실행 0/122 미만/실패/skip이면 오류 토큰으로 실패한다. `tests/StorePackage/verify-phase2a-tests.ps1` 합성 TRX 자체검사 PASS. 공식 `eng/verify.ps1`는 현재 testhost 정책 차단으로 VSTest가 결과 생성 없이 장시간 대기했고 수동 중단됨. 해당 실행의 summary/TRX 없음; 전체 테스트 BLOCKED, PASS 아님. 새 verifier 실행 경로에서 정책 차단을 명확한 토큰으로 관찰하지 못했으므로 완료 검증은 미확인.
- 런타임 분석: 앱 csproj와 publish profile에 RuntimeFrameworkVersion pin 없음. 현재 생성된 win-x64 deps와 runtimeconfig 모두 Core/Desktop 8.0.34. project.assets에도 양 runtime pack 8.0.34. Restore에서 선택 가능한 servicing pack을 resolve한 결과로 판단. 8.0.27에서 8.0.34로 전환된 정확한 커밋 시점은 로컬 추적 이력에서 확인되지 않음. Store wapproj는 같은 app project를 참조하나 실제 Store 빌드는 안 되어 runtime 포함 여부 미검증. 옵션 A/B 비교 및 A를 우선 검토하되 실제 버전 변경은 하지 않는 권고를 `docs/deployment/MICROSOFT_STORE.md`에 기록.
- 라이선스 verifier가 publish deps의 Core와 Desktop runtime pack 각각을 실제 보존 notice directory와 비교하고 불일치 시 `RUNTIME_LICENSE_BUNDLE_MISMATCH`로 fail-fast한다. 실제 실행 결과: Core 8.0.34 대 bundle 8.0.27 mismatch. 다운로드/원문 변경 없음.
- Store verifier는 package 인자 생략 또는 파일 부재 시 `STORE_PACKAGE_NOT_BUILT`. 합성 fixtures는 `STORE_VERIFIER_SELF_TEST_PASS`로 실제 package 검증과 분리. 실제 package 없음.
- MSIX 도구 검사에서 VS installation은 존재하나 DesktopBridge target 부재; Visual Studio Installer의 Windows Application Packaging Project 구성요소 필요. 스크립트는 Windows SDK MakeAppx/SignTool 및 App Certification Kit도 검사. 자동 설치 없음. WACK 실행 안 함.
- Partner identity `PARTNER_CENTER_IDENTITY_REQUIRED`, visual assets `STORE_VISUAL_ASSETS_REQUIRED`, 공개 URL `PRIVACY_POLICY_URL_REQUIRED`, 문의처 `SUPPORT_CONTACT_REQUIRED` 유지. 정식 자산·identity·URL/문의처 미제공. manifest는 x64/fullTrust, 19041 minimum, 1.0.0.0, runFullTrust 이외 capability 없음. Hancom gate 유지.
- 검증: Store/TRX 자체검사 PASS; PowerShell parser와 XML parse PASS; git diff --check PASS. Package missing-path 의도된 오류 `STORE_PACKAGE_NOT_BUILT`. `eng/package-store-msix.ps1`는 `STORE_PACKAGING_TOOLS_MISSING`. `eng/verify-license-assets.ps1`는 명시적 bundle mismatch. 전체 canonical tests BLOCKED. WACK NOT RUN.
- 다음: Windows 정책을 우회하지 않는 정상 개발 환경에서 canonical verifier를 실행해 종료·TRX 생성 및 122+ PASS를 확인한다. DesktopBridge 설치 후 실제 Store identity와 정식 자산, 공개 정책 URL/문의처를 확보하고 MSIX 내부 license/runtime contents 및 WACK 검증. runtime notice 정책 선택 전 버전 변경 금지.
- 교차 기기 `READY_WITH_WARNINGS`: 새 Phase 2A 변경 미커밋·미푸시라 다른 장치 동기화 안 됨.

## 최신 세션 — Microsoft Store 배포 준비 Phase 1 (2026-11-29)

- 목표: 기존 win-x64 단일 EXE를 유지하면서 별도 Store MSIX 준비, 제출 차단 항목과 검증을 기록한다. 실제 제출은 하지 않았다.
- Git: 시작 `main`, HEAD 및 로컬 origin/main `c462f0a22777630034f7cb3c615c47fad8ee1bc8`, 추적 변경 없음. 사용자 승인으로 `feat/store-msix` 생성. 이전 섹션의 `612f6e9`는 조상이고 그 후 `c462f0a`는 이 핸드오프만 변경했다. 원격 fetch는 이번에 하지 않았다. add/commit/push 금지 지시를 유지했다.
- 구현: `PDF2HWP.sln`에 별도 wapproj 등록, 일반 솔루션 빌드에서 기본 제외. `src/Pdf2Hwp.StorePackage/`에 x64 desktop full-trust manifest, 1.0.0.0, identity placeholder, 자산 슬롯과 프로젝트 참조·고지 복사 설정. Windows 10 최소 19041 기준 `runFullTrust`는 필요한 제한 capability다. 정식 아이콘 없음. `eng/package-store-msix.ps1`, `eng/verify-store-package.ps1`, `eng/store-common.ps1` 및 `tests/StorePackage/verify-store-tests.ps1` 추가. 패키지 실제 생성·설치·라이선스 복사 결과는 미검증이다.
- 문서: Store 배포 절차·identity·버전, 개인정보 초안, 한국어 등록 문구, 스크린샷 계획과 제출 게이트를 추가하고 README, CHANGELOG, 배포 문서를 갱신했다. DEVLOG 자동화 비활성.
- 테스트: 합성 ZIP 기반 Store 검증 테스트 PASS(정상 구조, 금지 HWPX, 고지 누락, 버전·placeholder·자산 누락); 실제 MSIX 증거가 아니다. `eng/package-store-msix.ps1`는 DesktopBridge/VS MSBuild 부재로 `STORE_PACKAGING_TOOLS_MISSING`, MSIX 생성/검증 NOT RUN. WACK 실행 파일은 발견했으나 실제 패키지 없어 WACK_NOT_RUN.
- 공식 `eng/verify.ps1`: 첫 시도는 샌드박스 레지스트리 접근 거부. 권한 적용 재시도는 Restore 0 / Build 0 / test exit 0이나 TRX 0개 실행: Windows 앱 제어 정책이 테스트 DLL 로드를 차단(0x800711C7). 스크립트 summary PASS는 오탐이며 전체 122개 회귀 테스트는 BLOCKED, PASS가 아니다. 결과 `artifacts/verification/20261129-210558/`. 보안 정책 변경은 하지 않았다.
- 일반 EXE: 별도 `artifacts/verification/store-phase1-publish-20261129/` publish 성공 및 EXE·고지 생성. `eng/verify-license-assets.ps1`는 번들 8.0.27과 빌드 런타임 8.0.34 불일치로 FAIL; 배포 적합성을 선언하지 않는다. 라이선스 원문은 수정하지 않았다.
- 차단: 실제 Partner Center identity, 정식 이미지, 공개 개인정보처리방침 URL과 연락처, DesktopBridge 도구 및 실제 MSIX/라이선스 내용, WACK, 122개 테스트, 한컴 3페이지 수동 검증이 남았다. `STORE_PACKAGING_BLOCKED`, `HANCOM_3PAGE_MANUAL_REQUIRED` 유지. 파일명 기반 비밀 검사만으로 비밀 전체 부재를 보장하지 않는다.
- 다음 작업: 사용자가 패키징 도구·실제 Store identity·정식 자산을 준비한 뒤 격리 환경에서 MSIX 빌드, manifest 및 모든 라이선스 실제 내용·경로 확인, WACK를 실행한다. 별도로 승인된 환경에서 앱 제어 정책을 우회하지 않고 테스트 122개 실행 및 8.0.34 라이선스 불일치를 해결한다. 기존 보호 샘플과 사용자 데이터는 보존한다.
- 교차 기기 `READY_WITH_WARNINGS`: 변경 사항과 신규 파일은 미커밋·미추적이므로 다른 기기 동기화되지 않았다. 핸드오프 및 규칙은 추적 대상이다.

## 최신 세션 — 커밋·푸시 및 UI 변환 재개 (2026-11-11)

- 목표: 이전 검증 핸드오프를 커밋·푸시하고 UI 변환 및 한컴 검증을 진행한다.
- Git: 이전 핸드오프를 `612f6e96b1d46dffcdcfac1cfb682ade0ae185d5`로 커밋하고 `origin/main`에 푸시했다. 푸시 직후 로컬 HEAD와 원격 추적 ref는 일치했다.
- 보호 확인: 진단 manifest 17개 모두 크기·SHA 일치. 보호 #23 `CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6E26C1CD6D7DED`, Golden `CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D`; 작업 후에도 일치했다.
- UI: Release 앱 주 창과 PDF 추가 대화상자 표시 확인. 격리된 `LOCALAPPDATA` 실행에서 3페이지 fixture의 경로 입력을 시도했으나 자동화 도구가 대화상자 입력 초점을 잘못 보고했고 입력 텍스트도 화면에 나타나지 않았다. 선택을 취소하고 정상 종료했다. PDF 선택·변환·출력·한컴 3페이지 열기 모두 NOT RUN이며 앱 변환 실패로 판정하지 않는다. 기존 한글 창에 사용자 문서가 열려 있어 조작하지 않았다.
- 주의: 격리 실행 전에 Computer Use가 기본 환경으로 앱을 한 차례 실행하고 정상 종료했다. 앱 코드는 시작 시 설정/캐시를 읽고 정리하며 종료 시 설정을 저장하므로 실제 사용자 LocalAppData에 접근 또는 설정 파일 갱신이 있었을 가능성을 배제할 수 없다. 개인 파일 내용은 조사하거나 복구하지 않았다. 이후 시험은 `artifacts/verification/ui-smoke-20261111/localappdata`로 격리했다.
- 다음 작업: 파일 대화상자를 정확히 대상으로 선택할 수 있는 Computer Use 세션에서 `artifacts/pdf-fixtures/visual-fidelity-a4-portrait-3pages.pdf`를 선택하고, 별도 검증 폴더로 출력한 뒤 화면 결과와 생성 패키지를 확인한다. 사용 중인 한글 문서를 보존하면서 별도 결과를 열어 각 페이지를 확인한다. 보호 원본은 읽기 전용이고 저장하지 않는다.
- 교차 기기 준비도 `READY_WITH_WARNINGS`: 이 최신 결과가 커밋·푸시되기 전에는 다른 기기 동기화가 확인되지 않는다. Hancom 3페이지 검증 및 성능 원인은 여전히 미확정이다.

## 최신 세션 — 원격 및 현재 환경 재검증 (2026-11-11)

- 목표: 원격 상태, 앱 실행 및 경로, 현재 환경의 공식 검증을 확인한다.
- Git: 시작 시 `main`, HEAD `70f699c83df159a991181e070bf79bb15cce05a3`, 추적 파일 변경 없음. GitHub API로 실제 원격 `main`이 같은 SHA임을 확인했다. 로컬 `origin/main`도 같은 SHA다. `git ls-remote`는 DNS 이름 해석 실패였으나 API 조회는 성공했다. fetch, pull, commit, push, 브랜치 변경은 하지 않았다. 이전 최신 섹션의 HEAD `4b39471`은 현재 HEAD의 조상이며 사이 커밋 `70f699c`는 문서 4개만 변경했다. 사용자가 명시적으로 최신 핸드오프 갱신과 재검증을 요청했다.
- 환경 및 경로: PowerShell 7.6.9, .NET SDK 10.0.403, SDK 8.0.427도 설치됨. 솔루션, 앱 프로젝트, 검증 스크립트, 라이선스 폴더와 고지 파일, 기본 문서 폴더와 LocalAppData 상위 폴더 존재 확인. 실제 사용자의 저장된 출력 폴더와 개별 사용자 파일의 접근·쓰기는 확인하지 않았다.
- 공식 검증: 일반 샌드박스에서 `eng/verify.ps1`는 사용자 NuGet.Config 접근 거부로 Restore 실패, Build/Test 미실행. 권한을 적용해 같은 스크립트를 재실행한 결과 Restore 0 / Release Build 0 / Test 0, 122개 실행·통과, 실패 0·미실행 0. 결과 `artifacts/verification/20261111-211304/verification-summary.json` 및 `test.trx`. 이전 실패 기록 `artifacts/verification/20261111-211239/`은 보존했다.
- 앱 실행: 새 Release 빌드 `src/Pdf2Hwp.App/bin/Release/net8.0-windows/PDF2HWP.exe`를 격리된 `LOCALAPPDATA`로 실행하여 `PDF2HWP` 주 창 표시, 정상 닫기 및 종료 코드 0 확인. 자동 테스트에는 production 변환 경로가 포함되지만 실제 UI 버튼을 통한 PDF 선택·변환과 Hancom 열기는 이번에 실행하지 않았다. publish 및 라이선스 검증도 이번에는 NOT RUN.
- 변경: 기능 소스와 설정은 변경하지 않았으며 이 핸드오프만 수정했다. 검증 산출물은 `artifacts/verification/`에 생성했다. README·CHANGELOG·배포 문서 갱신 사유는 없고 `DEVLOG_AUTO_UPDATE=false`다.
- 남은 문제: Hancom 3페이지 수동 검증과 성능 원인 확인은 미완료. FULL_COMPATIBILITY를 선언하지 않는다. 사용자 개인 파일과 저장된 출력 폴더의 실제 접근 여부는 NOT VERIFIED.
- 다음 작업: 실제 사용자가 선택한 PDF와 출력 폴더로 UI 변환을 확인하고, 보호 절차에 따라 Hancom Office 2024에서 3페이지 결과를 수동 검증한다. 이번 공식 테스트 성공을 미실행으로 반복 기록하지 않는다.
- 교차 기기 준비도 `READY_WITH_WARNINGS`: 핸드오프와 인계 규칙은 Git 추적 대상이고 원격 HEAD는 확인했지만, 이번 핸드오프 수정은 미커밋·미푸시이며 다른 기기 동기화는 확인되지 않았다. 개인 설정·원본 PDF와 결과물 백업도 미확인이다.

## 최신 세션 — 공식 전체 검증 통과 (2026-10-20)

- 목표: 사용자가 저장소 내부 검증 산출물 생성 권한을 허가하여 공식 `eng/verify.ps1` Restore → Release Build → Test를 재시도했다.
- 실행: PowerShell 7, .NET SDK 10.0.300. `eng/verify.ps1` exit 0, Restore 0 / Release Build 0 / Test 0. 결과 `artifacts/verification/20261020-190001/verification-summary.json`; TRX counters: total 122, executed 122, passed 122, failed 0, notExecuted 0. 테스트 감소/skip 없음.
- 변환 경로: 같은 세션에서 production composition 통합 테스트 PASS, 이후 기존 DLL로 122개 전체 테스트 PASS. 공식 검증은 이번에 새로 Restore/Build했으므로 최신 checkout 소스의 전체 테스트도 PASS로 확인됐다. UI 버튼 조작 변환 smoke 및 Hancom 수동 검증은 별도이며 이번에 실행하지 않았다.
- Git 및 변경: `main`, HEAD `4b394711dbab9b5857d2a887fd36729cb849a9cd`. 기존 문서 변경 보존. 이번 검증 결과로 README 테스트 기준일을 2026-10-20으로 갱신하고 핸드오프를 갱신했다. 기능 소스/테스트 코드는 수정하지 않았다. 검증 산출물은 저장소 `artifacts/verification/` 아래에 생성됐다. commit/push/fetch/branch 변경 없음.
- 검증 차단 정정: 앞 섹션에 기록된 19:00 이전 artifact/MSBuild 임시 경로 거부는 당시 첫 시도의 결과이며, 사용자가 생성 허가한 뒤 동일 공식 스크립트를 재시도해 전체 통과했다. ACL, 보안 정책, OS 설정은 변경하지 않았다.
- 남은 미확인: `origin/main`은 로컬 tracking ref이며 실제 원격 fetch는 수행하지 않아 원격 최신 여부는 `NOT VERIFIED`. Hancom Office 2024의 3-page sample #23 수동 확인은 필요하고 성능 원인은 미확정이다. 오늘 publish/license/WPF startup은 요청된 공식 verify 범위 밖이라 `NOT RUN`; 전일 완료 결과는 2026-10-19 섹션에 기록.
- 다음 정확한 작업: 포맷 전 원격 최신 상태를 사용자가 직접 동기화/확인하고, 포맷 후에는 보호 자산 manifest를 확인한 뒤 공식 `eng/verify.ps1`를 새 환경에서 재실행한다. 이후 Hancom 3-page 수동 검증을 진행한다.
- 교차 기기 준비도 `READY_WITH_WARNINGS`: 현재 checkout의 Restore/Release Build/Test와 122개 전체 테스트는 PASS지만, 원격 최신 동기화, 보호된 개인 자료 백업 여부, Hancom 3-page 수동 확인은 별도 미확인/대기 항목이다.

## 최신 세션 — 변환 경로 실행 진단 (2026-10-20)

- 목표: 공식 검증 재시도를 포함해 PDF→PDFium 렌더→HWPX page-background 작성→package validation 경로를 실행 가능한 범위에서 확인한다.
- Git: `main`, HEAD `4b394711dbab9b5857d2a887fd36729cb849a9cd`; 기존 문서 변경을 보존했다. 현재 변경 파일은 `AGENTS.md`, `README.md`, `docs/application-architecture.md`, `docs/handoff/CURRENT_HANDOFF.md`. 기능 소스는 수정하지 않았고 Git mutation은 없다.
- 변환 경로 대조: `MainWindow.Convert`가 analyzer, `HwpxWriter`, `HwpxPackageInspector`, `PdfiumPageRenderer`, `HwpxImagePackageWriter`를 `ConversionJobService`에 주입한다. 서비스는 immutable snapshot과 선택 순서를 보존하고 `VisualFidelityConverter`→`JobRenderCache` 렌더→HWPX page-background writer→validate/reopen→non-overwrite atomic move로 이어진다.
- 실행 테스트: production composition을 사용하는 `Production_visual_fidelity_job_renders_duplicate_page_once_and_writes_page_backgrounds` PASS. 회전 90도/CropBox PDF에서 논리 페이지 [0, 0, 1], 중복 raster 재사용 1건, 고유 render hash 2개, 3개 section, manifest의 이미지 2개, 양수 pagePr, package validation PASS를 검사한다. 이후 기존 `Release/net8.0/Pdf2Hwp.Tests.dll`에 `dotnet vstest` 전체 실행: 통과 122, 실패 0, 건너뜀 0. DLL timestamp는 2026-10-19 23:39:56이며 오늘 새 빌드는 하지 않았다.
- 공식 검증 차단: `eng/verify.ps1`는 `artifacts/verification/20261020-185343` 생성에서 `Access denied`로 중단했다. `dotnet test`의 결과 디렉터리 생성도 거부됐고, `TEMP/TMP`를 저장소 루트로 설정한 재시도는 MSBuild 임시 디렉터리 생성 거부로 중단됐다. 별도 `dotnet vstest`는 기존 DLL로 실행되어 통과했다. ACL/정책 변경이나 우회는 하지 않았다. 따라서 오늘 Restore/Build는 `NOT RUN`, canonical verification은 `BLOCKED_BY_ENVIRONMENT`; 직전 Restore/Release Build PASS는 2026-10-19 기록이다.
- 기타 검사: `git diff --check` PASS. WPF UI에서 실제 버튼을 눌러 출력 파일을 생성하는 smoke, 오늘의 publish 및 license 검증은 `NOT RUN`. 전일 격리 WPF startup/graceful-close smoke와 publish/license 검증 결과는 기존 2026-10-19 섹션을 참조한다.
- 알려진 미완료: 실제 원격 fetch 미확인, Hancom Office 2024 3-page 수동 검증 대기, 성능 원인 미확정. OCR/Editable/Safe Hybrid/HWP 출력은 지원 상태로 선언하지 않는다.
- 다음 정확한 작업: 저장소 내부 verification/MSBuild 임시 경로가 현재 실행 권한으로 생성 가능한 환경에서 `eng/verify.ps1`를 실행해 Restore/Release Build/Test를 다시 증명한다. OS 권한·ACL을 변경하지 말고 동일 차단이면 `BLOCKED_BY_ENVIRONMENT`를 유지한다.
- 교차 기기 준비도 `READY_WITH_WARNINGS`: production service 변환 통합 테스트와 기존 122개 전체 테스트는 통과했으나 오늘 Restore/Build 및 WPF UI 변환 smoke, 실제 원격 동기화는 확인되지 않았다.

## 최신 세션 — 정밀 상태 확인 및 문서 정정 (2026-10-20)

- 목표: 포맷 전 최신 핸드오프와 현재 저장소를 대조하고, 확인 가능한 오류를 수정한 뒤 검증 상태를 기록한다. 기존 변경은 보존했으며 커밋·브랜치 변경은 하지 않았다.
- Git: `main`, HEAD `4b394711dbab9b5857d2a887fd36729cb849a9cd`; `origin/main` 로컬 추적 ref와 같은 커밋, 표시 상태 `main...origin/main`. 실제 원격 fetch는 이전 `.git/FETCH_HEAD` 접근 거부 이후 재시도하지 않아 원격 최신 여부는 계속 `NOT VERIFIED`. 작업 트리에는 이전 추적 변경 `AGENTS.md`, `README.md`, `docs/handoff/CURRENT_HANDOFF.md`가 있었고 이번에는 `docs/application-architecture.md`도 수정했다. 소스/테스트 파일은 수정하지 않았다.
- 코드 대조: WPF가 `ConversionJobService`에 PDFium renderer와 image writer를 주입하며, 변환 서비스는 `VisualFidelityConverter.ConvertPagesAsync`를 호출한다. 페이지 렌더는 작업 범위 `JobRenderCache`를 사용하고 PNG page-background를 기록하며, package validate/reopen 후 non-overwrite atomic move를 수행한다. 그래서 architecture 문서의 “현재 writer는 rasterize하지 않으며 cache는 미래 단계용” 설명은 코드와 불일치했다. `HistoryRetry`의 재시도 준비 예외는 `PrepareRetryAsync` 내부에서 사용자 상태로 처리됨을 확인했다. 검토한 범위에서 새 기능 코드 결함은 확인하지 못했으며 이는 전체 소스 리뷰나 실행 검증을 뜻하지 않는다.
- 문서 수정: README 제목/요약과 테스트 범위를 현재 Visual Fidelity 데스크톱 앱에 맞게 고쳤다. `docs/application-architecture.md`에 production 렌더→cache→HWPX page-background 경로 및 이미지 리소스 중복 제거와 편집 가능한 의미 변환의 차이를 반영했다. AGENTS의 이 PC가 PowerShell 5.1이라는 오래된 기기별 문장을 PowerShell 7 선행 조건을 실행 시 확인하는 영구 규칙으로 바꿨다.
- 검증: `git diff --check` PASS. 2026-10-20 `pwsh -NoProfile -File eng/verify.ps1`는 첫 산출물 폴더 `artifacts/verification/20261020-185343` 생성에서 `Access denied`로 중단되어 Restore/Build/Test는 이번 세션에 실행되지 않았다. 권한/ACL/정책 변경이나 우회는 하지 않았다. 직전 확인 가능한 공식 결과는 2026-10-19 Restore/Release Build/Test PASS, 122/122 통과, 실패 0, 미실행 0이다. 이번 수정은 문서만이다.
- 미실행/미검증: 이번 세션의 publish, license asset verification, WPF smoke는 실행하지 않았다. 최신 원격 동기화도 확인되지 않았다. sample #23과 Golden 파일은 열거나 수정하지 않았다.
- 다음 정확한 작업: 포맷 후 저장소를 사용자 승인 절차로 원격과 동기화하고 branch/HEAD/status 및 보호 자산 manifest를 확인한 다음 `pwsh -NoProfile -File eng/verify.ps1`를 실행해 최소 122개 테스트와 0 skip을 재확인한다. 검증 산출물 경로 쓰기 거부가 지속되면 승인을 우회하지 말고 해당 환경 차단을 기록한다.
- 교차 기기 준비도 `READY_WITH_WARNINGS`: 현재 저장된 origin 추적 ref와 작업 사본은 일치하지만 실제 원격 최신 여부는 `NOT VERIFIED`; 공식 검증은 마지막 성공이 2026-10-19이며 이번 세션 실행은 환경 권한에서 차단됐다. Hancom 3-page sample 수동 검증 및 성능 원인은 계속 미완료/미확정이다.

## 최신 세션 — 포맷 전 전체 상태 정밀 검증 (2026-10-19)

- 목표: Git 동기화, 문서, 빌드·테스트·게시·재배포 고지 및 실제 WPF 시작 상태를 포맷 전에 점검하고 명확한 문서 오류를 최소 수정한다.
- Git: 현재 `main`, HEAD `4b394711dbab9b5857d2a887fd36729cb849a9cd`; 로컬 `origin/main` 추적 ref도 같은 SHA이며 ahead/behind `0/0`. 추적 작업 트리는 시작 시 clean이었다. `git fetch origin`은 `.git/FETCH_HEAD` 접근 거부였고 승인 검토에서 원격 Git 상태 변경 위험으로 거부되어 재시도하지 않았다. 따라서 저장된 origin ref와 같은 상태임은 확인했으나 실제 원격 최신 여부는 `NOT VERIFIED`다.
- 문서 대조: README의 자동 테스트 수 `106`은 오래된 값이었다. 이번 canonical 검증의 122건으로 수정했다. 2026-10-02 `docs/audit/`와 `docs/recovery/`의 발견 사항은 당시 기록으로 보존하며 현재 결함 목록으로 취급하지 않는다. 예: 오프셋 CropBox 이중 적용은 `b5bef36`에서 수정됐고 현재 비대칭 오프셋·회전별 픽셀 회귀 테스트가 있다.
- 검증: PowerShell 7.6.5, .NET SDK 10.0.300. `eng/verify.ps1` PASS (Restore 0 / Release Build 0 / Test 0), TRX 122/122 통과, 실패 0, 미실행 0. 산출물 `artifacts/verification/20261019-233935`.
- 실행 환경: sandbox 기본 권한에서는 `artifacts/verification`, `obj`, `artifacts/license-audit` 쓰기가 거부되어 각 공식 검증을 허용된 저장소 내부 쓰기 권한으로 재실행했다. 재실행은 모두 성공했으며 ACL·시스템 설정은 변경하지 않았다.
- 게시: `eng/publish-win-x64.ps1` PASS. `artifacts/win-x64-singlefile/PDF2HWP.exe` 187,718,118 bytes. `eng/verify-license-assets.ps1` PASS (`LICENSE_ASSETS_VERIFIED`), PDFium DLL provenance/hash, 15개 PDFium 구성요소 고지, NuGet 서명 7개, 게시된 notice/license bundle을 검증했다.
- WPF smoke: 기존 PDF2HWP 프로세스가 없는 것을 확인하고 저장소 내부 격리 LocalAppData 경로로 게시 EXE를 실행했다. 창 제목 `PDF2HWP`, `CloseMainWindow()` 정상 종료, 종료 코드 0. 기존 사용자 프로필을 사용하지 않았다.
- 무결성: `DIAGNOSTIC_ASSETS.csv`의 진단 자산 17개 길이/SHA-256 PASS. sample #23, 두 Golden 참조의 기대 SHA-256 모두 일치. 샘플/Golden은 수정하지 않았다. 문서 변경 후 `git diff --check` PASS.
- 이번 추적 변경: `AGENTS.md`에 영구 작업 재개 규칙 추가, README 테스트 수 수정, 이 핸드오프 갱신. `CHANGELOG.md`, 배포 문서, 개발일지는 수정하지 않았다 (`DEVLOG_AUTO_UPDATE=false`). 기능 코드/의존성은 변경하지 않았다.
- 제한/미완료: 실제 원격 fetch는 검토 차단으로 미수행. Hancom Office 2024 sample #23 수동 검증은 여전히 필요하고 성능 원인은 미확정이다. 전체 한컴 호환성, OCR/Editable/Safe Hybrid/HWP 출력은 선언/지원하지 않는다.
- 다음 정확한 작업: 사용자가 네트워크 Git fetch를 직접 실행하거나 허용된 환경에서 `git fetch origin` 후 `git rev-list --left-right --count HEAD...origin/main`으로 최신 동기화를 확인한다. 원격과 동기화된 후 포맷한다면 `docs/handoff/REFORMAT_RECOVERY.md`의 보호 해시/17자산 manifest 확인과 `pwsh -NoProfile -File eng/verify.ps1`를 새 환경에서 먼저 실행한다. 그 다음 Hancom 수동 진단을 재개한다.
- 교차 기기 준비도 `READY_WITH_WARNINGS`: 저장소 문서/소스/진단 자료는 현재 main과 로컬 origin 추적 ref에 있지만 실제 원격 최신 여부는 fetch가 차단되어 확인되지 않았다. 보호된 사용자 PDF, 개인 앱 설정, Hancom 및 GitHub/Codex 인증은 별도 백업/재인증 항목이다.

## 최신 세션 — PC 포맷 전 Git 보존 및 재개 준비 (2026-10-19)

- 사용자 요청: PC 포맷 후 재개할 수 있도록 상세 핸드오프를 작성하고 필요한 병합·커밋·GitHub push까지 수행한다. 추가 답변으로 진단 파일도 Git에 함께 보존하도록 명시 승인했다. 이전 진단 디렉터리 커밋 제외 지시는 이번 보존 범위에서 변경됐다.
- 저장소 `https://github.com/gim421453-sudo/PDF-TO-HWP.git`, 브랜치 `main`. 시작 HEAD와 fetch 후 origin/main은 모두 `75c99df72c421fc4caa8febe278ef5c0ae3d37f1`, ahead/behind `0 0`. Git fetch는 기본 sandbox의 `.git/FETCH_HEAD` 쓰기 제한으로 한 번 실패했고 승인된 권한으로 재실행해 성공했다.
- 병합 조사: 로컬 feature 브랜치 9개 모두 `git merge-base --is-ancestor <branch> main`이 성공했다. `git branch --no-merged main`은 비어 있고 연결된 feature worktree 8개 모두 clean이다. main에 없는 작업이나 합칠 새 커밋을 발견하지 않았다. 추가 merge/rebase/브랜치 전환은 필요하지 않다. 옛 worktree는 Temp 아래 경로이며 포맷 후 복구할 필요가 없다.
- 보존 범위: 이 핸드오프, `docs/handoff/REFORMAT_RECOVERY.md`, `docs/handoff/DIAGNOSTIC_ASSETS.csv`, `artifacts/compatibility-tests/diagnostic/README.md`, 기존 진단 자산 17개. 자산은 총 633,125바이트이며 파일 내용은 변경하지 않았다. production 소스, 의존성, 설정, AGENTS.md, 보호 원본/Golden/reference, 라이선스 원문은 변경하지 않았다.
- 복구 가이드: **[REFORMAT_RECOVERY.md](REFORMAT_RECOVERY.md)**에 재설치 환경, clone·SHA 확인·빌드·실행·배포 명령, Git 밖 개인 상태, 정확한 진단 재개 절차를 상세히 기록했다. **[DIAGNOSTIC_ASSETS.csv](DIAGNOSTIC_ASSETS.csv)**는 보존 자산 17개의 경로·바이트 길이·SHA-256 원장이다. 포맷 후 먼저 이 원장으로 모든 파일을 확인한다.
- 검증: manifest 17개 해시/길이 기록, HWPX 11개 ZIP 전체 entry 읽기 및 XML/HPF 구문 해석 PASS, PNG 6개 signature PASS, 보호 SHA 3경로 일치. 이 검사는 Hancom 호환성 또는 성능 PASS를 뜻하지 않는다. 기능 변경이 없어 canonical/publish/Hancom GUI 재실행은 NOT RUN이다. 과거 실제 canonical `20261012-140749/test.trx` counters는 이번에 다시 읽어 total/executed/passed 122, failed/notExecuted 0을 확인했다. 원본 로그는 ignored라 이번 push 대상이 아니다.
- 측정 근거 정정: 아래 2026-10-17의 약 1.3~2.2초는 정밀 first-paint 측정값이 아니며, 자동 대기와 일부 도구 호출 시간의 참고값이며 실제 paint 시점과 호출 사이 공백을 분리해 측정하지 못했다. 성능 상한/벤치마크로 사용하지 않는다. 특히 23A/23K의 warm 시도는 기존 창 ID·뷰포트가 유지돼 이미 열린 문서 재활성화일 가능성이 높다. 실제 정상 닫기→재로딩으로 검증된 warm 결과로 간주하지 않는다. 당시 문서 렌더링과 응답 관찰은 보존하되 원인 확정 근거로 확대하지 않는다.
- manual-test 주의: `diagnostic/manual-test/23D-low-resolution-background-manual.hwpx`는 의도치 않은 한글 한 글자 입력 가능성이 있는 forensic 자료다. 원본 23D와 SHA가 다르다. 성능/호환성/저장·재열기 PASS의 근거로 사용 금지. 이번에는 바이트 그대로 보존만 했다.
- 지원/게이트: 현재 실제 출력은 HWPX Visual Fidelity. OCR/Editable/Safe Hybrid/HWP binary/PDF 대 출력 자동 시각 비교는 미구현 또는 미검증이다. `HANCOM_3PAGE_MANUAL_REQUIRED` 유지, `FULL_COMPATIBILITY` 선언 금지. 성능 원인은 미확정이고 현재 증거만으로 production writer를 바꿀 근거가 없다.
- 환경 확인: PowerShell 7.6.5, 기본 .NET SDK 10.0.401, 추가 SDK 8.0.425. WPF target은 net8.0-windows/x64. Hancom Office 2024와 Windows Computer Use 제어는 포맷 후 재설치/정상 접근을 확인한다. 전역 Codex 플러그인과 개인 인증은 저장소 clone만으로 복구되지 않는다.
- 포맷 후 정확한 첫 작업: 아래 복구 가이드 순서대로 clone → main/origin 동기화 확인 → 보호 SHA/진단 manifest 확인 → PowerShell 7·.NET 환경 확인 → `eng/verify.ps1` 실행. 최소 122 tests, 실패 0, skip 0을 새 환경에서 확인한다. 그 뒤 화면 배율·프로세스·열기/정상 닫기 조건을 고정해 23A↔23K 및 필요시 04/15/21/23E/F/G/H/I/J 비교를 재개한다. 원본 #23은 읽기 전용이며 저장하지 않는다.
- Git checkpoint: 보존 커밋 메시지는 `docs: preserve reformat recovery handoff and Hancom diagnostics`. 이 문서의 자기 커밋 SHA는 미리 기록하지 않는다. 커밋·push 후 `git rev-parse HEAD`, `git rev-parse origin/main`, `git rev-list --left-right --count HEAD...origin/main`, `git status --short`로 동기화와 clean을 확인한다. 원격에 예상치 못한 커밋이 생기면 자동 이력 변경/force push하지 않는다.
- 교차 기기 상태 `READY_WITH_WARNINGS`: 이번 보존 커밋이 origin/main에 반영됐는지 최종 Git 확인 후 포맷한다. 소스/프로젝트 스킬/진단 파일은 Git으로 복구 가능하다. 개인 원본 PDF/결과물, `%LOCALAPPDATA%/PDF2HWP`의 설정·최근 파일·이력, Hancom 라이선스, GitHub/Codex 인증·개인 설정은 별도 백업 여부 미확인이다. `.agent-sync/`의 로컬 상태와 ignored 실행 산출물은 이번 보존 대상이 아니다. `docs/recovery/` 사용자 보호 자료는 열람/수정하지 않았다. PC 전체 백업이 완료됐다는 뜻은 아니다.

## 이전 세션 — Hancom 성능 원인 최종 분리 (2026-10-17)

- 목표: 동일한 Hancom Office 2024 프로세스에서 04, 15, 21, 23E, 23H의 first/warm open을 비교하고, 23A 배경 전용 3페이지와 23K 본문 텍스트+배경 3페이지를 비교한다. 보호 원본 #23과 Golden은 열거나 수정하지 않았다.
- 시작/종료 브랜치 `main`, HEAD와 `origin/main` 모두 `75c99df72c421fc4caa8febe278ef5c0ae3d37f1`. 코드, 의존성, 설정, AGENTS.md는 수정하지 않았다. 커밋/푸시/브랜치 변경은 없다.
- Computer Use로 Hancom 2024를 새로 실행해 같은 프로세스 세션에서 순서대로 비교했다. 04, 15, 21, 23E, 23H, 23A, 23K 각각 첫 열기와 재열기를 확인했다. 파일 선택 대화상자에서 Enter 후 첫 화면 캡처까지 관찰 지연은 대체로 약 1.3~2.2초였으며 정밀 타이머 벤치마크는 아니다. 파일 경로 선택/입력 시간은 이 수치에 포함하지 않았다. CPU/메모리 사용률은 측정하지 않았다.
- 관찰 결과: 04 1/1쪽 텍스트, 15 1/1쪽 이미지와 겹친 안내 텍스트, 21 1/1쪽 페이지 배경+본문, 23E 고해상도 1/1쪽, 23H 저해상도 1/1쪽이 모두 빠르게 표시됐다. 손상/복구 경고는 보이지 않았다. 04·21·23A·23K에서 스크롤이 응답했다. 21은 130% 확대에서 배경이 화면 밖으로 잘렸고 회색 영역도 보였으나 확대/뷰포트 관찰이며 문서 손상으로 판정하지 않았다. 빈 문서 시작 화면에 선택된 검은색 `가`가 잠시 보였지만 입력하거나 저장하지 않았고, 열어 본 샘플에는 나타나지 않았다.
- 23A는 배경만 있는 3쪽으로 열렸고 상태 표시줄에 1/3쪽이 표시됐다. 23K는 본문 텍스트와 배경이 함께 보이는 3쪽으로 열렸고 접근성 텍스트에 PAGE 1~3이 확인됐다. 23A와 23K의 first/warm 화면 표시 차이는 관찰 범위에서 크지 않았다. warm 재열기 시 이전 스크롤 위치(23A는 3쪽, 23K는 이전 위치)가 유지되어 첫 화면이 해당 위치에서 보였고, 23K는 위로 스크롤해 1쪽 텍스트와 배경을 다시 확인했다.
- 원인 판단: 이번 세션에서는 과거의 20~30초대 지연이 재현되지 않았다. 1쪽 고/저해상도(23E/23H) 사이의 뚜렷한 차이는 없었고 3쪽 배경 전용(23A)과 본문+배경(23K)도 관찰상 비슷했다. 따라서 이미지 해상도(H3), 본문/layout(H1), 3-section/background(H2) 중 하나를 원인으로 확정할 증거가 없다. Hancom 초기화/캐시/환경 영향도 가능성으로만 남는다. `PERFORMANCE_CAUSE_STILL_UNCLEAR`; 현재 측정만으로 production 코드 수정을 제안하지 않는다.
- 진단 샘플 `artifacts/compatibility-tests/diagnostic/23K-background-plus-text-3page.hwpx`를 새로 만들었다. 23A의 패키지/세 section/page background/ref를 유지하고 원본 #23의 같은 section별 기존 텍스트 run과 lineseg를 적용했다. body `hp:pic`은 없으며 A4 세로, 세 section, manifest 참조, ZIP/XML 구조 검사를 통과했다. 내부 `HwpxPackageInspector`에서 23A와 23K 모두 두 차례 `Pass`였다. 23K SHA-256 `EA03D78AE26BB2A1BFCB3AB352E77ABCC09112A6CB8EABBA43EB36FF3739CA03`. 진단 파일은 미추적 로컬 산출물이며 커밋 대상에 넣지 않는다.
- 보호 확인: 원본 #23 `CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED`, Golden `artifacts/reference-hancom/hancom-minimal-reference.hwpx` `CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D`. 기대 SHA와 일치한다. 원본 #23은 Hancom에서 열지 않았고 저장하지 않았다.
- Git 상태는 추적 파일 변경 없음, `artifacts/compatibility-tests/diagnostic/` 미추적이다. `git diff --check` PASS. AGENTS.md는 영구 운영 규칙만 유지했다. 핸드오프 변경과 새 진단 HWPX는 아직 커밋/푸시하지 않았다.
- 미완료/제한: 표준화한 정밀 초 단위 벤치마크와 CPU 관찰은 하지 않았다. 실제 보호 원본 #23의 Hancom 수동 호환성 검증도 이 작업에 포함하지 않았다. `HANCOM_3PAGE_MANUAL_REQUIRED` 유지, `FULL_COMPATIBILITY` 선언 금지.
- 다음 정확한 작업: 기존 장시간 지연이 재현되면 동일 PC/동일 Hancom 세션에서 화면 배율·첫 화면 위치를 고정하고 first/warm 타이밍 및 CPU를 기록해 비교를 반복한다. 그 전까지 성능만을 이유로 production writer를 변경하지 않는다. 원본 #23 수동 시각 검증은 별도 승인된 보호 절차에 따라 진행한다.
- 교차 기기 준비도 `READY_WITH_WARNINGS`: 핸드오프 수정분과 진단 디렉터리는 미커밋/미추적 상태이며 다른 기기 동기화가 확인되지 않았다.

## 이전 세션 — 진단 문서 정리 (2026-10-17)

- 목표/완료: AGENTS.md의 영구 운영 규칙 정리를 그대로 유지하고, 이 문서의 빈 중복 제목과 최신 재개 순서에 충돌하는 문구만 정리했다. 과거 진단 데이터와 절차 기록은 보존했다. 이번에 편집한 파일은 이 핸드오프뿐이다. Hancom GUI 측정과 빌드/테스트는 NOT RUN이다.
- 브랜치 main, HEAD 29d8640837d13fcb57f858aa8fd8c256d9f4478a. 향후 문서 커밋 후보는 AGENTS.md와 docs/handoff/CURRENT_HANDOFF.md 두 파일뿐이다. git add/commit/push는 하지 않았다. git diff --check PASS. AGENTS.md, 보호 샘플 #23, Golden 및 diagnostic/ 전체 파일은 편집 전후 SHA-256이 같다.
- manual-test 주의: artifacts/compatibility-tests/diagnostic/manual-test/23D-low-resolution-background-manual.hwpx는 사용자 제공 이력상 이전 Computer Use 저장 테스트에서 의도치 않은 한글 한 글자가 입력됐을 가능성이 있다. 원본 diagnostic 23D와 byte-identical이 아니다. 호환성/성능 및 정상 저장/재열기 PASS의 근거로 사용하지 않는다. forensic/reference 목적으로 로컬 보존하며 추가 수정·삭제하지 않는다.
- diagnostic/ 정책: HWPX 샘플, extracted/lowres PNG, manual-test를 포함한 artifacts/compatibility-tests/diagnostic/ 전체는 기존 미추적/로컬 상태로 유지하고 이번 문서 커밋에서 제외한다. .gitignore는 변경하지 않았다. 성능 진단 완료 후 보존/삭제/fixture 편입 여부를 결정한다.
- 다음 정확한 작업: Windows 앱 제어가 가능한 Computer Use와 한글 2024를 준비한 뒤, 동일 Hancom 세션에서 23E highres 1P → 23F highres 2P → 23G highres 3P → 23H lowres 1P → 23I lowres 2P → 23J lowres 3P 순서로 각 파일의 first/warm open을 비교한다. 문서는 저장하지 않는다. 이전 Computer Use 차단 이력과 원인 미확정 상태는 아래 진단 기록을 참조한다. HANCOM_3PAGE_MANUAL_REQUIRED를 유지하며 FULL_COMPATIBILITY를 선언하지 않는다.
- 교차 기기 준비도 READY_WITH_WARNINGS: 두 문서는 추적 중이지만 현재 수정분은 미커밋이며 진단 파일은 미추적이다. 다른 기기 동기화는 확인되지 않았다.

## 이전 세션 — Hancom 렉 3차 성능 비교 (2026-10-15)

- 목표: 한글 2024를 유지한 동일 세션에서 23E→23F→23G→23H→23I→23J를 각각 first/warm 두 번 열어 페이지 수 및 해상도 영향을 비교한다.
- 결과: HANCOM_COMPUTER_USE_BLOCKED. 현재 Computer Use의 cua.getState()는 apps=[]와 브라우저 두 개만 반환했다. getApp/listApps/listWindows는 모두 undefined였다. 요청의 중단 조건에 따라 Windows 앱 제어를 우회하지 않고 측정을 중단했다. Hancom을 실행하거나 문서를 열지 않았으므로 이번 세션의 여섯 파일 first/warm 및 페이지 이동·스크롤·경고·배경·잘림·CPU·Memory·Disk 결과는 전부 NOT RUN이다. Hancom의 FREEZE 또는 손상으로 판정한 것이 아니다.
- 기존 참고값(정밀 측정 아님): 04 first 약 25초 / warm 약 12초, 15 약 20초, 21 약 30초, 23E 약 20초, 23F 약 22초. 이번 동일 세션 측정으로 재검증하지 않았고 현재 결과와 섞어 사용하지 않는다.
- 진단 파일 23E/23F/23G/23H/23I/23J 모두 존재한다. SHA-256 비교로 23G==23A, 23J==23D를 확인했다. 새 샘플 또는 semantic을 만들지 않았다.
- 원인 판정: section scaling, image resolution, page-background semantic, body text는 UNKNOWN. Hancom initialization/cache는 기존 04 first/warm 차이로 조사 후보이나 HIGH/MEDIUM/LOW를 확정할 자료가 부족하다. PERFORMANCE_CAUSE_STILL_UNCLEAR. 측정 없이 production writer 변경 방향을 정하지 않는다.
- 문서 정리: AGENTS.md의 날짜별 현재 저장소 상태 블록을 제거하고 상태/측정은 이 핸드오프에만 기록하도록 영구 운영 규칙을 정리했다. 기존 담당표·보호 경로·승계 정책을 보존했고 수동 검증 전 FULL_COMPATIBILITY 선언 금지 규칙은 유지했다. 이전 상태 내용은 아래 역사 기록에 보존되어 있다.
- 시작/종료 브랜치 main, HEAD 29d8640837d13fcb57f858aa8fd8c256d9f4478a. 코드·의존성·설정·샘플 변경 없음. 문서 변경은 AGENTS.md와 이 핸드오프뿐이며 artifacts/compatibility-tests/diagnostic/는 기존 미추적 상태다. commit/push 또는 브랜치 전환은 하지 않았다. 빌드/테스트 NOT RUN(성능 측정 작업이며 기능 변경 없음).
- 보호 샘플 #23 SHA-256 전/후: CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED. Golden SHA-256 전/후: CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D. 둘 다 기존 기대값 일치. git diff --check PASS.
- HANCOM_3PAGE_MANUAL_REQUIRED 유지. FULL_COMPATIBILITY 선언하지 않음.
- 다음 정확한 작업: Windows 앱 제어를 실제 제공하는 Computer Use 세션에서 한글 2024를 먼저 준비하고 다른 문서를 정상 닫은 뒤, 동일 프로세스에서 23E/F/G/H/I/J 각각 first/warm를 측정한다. 문서 저장 없이 정상 닫고 전체 여섯 파일을 같은 조건으로 다시 측정한다. 완료 후 보호 해시와 Git 상태를 확인하고 이 핸드오프만 갱신한다.
- 교차 기기 준비도 READY_WITH_WARNINGS: AGENTS.md와 핸드오프는 추적 중이지만 수정분을 commit/push하지 않았고 진단 파일은 미추적이므로 다른 기기 동기화는 미확인이다.

## 이전 세션 — Hancom Visual Fidelity 2차 성능 분리 (2026-10-15)

- 목표: 문서 페이지 수와 배경 이미지 해상도에 따른 Hancom Office 2024 표시 지연을 비교한다. 현재 측정은 GUI에서 눈으로 확인한 대략값이며 정밀 벤치마크가 아니다.
- 앞서 완료한 기준 샘플 측정: 04 첫 열기 약 25초, 15 약 20초, 21 약 30초. 앱을 띄워 둔 뒤 04 재열기는 약 12초였다. 당시 손상/복구 경고는 없고 UI는 응답했다. 21은 130% 확대에서 화면 오른쪽이 잘려 보여 문서 손상으로 판정하지 않았다. 이 샘플들의 과거 Hancom PASS 기록은 발견되지 않았다.
- 고해상도 확장 측정: 23E(1페이지)는 약 20초 대기 중 첫 페이지가 표시됐다. 23F(2페이지)는 약 22초 대기 중 첫 페이지가 표시됐고, 2페이지 이동은 약 2.5초였다. 상태 표시줄은 각각 1/1, 1/2였으며 경고 없이 UI가 응답했다. CPU/메모리는 측정하지 않았다. 수치는 표시 확인 시점 기준의 대략값이다.
- 미완료: 고해상도 3페이지 23G와 저해상도 1·2·3페이지 23H/23I/23J의 GUI 비교. 23G는 23A와, 23J는 23D와 각각 바이트 동일한 진단본이므로 해당 짝은 한 파일만 열어도 같은 패키지다. 이번 재시도에서 `cua.getState()`가 앱 목록을 비우고 브라우저만 반환했으며 현재 Computer Use 런타임은 브라우저 API만 제공했다. `cua.listApps`도 사용할 수 없어 Windows Hancom 창에 접근할 수 없었다. 이는 Hancom 열기 실패나 응답 없음 판정이 아니라 제어 기능 미노출이다.
- 이번 재시도 중 문서 저장, Hancom 설정 변경, 프로세스 강제 종료, 코드/의존성/설정 변경은 없었다. 실제 GUI 비교는 미완료이며 원인 가설을 확정하지 않는다.
- 보호 원본 #23 SHA-256은 `CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED`, Golden은 `CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D`로 현재 확인값이 기대값과 일치한다. `23G`/`23A`, `23J`/`23D`의 SHA-256도 각각 동일하다.
- 브랜치 `main`, HEAD `29d8640837d13fcb57f858aa8fd8c256d9f4478a`. 현재 변경 표시는 `AGENTS.md`, `docs/handoff/CURRENT_HANDOFF.md`, 미추적 `artifacts/compatibility-tests/diagnostic/`이다. 코드 변경, 커밋, 푸시는 없다. 진단 파일이 미추적이므로 교차 기기 동기화는 미확인 (`READY_WITH_WARNINGS`).
- 상태: `HANCOM_3PAGE_MANUAL_REQUIRED` 유지. `FULL_COMPATIBILITY` 선언 금지.
- 다음 단계: Computer Use가 Windows 네이티브 앱을 노출하는 세션에서 Hancom을 준비하고, 23G(또는 바이트 동일 23A) 뒤 23H, 23I, 23J(23D와 동일)를 열어 페이지 이동/스크롤/경고/첫 표시를 기록한다. 각 문서는 저장하지 않고 정상 종료한다. 이후 H1~H4 가설을 비교하고 보호 샘플 #23과 Golden 해시를 재확인한다.

## 이전 세션 — Hancom sample #23 렉 원인 격리 (2026-10-12)

- 목표: 보호 샘플 #23과 Golden을 보존하면서 한컴 지연 원인 확인용 비교 샘플을 만든다. 브랜치 `main`, 시작/종료 HEAD `29d8640837d13fcb57f858aa8fd8c256d9f4478a`. 코드, 의존성, 설정은 변경하지 않았고 커밋/푸시는 하지 않았다.
- 원본 #23은 읽기 전용으로 검사했다. 세 section 모두 A4 세로 `59528×84189` HWPUNIT, section별 `hp:p=1`, `hp:run=2`, `hp:t=1`, `hp:pic=0`이다. 본문 텍스트는 각각 `PAGE 1 / P1 TL / P1 TR / P1 CENTER / P1 BL / P1 BR` 대응 문자열이며 세 배경 PNG는 모두 `1653×2338`, 총 압축 전 이미지 119,426바이트다.
- `artifacts/compatibility-tests/diagnostic/23A-background-only.hwpx`: 기존 `HwpxImagePackageWriter.WritePageBackgroundsAsync` 경로에서 생성한 검증된 최소 section XML만 원본 패키지의 section0~2에 적용했다. 본문 텍스트/lineseg를 제거했으며 원본 패키지의 다른 항목의 압축 해제 내용, `pagePr`, header, manifest, 배경 PNG와 background refs는 보존했다. 원본과 내부 ZIP 항목 내용 비교 시 달라진 항목은 section0~2 XML뿐이다. ZIP 압축 스트림은 재생성됐다.
- `artifacts/compatibility-tests/diagnostic/23B-current-clone.hwpx`: 원본을 다른 이름으로 복제한 byte-identical 대조군이다. 현재 background writer는 본문 텍스트를 제거하므로 원본 텍스트와 배경을 함께 재생성할 검증 경로가 없어, 보존 우선으로 정확 복제했다.
- `23C-single-section-3pages.hwpx`는 만들지 않았다. 현재 writer는 입력 페이지마다 section을 만들고 단일 section 내 서로 다른 세 logical page 배경을 만드는 검증된 semantic/API가 없다. body-anchored full-page picture의 기존 rejected path는 사용하지 않았다. 판정: `NOT_SAFE_TO_GENERATE`.
- `artifacts/compatibility-tests/diagnostic/23D-low-resolution-background.hwpx`: 23A와 같은 section XML/기타 패키지 구조를 유지하고 배경 PNG 3개만 `636×900`으로 교체했다. 23A와 압축 해제 ZIP 항목 내용 비교 시 달라진 항목은 BinData/image0~2.png뿐이며 pagePr는 같다.
- 자동 검증: 원본, 23A, 23B, 23D 전부 ZIP 전체 entry 읽기, XML parse, content.hpf manifest/spine refs, section 및 pagePr, background imgBrush/ref/BinData 존재, no body `hp:pic`, internal `HwpxPackageInspector` 2회 재검사에서 PASS. 실제 Hancom 열기/재열기는 하지 않았다.

| 대상 | Sections/논리 페이지 | 본문 hp:t | hp:pic | 배경 | PNG 해상도 | HWPX 크기 | 압축 전 이미지 바이트 | 내부 검사 |
|---|---:|---:|---:|---:|---|---:|---:|---|
| 원본 #23 | 3/3 | 3 | 0 | 3 | 1653×2338 | 62,956 | 119,426 | PASS |
| 23A | 3/3 | 0 | 0 | 3 | 1653×2338 | 66,409 | 119,426 | PASS |
| 23B | 3/3 | 3 | 0 | 3 | 1653×2338 | 62,956 | 119,426 | PASS |
| 23C | 생성 안 함 | — | — | — | — | — | — | `NOT_SAFE_TO_GENERATE` |
| 23D | 3/3 | 0 | 0 | 3 | 636×900 | 30,469 | 37,245 | PASS |

- 보호 원본 #23 SHA-256은 작업 전후 `CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED`, Golden은 `CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D`로 기존 값과 같다. `HANCOM_3PAGE_MANUAL_REQUIRED` 유지. `FULL_COMPATIBILITY` 선언 금지.
- 원인 가설은 Hancom 수동 비교 전까지 미확정이다. 첫 확인 후보는 H3(이미지 디코딩)다. 원본 세 장은 약 11.59M 픽셀, 23D는 약 1.72M 픽셀로 약 85% 감소한다. 23A와 23D는 PNG만 달라 H3를 비교한다. 23A와 원본/23B의 차이는 section XML뿐이며 본문 테스트 텍스트, lineseg, run 구조가 함께 제거되므로 23A가 빨라도 H1(본문/layout)과 section XML 차이를 완전히 분리하지는 못한다. 세 샘플이 모두 비슷하게 느리면 3-section/background 구조(H2) 또는 Hancom 반응(H4)을 더 조사한다. 내부 검사 PASS는 한컴 호환성/성능 PASS를 의미하지 않는다.
- 다음 단계: Hancom에서 `23D-low-resolution-background.hwpx` → `23A-background-only.hwpx` → `23B-current-clone.hwpx` → 보호 원본 #23 순으로 열어 체감 등급(`FAST`, `SLIGHT_DELAY`, `SLOW`, `VERY_SLOW`, `FREEZE`), 첫 페이지 표시/스크롤/페이지 이동/저장/종료/재열기, 손상 경고, 페이지 수/배경 유지, CPU 지속 여부를 기록한다. 샘플을 저장하지 않는다. C는 생성되지 않아 열지 않는다. 결과에 따라 H1~H4를 좁히고 그 전까지 게이트를 유지한다.
- `git status`: `docs/handoff/CURRENT_HANDOFF.md` 수정, `artifacts/compatibility-tests/diagnostic/` 미추적. 소스와 AGENTS.md 변경은 없다. 산출물과 핸드오프는 커밋하지 않아 교차 기기 동기화는 확인되지 않았다 (`READY_WITH_WARNINGS`).

## Project

- 저장소: PDF2HWP (노트북 PDF-TO-HWP), Codex 담당. Windows x64 WPF / .NET 8, PDF2HWP.sln.
- 현재 지원 출력은 HWPX Visual Fidelity다. HWP 바이너리 출력, OCR, Editable 재구성, Safe Hybrid, PDF 대 결과물 비교는 미구현이다.
- 현재 브랜치는 main이다. 작업 시작 HEAD는 95e0c1505d4a483d96e3b8acbebd7e71a7952d4a였고, blocker 수정 commit은 `fee8e0a16a3011702422819e3400449840ebdaf7`이다. origin/main은 cd09492a0c50d46c8d3e727bad6f8cb050bc8491이며, push는 하지 않았다.

## 라이선스 검증 blocker 수정 (2026-10-12)

- 목표: 라이선스 텍스트의 줄바꿈만 canonical 비교로 허용하고, 바이너리 및 provenance 해시 검증을 그대로 유지한다.
- 검증 로직 변경 파일은 `eng/verify-license-assets.ps1`이다. `Get-RawSha256`와 `Get-CanonicalTextSha256`를 분리했다. canonical 경로는 엄격한 UTF-8로 읽고 CRLF와 CR만 LF로 바꾼 뒤 BOM 없는 UTF-8 바이트로 SHA-256을 계산한다. 공백, 탭, 빈 줄, 문장, 대소문자, Unicode 문자는 정규화하지 않는다. 원시 SHA가 같으면 더 강한 byte-exact 일치로 통과해 비 UTF-8 고지 파일을 변환하지 않는다.
- PDFium 공식 archive, attestation digest, nupkg 내부 PDFium DLL, release/project PDFium DLL은 계속 raw byte SHA-256 exact 검증이다. GitHub attestation 서명 검증과 NuGet 서명 검증도 유지했다.
- 자체 회귀 검사 `LICENSE_TEXT_NORMALIZATION_SELF_TESTS_PASS`: `A\r\nB\r\n` 대 `A\nB\n` canonical 일치, `B` 대 `C` 내용 변경 canonical 불일치, 바이너리 1바이트 변경 raw hash 불일치를 확인했다.
- 공식 PDFium archive의 추출 `abseil.txt` raw SHA-256은 `F54FFF0B905DF5B3464527C652A30E903B172D6DCAB4D89B5E6F105D5E4A4603`, 저장소 보존본 raw SHA-256은 `C79A7FEA0E3CAC04CD43F20E7B648E5A0FF8FA5344E644B0EE09CA1162B62747`이다. 양쪽 canonical SHA-256은 `C79A7FEA0E3CAC04CD43F20E7B648E5A0FF8FA5344E644B0EE09CA1162B62747`로 같다. 공식본은 CRLF 203개, 보존본은 LF 203개다. 다른 PDFium 텍스트 자산의 EOL 차이도 canonical 비교에서 통과했고, 내용 차이는 없다.
- 방금 publish한 산출물을 대상으로 `eng/verify-license-assets.ps1` PASS: `LICENSE_ASSETS_VERIFIED`, PDFium 라이선스 15개, NuGet 서명 검증 7개, PDFium GitHub attestation 검증 성공.
- `eng/verify.ps1` 최종 PASS: `artifacts/verification/20261012-140749`, SDK 10.0.401, Restore 0 / Release Build 0 / Test 0, 122/122 통과, 실패 0, 건너뜀 0. 샌드박스 안의 두 실행은 testhost 연결 시간 초과로 케이스 실행 전 중단됐으나 샌드박스 밖 재실행은 통과했다.
- `eng/publish-win-x64.ps1` PASS (`RuntimeFrameworkVersion=8.0.27`), 산출물 `artifacts/win-x64-singlefile/PDF2HWP.exe`, 187,718,118 bytes. publish 구성을 바꾸지 않았으므로 직전 WPF GUI 스모크 PASS(창 표시, 제목 `PDF2HWP`, 정상 종료)를 재사용했다.
- 보호 샘플 #23 SHA-256 `CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED`, Golden SHA-256 `CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D`; 모두 추적 상태이며 변함없다. 한컴 수동 검증은 하지 않았고 `HANCOM_3PAGE_MANUAL_REQUIRED`를 유지한다.
- AGENTS.md의 이전 push 검증 상태 diff는 일회성 기록이므로 해당 hunk만 기존 내용으로 되돌렸다. 현재 AGENTS.md diff는 없다. 보호 라이선스 원문, 기능 코드, 의존성은 수정하지 않았다.
- `git diff --check` PASS. 현재 판정은 `PUSH_READY`; 로컬 blocker 수정 commit `fee8e0a16a3011702422819e3400449840ebdaf7`을 만들었고 push하지 않았다.

### 다음 단계

1. 현재 재개 절차는 최신 세션 섹션을 따른다: 동일 Hancom 세션에서 23E → 23F → 23G → 23H → 23I → 23J 순서로 각 파일의 first/warm open을 비교한다. 23D → 23A → 23B → 원본 #23 순서는 위의 과거 진단 계획 기록이며 최신 재개 순서가 아니다. 각 샘플을 저장하지 않으며 `HANCOM_3PAGE_MANUAL_REQUIRED`를 유지한다.
2. 진단 결과로 원인이 좁혀진 뒤 별도 작업에서 수정 방향을 결정한다. push는 사용자 요청 후 진행한다.

## 목표 및 완료 작업

목표: 다섯 후속 개발 브랜치를 관계 조사, 위험 수정, 정적 검토, 테스트 후 main에 통합한다.

### 브랜치 관계 및 통합

공통 분기 기준은 cd09492a0c50d46c8d3e727bad6f8cb050bc8491이다. 다섯 브랜치는 각자 기준 커밋의 직접 자식이며 서로의 커밋을 포함하지 않은 독립 브랜치다. 소스 변경 파일은 겹치지 않았다. AGENTS.md와 docs/handoff/CURRENT_HANDOFF.md가 공통 문서 충돌 지점이었고, CHANGELOG.md도 여러 브랜치에서 수정됐다. 공통 문서는 최종 통합 상태로 정리하고 CHANGELOG 항목은 모두 보존했다.

| 작업 | 브랜치 커밋 | main 병합 커밋 | 결과 |
|---|---|---|---|
| P2-5 PDF SHA 캐시 | ba06748 | ae887f7 | 병합 및 검증 완료 |
| P2-6 안전 출력 예약 | d3ed42e | a861dc4 | 병합 및 검증 완료 |
| P3 임시 작업공간 | c8f10b3 | ef53763 | 병합 및 검증 완료 |
| P3 HWPX-only 문구 | e39474a | 13fe1ac | 병합 및 검증 완료 |
| Hancom 수동 게이트 | 9270ca3 | 6c701c7 | 문서 변경을 포함한 병합 커밋 |

통합 순서는 P2-5 → P2-6 → P3 임시 작업공간 → P3 출력 문구 → Hancom 수동 게이트였다. 예상된 공통 문서 충돌만 있었고 소스 코드 충돌은 없었다.

### 변경 파일

- P2-5: src/Pdf2Hwp.Infrastructure/PreviewThumbnails.cs, tests/Pdf2Hwp.Tests/AutomationExpansionTests.cs.
- P2-6: tools/Pdf2Hwp.CompatibilitySampleGenerator/Program.cs, src/Pdf2Hwp.Infrastructure/CompatibilityOutputReservation.cs, tests/Pdf2Hwp.Tests/CompatibilityOutputReservationTests.cs.
- P3 임시 작업공간: src/Pdf2Hwp.Infrastructure/ConversionJobService.cs, tests/Pdf2Hwp.Tests/ConversionJobServiceTests.cs, docs/application-architecture.md.
- P3 출력 문구: src/Pdf2Hwp.App/MainWindow.xaml, src/Pdf2Hwp.App/Pdf2Hwp.App.csproj.
- 문서 동기화: AGENTS.md, CHANGELOG.md, docs/handoff/CURRENT_HANDOFF.md. 의존성, 샘플 #23, Golden, docs/recovery는 변경하지 않았다.

### 위험 수정과 검토

- P2-5: JobRenderCache의 SHA-256 재사용 지문에 파일 길이, 마지막 쓰기 시각, Windows GetFileInformationByHandleEx의 ChangeTime을 포함했다. 신뢰할 변경 시각을 읽지 못하면 캐시된 SHA를 재사용하지 않고 다시 계산한다. 회귀 테스트는 같은 PDF 경로·길이·LastWriteTime을 유지한 채 PDF 본문만 변경하고, 새 SHA와 새 렌더를 확인한다. 현재 Windows에서는 변경 후에도 캐시 항목이 유지되는 것을 확인했다.
- P2-6: CompatibilityOutputReservation이 출력 폴더 내 표식을 FileMode.CreateNew로 획득하고 보유한 동안 생성기를 실행하도록 했다. 같은 경로 동시 예약 테스트는 한 실행만 성공하고 다른 실행은 IOException으로 실패하며, 기존 파일과 부분 파일 부재를 확인한다. 실제 샘플 생성기는 보호 자료를 덮어쓸 가능성이 있어 실행하지 않았다.
- 임시 작업공간: ConversionJobService에 IConversionWorkspaceFactory 주입 지점을 추가해 실제 ConversionWorkspaceFactory를 사용하는 테스트를 작성했다. 정상 완료, 취소, 렌더 실패, 검증 실패, 게시 실패에서 workspace와 .active 표식 정리, 최종/부분 출력 상태, 다음 작업 성공, 다른 job 임시 폴더 보존을 확인했다.
- 출력 형식: MainWindow.xaml의 부제와 Pdf2Hwp.App.csproj Description이 PDF → HWPX Visual Fidelity 지원 상태를 표시한다. 형식 UI도 HWPX이며 HWP 바이너리 출력 기능은 변경하지 않았다. 정적 검토와 전체 빌드를 통과했다.
- Hancom: 샘플 #23 수동 열기는 수행되지 않았으며 HANCOM_3PAGE_MANUAL_REQUIRED 상태다. 수동 한컴 검증 전 FULL_COMPATIBILITY를 선언하지 않는다.

## 검증 결과

모든 eng/verify.ps1 실행에서 Restore, Release Build, Test가 PASS했다. SDK는 10.0.401, VSTEST_CONNECTION_TIMEOUT=300이었다.

| 범위 | 산출물 | 테스트 | 결과 |
|---|---|---:|---|
| P2-5 브랜치 | artifacts/verification/20261012-015221 | 115/115 | PASS, 실패 0, 건너뜀 0 |
| P2-6 브랜치 | artifacts/verification/20261012-014955 | 116/116 | PASS, 실패 0, 건너뜀 0 |
| Hancom 브랜치 | artifacts/verification/20261012-015303 | 114/114 | PASS, 실패 0, 건너뜀 0 |
| 출력 문구 브랜치 | artifacts/verification/20261012-015243 | 114/114 | PASS, 실패 0, 건너뜀 0 |
| 임시 작업공간 브랜치 | artifacts/verification/20261012-015027 | 119/119 | PASS, 실패 0, 건너뜀 0 |
| P2-5 병합 후 | artifacts/verification/20261012-015916 | 115/115 | PASS, 실패 0, 건너뜀 0 |
| P2-6 병합 후 | artifacts/verification/20261012-020048 | 117/117 | PASS, 실패 0, 건너뜀 0 |
| 임시 작업공간 병합 후 | artifacts/verification/20261012-020148 | 122/122 | PASS, 실패 0, 건너뜀 0 |
| 출력 문구 병합 후 | artifacts/verification/20261012-020246 | 122/122 | PASS, 실패 0, 건너뜀 0 |
| Hancom 병합 후 | artifacts/verification/20261012-020338 | 122/122 | PASS, 실패 0, 건너뜀 0 |
| 최종 main | artifacts/verification/20261012-020423 | 122/122 | PASS, 실패 0, 건너뜀 0 |
| 라이선스 blocker 수정 후 main | artifacts/verification/20261012-140749 | 122/122 | PASS, 실패 0, 건너뜀 0 |

다섯 feature worktree와 각 병합 상태에서 git diff --check를 실행해 모두 PASS했다. 보호 파일 변경은 없다.

## 보호 자료 및 검증 게이트

- 보호 샘플 #23: artifacts/compatibility-tests/23-visual-fidelity-a4-portrait-3pages-e2e.hwpx. SHA-256 CEF60905336D3AF0B1E2D308D54D16764B4CBF10DA90D1FAF06E26C1CD6D7DED. 이번 push 직전 검사에서도 기존 값과 일치했다.
- Golden 참조: artifacts/hwpx-diff/20260909-020850/golden-hancom-minimal-reference.hwpx. SHA-256 CE7D9151F38FAA90C32C7D7A11C866EE81FA478FC2963A236194A8DDCCF69F4D. 이번 push 직전 검사에서도 Git 변경 표시가 없고 해시가 기존 값과 일치했다.
- docs/recovery/의 추적 파일은 열람·수정하지 않았다. CompatibilitySampleGenerator는 실행하지 않았다.
- 최신 `eng/verify-license-assets.ps1` 실행은 `LICENSE_ASSETS_VERIFIED`로 통과했다. 이전 `abseil.txt` raw SHA 불일치는 공식본 CRLF와 저장본 LF 차이였으며 canonical 내용은 동일하다. 현재 검증은 이를 명시적으로 진단하고 통과시킨다.

## 남은 확인 및 알려진 문제

- Hancom Office 2024에서 보호 샘플 #23을 실제로 열어 페이지 수와 렌더 결과를 확인하는 수동 검증은 NOT VERIFIED다. 이전 시도는 Computer Use helper 초기화 오류로 중단됐으므로 수동 검증 후 게이트 상태를 별도로 갱신해야 한다.
- 최종 게시 EXE의 WPF GUI 스모크는 창 표시, 제목, 정상 종료까지 확인했다.
- 비정상 프로세스 종료로 임시 작업공간이 남을 수 있으며, 앱 시작 시 marked workspace stale cleanup이 처리하는 구조다. 이번 테스트는 정상 서비스 종료의 finally 정리 경로를 검증했다.
- HWPX inspector의 모든 섹션별 배경 리소스 연결을 깊게 확인하는 범위, UI의 회전/크롭 조작 노출, 추적 진단 파일 run.err/run.out/section18.xml 정리는 이 작업에 포함되지 않았다.
- `HANCOM_3PAGE_MANUAL_REQUIRED`가 남아 있다. 실제 한컴 확인 전까지 `FULL_COMPATIBILITY`를 선언하지 않는다. 라이선스 감사는 현재 통과했고 보호 파일은 변경하지 않았다.

## 통합·라이선스 작업 당시 다음 단계 (과거 기록)

1. 이번 라이선스 검증 수정과 핸드오프를 로컬 main에 commit한다. Git push는 하지 않았다.
2. Computer Use helper 복구 후 샘플 #23을 읽기 전용으로 열고 저장하지 않는다. 열기 전·후 SHA-256을 비교하고 실제 페이지 렌더를 기록한다. 실패하면 HANCOM_3PAGE_MANUAL_REQUIRED를 유지한다.
3. 원격 동기화는 사용자 요청 후 진행한다. 현재 origin/main은 cd09492이며 로컬 main에 후속 브랜치 병합과 문서 동기화가 있다.
4. 이후 별도 작업에서는 HWPX inspector의 섹션별 리소스 검증과 UI에서 회전/크롭 편집을 노출할지 우선순위를 정한다.

## 환경 및 교차 기기 상태

- Windows x64, .NET SDK 10.0.401로 최종 Restore/Release Build/Test를 검증했다. 저장소의 기본 앱 대상은 .NET 8이다.
- PowerShell 7.6.5에서 `eng/verify.ps1`을 실행했다. 샌드박스 안에서는 testhost 연결 시간 초과가 났고 샌드박스 밖 실행에서 통과했다.
- 로컬 main에 blocker 수정 commit `fee8e0a16a3011702422819e3400449840ebdaf7`이 포함됐다. origin/main은 cd09492이며 push하지 않았다. push 검증 상태는 PUSH_READY다. 한컴 수동 검증이 남아 있어 교차 기기 상태는 READY_WITH_WARNINGS다.
- 비밀값이나 .env 내용은 기록하지 않았다.
