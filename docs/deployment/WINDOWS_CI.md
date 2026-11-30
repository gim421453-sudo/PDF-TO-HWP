# Windows CI 검증 운영

## 현재 상태

- Workflow: `.github/workflows/windows-store-verification.yml`
- Trigger: `workflow_dispatch`만 사용. push, pull request, schedule 자동 실행은 없다.
- Runner: `windows-2025` 표준 x64 GitHub-hosted runner, job별 최대 30분(취약점 감사 20분).
- 공식 Windows 2025 runner image 문서에 GitHub CLI(`gh`)가 설치 도구로 기재되어 있어 PDFium attestation verifier가 별도 설치 단계 없이 사용할 수 있다.
- 대상 SDK: 저장소 `global.json`과 `setup-dotnet` 모두 10.0.404를 명시 고정하며 `rollForward: disable`로 SDK 11 또는 다른 패치가 선택되지 않는다. 실제 SDK 버전은 증거에 기록한다.
- 게시 runtime: `Directory.Build.props` Release win-x64 pin 10.0.15.
- Actions: checkout v4.2.2, setup-dotnet v4.3.1, upload-artifact v4.6.2의 전체 commit SHA를 사용한다. SHA는 각 공식 `actions/*` 저장소의 GitHub tag ref에서 조회했다.
- 권한: `contents: read`만 선언. 저장된 secrets, Store 자격 증명, 서명 인증서, 자체 호스팅 runner를 사용하지 않는다.
- 실행 상태: 아직 실행하지 않았다. 기본 브랜치의 Actions 설정/활성화는 연결 인터페이스로 확인되지 않았다.

## 기본 브랜치 등록 후 실행

GitHub는 수동 `workflow_dispatch`를 실행하려면 workflow 파일이 기본 브랜치에 있어야 한다고 요구한다. 저장소 기본 브랜치는 `main`이다. 현재 작업 브랜치의 Store 변경 전체를 `main`으로 합치지 않는다.

권장 등록 흐름:

1. 변경을 검토하고, 사용자가 작업 브랜치 변경을 push할 때까지 기다린다. 이 단계에서 작업 브랜치 push/PR을 하지 않았다.
2. `main` 기준 별도 CI 등록 브랜치에 `.github/workflows/windows-store-verification.yml`과 그 reusable workflow인 `.github/workflows/verify-dotnet10.yml` 두 파일만 반영한다.
3. 그 브랜치에서 workflow-only draft PR을 열어 두 workflow 파일만 검토·병합한다. 이 PR에는 Store 제품 소스, 패키지, 제품 문서를 포함하지 않는다.
4. 작업 브랜치 `feat/store-msix`의 변경을 push한 후 GitHub의 저장소 **Actions** 화면에서 **Windows Store verification**을 선택한다.
5. workflow가 등록된 branch를 실행 ref로 선택하고 `target_ref` 입력은 기본값 `feat/store-msix`로 둔다. 입력 선택지는 `feat/store-msix` 하나다. reusable workflow는 제품 checkout 전에 이 입력을 검증하고, 별도 resolve job에서 branch를 한 번 checkout해 정확한 40자리 SHA를 확정한다. 세 검증 job은 해당 SHA만 checkout하고 실제 HEAD와 비교한다.
6. 세 job이 모두 완료될 때까지 확인하고, 실패 시 해당 job 로그와 업로드 산출물을 검토한다. Actions run은 이번 작업에서 시작하지 않는다.

CLI 실행 형태(등록과 push가 끝난 뒤 사용자가 직접 실행):

```powershell
gh workflow run windows-store-verification.yml --ref feat/store-msix
gh run watch
```

실행 전 Actions가 저장소 설정에서 활성화되어 있는지 확인한다. 현재 권한으로 그 설정을 읽지 못해 활성 여부는 아직 모른다.

## Job과 실패 기준

| Job | 수행 항목 | 실패 조건 |
|---|---|---|
| `canonical-verification` | 고정 SHA와 SDK/runtime 확인, 대상 commit과 부모 사이 `git diff --check`, 보호 파일 3개 및 diagnostic manifest 17개 SHA 검증, TRX/Store/NuGet verifier 자체검사, `eng/verify.ps1` | Restore/Release Build 실패, testhost 차단/timeout, TRX 누락·잘못된 형식, 실행 0건, 122개 미만, 실패 또는 skip |
| `publish-license-verification` | self-contained win-x64 단일 EXE 게시, runtime 10.0.15/게시 내용 및 license, NuGet signature, PDFium provenance/attestation 검사 | publish 실패, runtime pin/실제 runtime 불일치, 고지 파일/서명/PDFium provenance 실패 |
| `nuget-security-audit` | `PDF2HWP.sln`에 등록된 모든 `.csproj`의 각 TFM별 직접·전이 패키지 인벤토리와 NuGet 취약점 조회. `Pdf2Hwp.StorePackage.wapproj`는 NuGet 참조 그래프가 없어 제외 사유를 보고서에 기록한다. 앱 패키지 인벤토리에서 PDFium, PDFtoImage, PdfPig, SkiaSharp, SkiaSharp.NativeAssets.Win32 존재도 확인한다. | restore/취약점 정보 접근/JSON 결과 문제, 취약점 발견, 프로젝트·framework 결과 누락, 필수 앱 패키지 누락 |

Canonical publish 과정의 기존 `NuGetAudit=false`는 이 별도 취약점 job에서 독립 검사한다. CLI는 framework별 NuGet direct/transitive 그래프를 조회한다. `--framework net10.0-windows\win-x64`는 현재 .NET 10 CLI에서 exit 0이어도 JSON `problems`에 target framework 없음이 기록되는 동작을 확인해 사용하지 않는다. 대신 앱 TFM의 NuGet 그래프를 조회하고, self-contained Core/WindowsDesktop runtime의 최신 servicing patch는 Microsoft .NET 10 release metadata와 대조한다. 게시된 실제 runtime 및 라이선스는 별도 publish/license job이 검증한다. 이 두 검사는 runtime pack의 NuGet 취약점 feed 조회와 동일하지 않으므로 그 범위를 보고서에 명시한다. 취약점 정보 제공처나 Microsoft metadata에 접근하지 못하면 `SECURITY_AUDIT_NOT_VERIFIED`로 실패시켜 “취약점 없음”으로 오인되지 않게 한다. 패키지 업그레이드를 자동 적용하지 않는다.

서로 독립인 세 job으로 구성되어 canonical 테스트가 실패해도 publish/license 및 NuGet 감사가 별도로 실행된다. 각 job에는 `timeout-minutes`가 있다. 필수 검사 단계에 `continue-on-error`를 사용하지 않는다. `if: always()`는 실패 후 진단 산출물 업로드 단계에만 사용한다.

## 업로드 산출물

업로드 allowlist 및 보존 기간은 workflow 설정에서 관리하며, 7일 후 만료된다.

- .NET 정보, SDK/runtime 목록, 실제 검사 commit SHA, 보호 파일 SHA-256 manifest
- `verification-summary.json`, 실제 TRX, restore/build/test 텍스트 로그와 종료 코드
- 게시/license 검증 로그, NuGet 서명 및 PDFium attestation 로그
- 직접/전이 dependency vulnerability JSON 보고서와 상태 요약

EXE 및 전체 publish 디렉터리, `.nupkg`, NuGet cache, `.env`/credentials/certificate, 진단 PDF/HWPX, protected sample, Golden, 전체 workspace는 업로드하지 않는다. Windows runner에서 GH artifact 업로드 도구를 사용하며 별도 업로드 Action도 full SHA pin이다.

## GitHub Actions 비용과 사용량

원격 저장소 공개 상태를 GitHub repository metadata로 확인했다. GitHub 문서는 공개 저장소의 표준 hosted runner 사용을 무료로 안내하며 `windows-2025`를 표준 x64 runner label로 제공한다. 대형 runner는 쓰지 않는다. 이 workflow의 compute는 공개 저장소 표준 runner 정책상 무료다.

계정의 실제 Actions 사용량/잔여 quota, 저장소 Actions enablement, artifact storage 누적량은 현재 연결에서 조회할 수 없었다. 7일 보존과 작은 텍스트 allowlist를 사용하되 `CI_BUDGET_UNVERIFIED`로 기록한다. 공개 저장소 정책이 바뀌거나 저장소가 비공개로 변경되면 비용 조건을 다시 확인한다.

## 보호 및 운영 제한

- 보안 정책, Windows App Control, Smart App Control, registry, Hancom 설정을 변경하지 않는다.
- CI에서 Store package를 만들거나 WACK을 실행하지 않는다. `STORE_PACKAGE_NOT_BUILT`와 `WACK_NOT_RUN`은 유지한다.
- 사용자 자료나 보호 샘플을 앱 입력으로 사용하지 않는다. workflow의 보호 단계는 읽기와 hash 확인만 한다.
- 세 제품 검증 job은 resolve job이 확정한 동일한 commit SHA를 checkout하고 각각 실제 HEAD를 대조해 `TESTED_COMMIT`으로 기록한다. 입력 검증은 branch checkout보다 먼저다. workflow의 `contents: read` 권한은 유지하며 PDFium attestation 검증 step에만 `GH_TOKEN: ${{ github.token }}`을 전달한다. token은 출력 또는 artifact에 포함하지 않는다. `gh attestation verify`의 Sigstore trusted-root 검증을 유지한다.

## 공식 참고

- [GitHub: workflow 수동 실행 및 기본 브랜치 조건](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)
- [GitHub: workflow 문법과 Windows 표준 runner label](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)
- [GitHub: Action 전체 commit SHA 고정](https://docs.github.com/en/actions/reference/security/secure-use)
- [actions/checkout v4.2.2 commit](https://github.com/actions/checkout/commit/11bd71901bbe5b1630ceea73d27597364c9af683), [actions/setup-dotnet v4.3.1 commit](https://github.com/actions/setup-dotnet/commit/67a3573c9a986a3f9c594539f4ab511d57bb3ce9), [actions/upload-artifact v4.6.2 commit](https://github.com/actions/upload-artifact/commit/ea165f8d65b6e75b540449e92b4886f43607fa02)
- [GitHub: Windows 2025 runner image 및 설치 도구](https://github.com/actions/runner-images/blob/main/images/windows/Windows2025-Readme.md)
- [GitHub: 공개 저장소 hosted runner 사용 및 비용](https://docs.github.com/en/actions/concepts/billing-and-usage)
- [Microsoft: NuGet 직접·전이 패키지 취약점 목록](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-package-list)
- [GitHub: workflow에서 GitHub CLI 토큰 설정](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-github-cli)
- [Microsoft: .NET 10 SDK와 runtime 다운로드/servicing](https://dotnet.microsoft.com/en-us/download/dotnet/10.0)
- [GitHub: reusable workflow job 출력 전달](https://docs.github.com/en/actions/how-tos/reuse-automations/pass-job-outputs)
- [GitHub: Sigstore artifact attestation 오프라인 검증](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/verify-attestations-offline)
