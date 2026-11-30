# PDF2HWP — HWPX Visual Fidelity 변환기

Windows x64 / .NET 10 LTS / WPF 기반 PDF→HWPX 데스크톱 앱입니다. 현재 구현된 변환 경로는 PDF 페이지를 PDFium으로 렌더링하고 HWPX 페이지 배경 이미지로 패키징하는 Visual Fidelity 모드입니다. 페이지 순서·회전·자르기·중복을 편집할 수 있으며, 패키지 검증을 통과한 결과만 출력합니다. 프로젝트는 사전 출시 상태이며, 한컴오피스 호환성은 문서에 명시된 수동 검증 범위로 제한됩니다.

## Build and run

```powershell
dotnet restore PDF2HWP.sln
dotnet build PDF2HWP.sln -c Release
dotnet test PDF2HWP.sln -c Release
dotnet run --project src/Pdf2Hwp.App/Pdf2Hwp.App.csproj
dotnet publish src/Pdf2Hwp.App/Pdf2Hwp.App.csproj -p:PublishProfile=win-x64-singlefile
```

## Current boundaries

- `Pdf2Hwp.Core`: UI·엔진·검증·한컴 연동 간 계약과 도메인 모델.
- `Pdf2Hwp.Infrastructure`: PdfPig 분석, PDFium 렌더링 어댑터, ZIP/XML 기반 HWPX writer, package inspector.
- `Pdf2Hwp.App`: 비동기 WPF 선택/drag-drop/취소/진행률 UI.
- `Pdf2Hwp.Tests`: 분석, 렌더링, HWPX 구조, 변환 작업 및 UI 지원 기능의 자동 회귀 테스트.

`HWP` 저장은 별도 라이선스·설치 조건을 갖는 Hancom adapter 계약으로만 제공하며, 현재는 의도적으로 구현하지 않았습니다. 이 빌드는 한컴 설치나 시스템 설정을 바꾸지 않습니다.

## Dependency review

| Package | Purpose | License | Decision |
|---|---|---|---|
| PdfPig | positioned text/glyph extraction | Apache-2.0 | Adopted |
| PDFtoImage | PDFium page rasterization | MIT | Adopted, renderer serialized |
| bblanchon.PDFium.Win32 152.0.7961 | Native Windows PDF renderer, transitive through PDFtoImage | Apache-2.0 package expression; native binary has separate upstream obligations | DLL matches the attested official release; original upstream and component notices are included under `licenses/third-party/` |
| PDFium upstream | Native rendering engine compiled into `pdfium.dll` | BSD-3-Clause terms plus the exact release's component notices | Binary provenance and notice set verified for this resolved version; see `THIRD_PARTY_NOTICES.md` |

Avoided: MuPDF/Ghostscript and iText community paths because AGPL creates distribution obligations unsuitable for an unreviewed proprietary deployment.

`eng/publish-win-x64.ps1` keeps `PDF2HWP.exe` single-file and packages `THIRD_PARTY_NOTICES.md` plus verified original license/notice texts beside it. Run `eng/verify-license-assets.ps1` to check the dependency versions, PDFium attestation and hashes, signatures, and publish-package contents.

## Important risks / next work

The HWPX writer supports page geometry, embedded images, and page-background images; compatibility claims remain limited to the documented automated and Hancom-manual results above. Font/table/shape reconstruction, OCR, Safe Hybrid fallback, HWP export, and end-to-end PDF-vs-output rendering comparison remain unsupported or unverified. `PDFtoImage` serializes PDFium calls, so true render parallelism requires safely isolated worker processes or a renderer chosen after benchmarking.

## Current Status

**Project status: WARNING / Pre-release**

### Automated verification

- Restore: PASS
- Build: PASS
- Test: 122 / 122 PASS, 0 skipped (canonical verification on 2026-10-20)
- Windows x64 self-contained single-file publish: PASS
- Published EXE WPF main-window startup and graceful-close smoke: PASS (repository-local test data)
- Visual Fidelity regression tests: PASS
- Page-background semantic regression: PASS
- 100-page PDFium thumbnail batch: PASS
- Visual Fidelity production job with CropBox/rotation, duplicate raster reuse, and multi-section package validation: PASS

### Current verified baseline

- Minimal HWPX text compatibility: PASS
- Embedded PNG/JPEG image compatibility: PASS
- Image physical geometry: PASS
- A4 portrait 1-page Visual Fidelity: Hancom Office 2024 manual PASS
- 3-page Visual Fidelity E2E: Internal automated PASS
- PDF page editor / multi-source workspace: Implemented
- Thumbnail rendering/cache: Implemented
- Undo/Redo: Implemented
- Conversion job / progress / cancellation: Implemented
- Settings / recent files / diagnostics / conversion history: Implemented
- win-x64 single-file EXE publish: Implemented

### Pending validation

- Hancom Office 2024 manual validation of the 3-page Visual Fidelity sample
- Landscape and mixed-orientation Visual Fidelity validation
- OCR / Editable / Safe Hybrid modes
- HWP binary export

### Important

This repository is still under active development.

The current build must **not** be considered:

- `PRODUCTION_READY`
- `FULL_COMPATIBILITY`
- `HANCOM_COMPATIBILITY_PASS`

until the remaining compatibility and manual validation gates are completed.

Microsoft Store용 MSIX 준비는 [Store 배포 문서](docs/deployment/MICROSOFT_STORE.md)를 참조하세요. 패키징은 미검증이며 제출 차단 상태입니다. 기존 EXE 배포는 유지됩니다.
