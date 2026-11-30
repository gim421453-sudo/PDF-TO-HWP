# Microsoft Store MSIX 준비 (미검증)

기존 `eng/publish-win-x64.ps1`의 self-contained 단일 EXE와 `artifacts/win-x64-singlefile/` 배포는 유지한다. Store는 별도의 `src/Pdf2Hwp.StorePackage/Pdf2Hwp.StorePackage.wapproj`를 사용한다. Windows 10 2004 이상, x64만 대상으로 한다. 일반 빌드에서 패키징 프로젝트는 자동 빌드하지 않는다. Visual Studio의 Windows Application Packaging Project/DesktopBridge 구성요소, MSBuild, Windows SDK가 필요하다. 설치는 사용자가 직접 한다. 이 구성은 실제 MSIX 빌드로 아직 확인되지 않았다.

## Partner Center 식별값

앱 이름을 예약한 뒤 Partner Center > Product identity에서 Package/Identity/Name, Package/Identity/Publisher, PublisherDisplayName을 확인하여 `src/Pdf2Hwp.StorePackage/Package.appxmanifest`의 각각 `Identity/@Name`, `Identity/@Publisher`, `Properties/PublisherDisplayName`에 정확하게 입력한다. 예약한 앱 이름도 Store 등록 정보와 `DisplayName`이 맞는지 확인한다. 현재 값은 명시적 PLACEHOLDER이며 제출 불가다. 계정 비밀번호나 토큰은 기록하지 않는다.

## 버전과 패키지

Store 패키지 버전은 EXE의 0.1.0과 별도로 manifest의 `Identity/@Version`에서 관리하며 초기값 1.0.0.0이다. 예: 1.0.0.0 → 1.0.1.0 → 1.1.0.0 → 2.0.0.0. 각 구성요소는 0~65535, 첫 숫자는 0이 아니어야 하며 마지막 숫자는 0이다. 업데이트는 기존 패키지보다 높아야 하므로 제출 이력을 사람이 확인한다.

정식 PNG 세 개를 `src/Pdf2Hwp.StorePackage/Assets/`에 준비하고 `pwsh -NoProfile -File eng/package-store-msix.ps1`을 실행한다. 이 스크립트는 Visual Studio MSBuild와 DesktopBridge, Windows SDK 도구를 확인하고 identity·버전·자산 누락을 거부한다. 빌드 결과 단일 `.msix` 검증을 시도하며 다른 형식은 자동 통과하지 않는다. 실제 Store용 산출물 및 패키지 내부 경로는 도구가 설치된 환경에서 검증해야 한다. `pwsh -NoProfile -File eng/verify-store-package.ps1 -PackagePath <파일>`로 재검사한다. 검사 PASS는 Store 제출 승인이 아니다. 다른 장치에 직접 설치할 때 필요한 서명은 별도 문제이며, Microsoft Store 제출 패키지는 Store가 서명을 교체한다.

WACK_NOT_RUN: Windows App Certification Kit을 설치한 환경에서 공식 도구로 생성된 패키지를 검사하고 결과를 보관한다. 테스트용 인증서 설치나 개발자 모드 변경을 자동화하지 않는다.

공식 근거: [Visual Studio 데스크톱 패키징](https://learn.microsoft.com/en-us/windows/msix/desktop/desktop-to-uwp-packaging-dot-net), [Store 패키지 버전과 서명](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/package-version-numbering?pivots=store-installer-msix).

### WACK 실행 경로

WACK가 이 기기의 Windows SDK 경로에서 발견됐으나 실제 패키지가 없어 실행하지 않았다. [Microsoft WACK 지침](https://learn.microsoft.com/en-us/windows/uwp/debug-test-perf/windows-app-certification-kit)에 따라 격리된 시험 기기의 활성 사용자 세션 및 관리자 명령 창에서 아래 경로를 검토한다. 시험은 패키지 설치·실행 및 환경 조건을 수반할 수 있으므로 현재 시스템 설정을 자동 변경하지 않는다.

```powershell
& "${env:ProgramFiles(x86)}\Windows Kits\10\App Certification Kit\appcert.exe" test -appxpackagepath <패키지경로> -reportoutputpath <보고서경로>
```

## Phase 2A gates

- `eng/verify.ps1`는 TRX 결과 파일과 카운터를 검사한다. 실행 122개 미만, 실패·미실행·skip, 결과 누락 또는 잘못된 XML은 실패다. 각 dotnet 명령은 180초 제한을 두며, 앱 제어 정책이 testhost를 차단한 경우 `TEST_EXECUTION_BLOCKED`를 기록한다.
- `eng/verify-license-assets.ps1`는 publish deps에 포함된 Core와 WindowsDesktop runtime pack의 실제 버전이 각 보존 notice 디렉터리 버전과 같은지 검사한다. 불일치는 `RUNTIME_LICENSE_BUNDLE_MISMATCH`다. Release win-x64에서는 감사된 버전과 고지 자료를 중앙 정책에 함께 고정한다.
- 현재 Release deps는 Core/Desktop `8.0.34`; 프로젝트에 `RuntimeFrameworkVersion` pin이 없고, win-x64 self-contained restore가 현재 선택 가능한 servicing runtime pack을 선택했다. 이전 8.0.27에서 변경된 정확한 시점은 현재 저장소 이력만으로 확인되지 않는다. Store package가 동일 앱 프로젝트를 참조하므로 별도 runtime 정책이 없다면 같은 SDK/restore 선택을 예상하지만 실제 MSIX로 검증하지 않았다.
- 당시 비교에서 옵션 A는 최신 servicing 수정과 장기 유지에 유리하고 옵션 B는 8.0.27 재현성을 유지하지만 보안 수정이 누락될 수 있다고 기록했다. Phase 2B에서 실제 publish runtime 8.0.34를 재확인하고 그 공식 package signature, hash, 원문 license/notice를 감사·보존했다. `Directory.Build.props` Release + win-x64 조건 pin은 8.0.34이며 EXE 및 MSIX build script가 같은 값을 전달한다. 다만 .NET 8은 2026-11-10 지원 종료되어 Store 출시 blocker다. 지원되는 LTS로 target migration한 후 재감사해야 한다.
- 패키징 도구가 없어 사용자 환경 설치 전까지 빌드는 `STORE_PACKAGING_TOOLS_MISSING`. Visual Studio Installer의 `Windows Application Packaging Project` 구성요소와 Windows 10/11 SDK의 MakeAppx, SignTool, Windows App Certification Kit이 필요하다. 설치 명령은 실행하지 않는다.
- 개인정보 공개 HTTPS URL과 실제 지원 연락처가 없어 `PRIVACY_POLICY_URL_REQUIRED`, `SUPPORT_CONTACT_REQUIRED`.

## Runtime audit (2026-11-29)

Release win-x64 runtime is pinned through root `Directory.Build.props` to 8.0.34 only when Configuration=Release and RuntimeIdentifier=win-x64. Existing `net8.0` target frameworks are unchanged. Ordinary Debug builds are unaffected. Both the general EXE publish command and Store packaging project pass the same audited runtime property. The EXE and its license bundle were built and verified; actual MSIX runtime content remains unverified because DesktopBridge tooling is missing. Runtime update order: verify Microsoft support status → obtain official packages and verify signatures → preserve exact LICENSE/NOTICE and hashes → change central pin → run full regression → publish and license verification.

NuGet packages audited: `Microsoft.NETCore.App.Runtime.win-x64/8.0.34` and `Microsoft.WindowsDesktop.App.Runtime.win-x64/8.0.34`; `dotnet nuget verify --all` reports Microsoft author and NuGet.org repository signatures. Exact nupkg and license hashes are listed in `THIRD_PARTY_NOTICES.md`. WindowsDesktop nupkg includes LICENSE but no separate third-party notice. .NET 8.0.34 is the latest .NET 8 servicing patch published 2026-11-10, but .NET 8 support ended the same date. This is a Store release blocker; no target framework migration is performed here. Review current support and security policy before release.

## Phase 2C: .NET 10 and MakeAppx fallback

The current targets are `net10.0` for shared projects and `net10.0-windows` for WPF. `Directory.Build.props` pins `10.0.15` only for Release `win-x64`. `global.json` and CI both pin SDK 10.0.404 with SDK roll-forward disabled. SDK and runtime patch numbers are independent: publish/license gates require runtime 10.0.15. Do not let SDK 11 be selected for repository builds. Runtime support is active LTS through 2028-11-14. The exact signed packages, SHA-256 values, original notices, and the archived .NET 8 audit are listed in `THIRD_PARTY_NOTICES.md`.

`eng/package-store-msix.ps1` remains the WAP/DesktopBridge route. It is not available on the current machine because the Visual Studio `Windows Application Packaging Project` component is missing. `eng/package-store-msix-manual.ps1` is the Windows SDK fallback: it uses the same `Package.appxmanifest`, final publish directory and audited runtime/license bundle, then calls x64 MakeAppx with semantic validation enabled. It omits `/nv`, uses a fresh output directory, verifies the resulting `.msix`, and creates a `.msixupload` containing that package. Microsoft accepts `.msix` uploads but recommends `.msixupload`; the manual upload currently omits `.appxsym`, so Partner Center crash-symbol analytics will be unavailable. Store identity, final images, public privacy URL and support contact are still missing; therefore the script currently fails its preflight and no package is produced. Neither path signs with a local test certificate; Store signing occurs after submission, while local installation needs a trusted test signature.

| 항목 | WAP/DesktopBridge | 수동 MakeAppx |
|---|---|---|
| 필요한 도구 | Visual Studio MSBuild + Windows Application Packaging Project + Windows SDK | Windows SDK x64 MakeAppx + 기존 self-contained publish |
| 입력/재현성 | WAP manifest와 MSBuild 프로젝트 설정 | 같은 manifest와 결정된 게시 폴더를 새 staging 디렉터리에 복사 |
| 의존성/고지 | ProjectReference 및 `licenses/third-party` 콘텐츠 복사 | 동일 게시 출력 전체를 포함하고 검증된 현재 runtime 고지 경로를 확인 |
| 검증 | DesktopBridge 빌드, `verify-store-package.ps1`, WACK 별도 | MakeAppx semantic validation(기본 활성), 동일 package verifier, WACK 별도 |
| Partner Center | MSIX와 MSIXUPLOAD 생성 흐름에 적합 | 직접 MSIX 가능, 스크립트가 MSIXUPLOAD도 만들지만 symbols 미포함 |
| 서명/로컬 설치 | Store 제출은 Store 서명; 로컬 설치는 테스트 서명이 필요 | 동일. 이 경로는 인증서를 만들거나 신뢰 저장소에 넣지 않음 |

권장: WAP을 프로젝트 기준 경로로 유지하고, 현재처럼 DesktopBridge가 없는 환경에서는 동일 입력을 사용하는 MakeAppx 경로를 대체 수단으로 사용한다. 실제 identity와 assets를 받기 전까지 두 스크립트 모두 제출용 package PASS를 낼 수 없다. .NET 10 target migration Restore/Build 및 일반 EXE publish/license 검증은 통과했지만 전체 테스트가 App Control에 의해 차단되어 migration은 부분 검증 상태다. .NET 10 breaking change 안내에서 WPF의 비어 있는 Grid 정의와 잘못된 DynamicResource 사용을 확인했다. 현재 XAML Grid는 행/열을 선언하고 DynamicResource 참조는 없으며 컴파일은 통과했다. 단 single-file native loading, PDFium/SkiaSharp, 실제 WPF 변환 및 packaged execution은 GUI/MSIX 실행 검증이 남아 있다.

공식 참고: [.NET 지원 정책](https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core), [.NET 10 다운로드와 SDK/runtime](https://dotnet.microsoft.com/en-us/download/dotnet/10.0), [.NET 10 호환성 변경](https://learn.microsoft.com/en-us/dotnet/core/compatibility/10), [MakeAppx 패키징](https://learn.microsoft.com/en-us/windows/msix/package/create-app-package-with-makeappx-tool), [Partner Center 패키지 업로드](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msix/upload-app-packages).

## Phase 2D: Windows CI preparation

`.github/workflows/windows-store-verification.yml` is manual-only and calls `.github/workflows/verify-dotnet10.yml`. A resolver validates `target_ref=feat/store-msix` before checkout and resolves one exact commit SHA for the three independent Windows 2025 jobs. Each job checks out that SHA, compares actual HEAD, and records `TESTED_COMMIT`. The jobs perform canonical restore/build/test and protected-asset checks; single-file publish and license/provenance verification; and direct/transitive NuGet audits for every solution `.csproj` and declared TFM. The DesktopBridge `.wapproj` is excluded because it has no NuGet package graph; the app project it references is audited separately. The NuGet audit checks the app's PDFium, PDFtoImage, PdfPig and SkiaSharp packages. It does not claim to query runtime pack advisories: runtime 10.0.15 freshness is checked against Microsoft's .NET release metadata and the published runtime/license is checked independently. The RID selector `net10.0-windows/win-x64` is omitted because local .NET 10 CLI testing returned a JSON `problems` error even with process exit 0. GitHub Actions are pinned to full commit SHAs. Workflow permissions are limited to `contents: read`; only the license verification step receives `GH_TOKEN: ${{ github.token }}` for GitHub CLI. No stored secrets, certificate, or Store credential is used. The license verifier downloads the official PDFium attestation bundle and verifies it with GitHub CLI and Sigstore trusted-root data. Network access is required for this verification.

The workflow retains only TRX, summary, text logs, toolchain and protected-hash manifests, and NuGet vulnerability JSON for seven days. It does not upload the EXE, publish directory, NuGet cache/packages, HWPX/PDF inputs, diagnostics, or Golden files. The publish and license checks still execute in their own job if canonical tests fail.

The repository is public with default branch `main`; workflow registration is tracked in draft PR #1, which contains only the two workflow files. It must be reviewed and merged by the user before manual dispatch from the default branch is available. The workflow resolves the feature branch once and records the same commit SHA in each result; it cannot silently verify the old .NET 8 `main` source. Do not merge the Store implementation into `main` for CI registration. See [WINDOWS_CI.md](WINDOWS_CI.md) for the procedure.

The repository visibility makes standard GitHub-hosted runner compute free under GitHub's current public-repository policy. Account usage/billing dashboard, Actions enablement, and artifact-storage usage remain unverified; the workflow uses standard runners and seven-day small-text evidence artifacts. CI has not been run.
