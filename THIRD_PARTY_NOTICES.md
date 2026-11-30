# PDF2HWP third-party license and notice audit

## Audit result

**BINARY_PROVENANCE_VERIFIED** and **THIRD_PARTY_NOTICE_SET_VERIFIED** for the resolved Windows x64 publish dependency set listed below. The required original license/notice files are preserved under `licenses/third-party/` and are copied into the publish package by `eng/publish-win-x64.ps1`. This records source and packaging evidence; it is not legal advice.

## PDFium binary provenance

Verified chain: `Pdf2Hwp.Infrastructure` direct `PackageReference` `PDFtoImage 5.4.0` -> transitive `bblanchon.PDFium.Win32 152.0.7961` -> `runtimes/win-x64/native/pdfium.dll` -> PDFium release branch `chromium/7961` (`152.0.7961.0`). The app dependency manifest confirms the selected `win-x64` packages; the NuGet `.nuspec` records source commit `c6529b58791d142002f819beb46e370e668797d7` for `bblanchon/pdfium-binaries`.

| Binary | SHA-256 |
|---|---|
| DLL from official NuGet package `bblanchon.PDFium.Win32 152.0.7961` | `D3D9F4B7C9DABE3363F30779C5C3C715C47332749FA590E4B4A2B8B6780CB1C4` |
| DLL from official release archive `pdfium-win-x64.tgz`, `bin/pdfium.dll` | `D3D9F4B7C9DABE3363F30779C5C3C715C47332749FA590E4B4A2B8B6780CB1C4` |
| Project Release output `pdfium.dll` used by publish | `D3D9F4B7C9DABE3363F30779C5C3C715C47332749FA590E4B4A2B8B6780CB1C4` |

All three DLL hashes match. The official release archive SHA-256 is `88276459349B291C41F10422DAD0210F007C04D919C8FA56472B6B7C6406ADF4`, matching the `pdfium-win-x64.tgz` subject digest in `pdfium-attestation.json`. `gh attestation verify` passed with repository `bblanchon/pdfium-binaries`, signer workflow `.github/workflows/build-all.yml`, and source ref `refs/heads/master`. The NuGet package's repository signature also passed `dotnet nuget verify`; its content hash matches the restore assets. The audit downloads, expanded archives and verifier configuration are reproducible in ignored `artifacts/license-audit/`.

The official release archive contains a top-level `LICENSE` plus 15 files in `licenses/`; there were no separate files named `NOTICE`, `THIRD-PARTY-NOTICES`, `LICENSES`, `credits`, or `copyright`. The official NuGet package itself contains no license/notice file; its `.nuspec` declares `Apache-2.0`. Both distribution-source and package-expression obligations are kept separate below.

## Resolved publish dependency inventory

NuGet source recorded in restore metadata: `https://api.nuget.org/v3/index.json`. “Included notice/license” paths below are exact original text files, not rewritten summaries.

| Component and kind | Version / source | Declared license | Redistribution material included in release package |
|---|---|---|---|
| `PdfPig` — direct managed package | `0.1.15`; source commit `f131f642976936e06ee91cb19d3ed728f9dd18b6` | Apache-2.0 | `licenses/third-party/PdfPig/0.1.15/LICENSE` (exact source LICENSE; nupkg has no license/notice file). |
| `PDFtoImage` — direct managed rendering adapter | `5.4.0`; source commit `5948628cb2cf7d070c7fd28b1b4496db39e3afcd` | MIT | `licenses/third-party/PDFtoImage/5.4.0/LICENSE` (exact source LICENSE; nupkg has no license/notice file). |
| `bblanchon.PDFium.Win32` — transitive native package | `152.0.7961`; source commit `c6529b58791d142002f819beb46e370e668797d7` | Apache-2.0 NuGet package expression | `licenses/third-party/bblanchon.PDFium.Win32/152.0.7961/Apache-2.0.txt` (official Apache text). This package expression is not substituted for licenses of its embedded native code. |
| `bblanchon/pdfium-binaries` — native binary distributor/source repository | Release `chromium/7961`; repository source commit above | MIT, from the exact release archive's root `LICENSE` | `licenses/third-party/bblanchon.pdfium-binaries/152.0.7961/LICENSE`. |
| PDFium — native upstream component | `152.0.7961.0`, release branch `chromium/7961` | BSD-3-Clause terms, as provided by this release's original `licenses/pdfium.txt` | `licenses/third-party/PDFium/152.0.7961/LICENSE`. |
| PDFium embedded third-party components — native/transitive | Exact official `chromium/7961` release archive inventory | Each component's own original notice/license; do not collapse to the PDFium license | All 15 untouched archive files under `licenses/third-party/PDFium/152.0.7961/licenses/`: `abseil.txt`, `agg23.txt`, `fast_float.txt`, `freetype.txt`, `icu.txt`, `lcms.txt`, `libjpeg_turbo.ijg`, `libjpeg_turbo.md`, `libopenjpeg.txt`, `libpng.txt`, `libtiff.txt`, `llvm-libc.txt`, `pdfium.txt`, `simdutf.txt`, `zlib.txt`. |
| `SkiaSharp` — transitive managed graphics package | `4.150.1`; package source commit `c3e4f4c20e1f23ab74d31a8838a5bd6dc55365f2` | MIT | Shared original package `LICENSE.txt` is preserved in `licenses/third-party/SkiaSharp/4.150.1/`. |
| `SkiaSharp.NativeAssets.Win32` — transitive native graphics package (`libSkiaSharp.dll`) | `4.150.1`; same source commit | MIT | The actual Win32 nupkg's `LICENSE.txt` and `THIRD-PARTY-NOTICES.txt` are preserved under `licenses/third-party/SkiaSharp/4.150.1/`. The package notice includes its bundled component notices. |
| `Microsoft.NETCore.App.Runtime.win-x64` — bundled self-contained runtime pack | `10.0.15` | MIT | Official [NuGet package](https://www.nuget.org/packages/Microsoft.NETCore.App.Runtime.win-x64/10.0.15), archive from `https://api.nuget.org/v3-flatcontainer/microsoft.netcore.app.runtime.win-x64/10.0.15/microsoft.netcore.app.runtime.win-x64.10.0.15.nupkg`; Microsoft author and NuGet.org repository signatures verified with `dotnet nuget verify --all`. Package SHA-256 is recorded below; original `LICENSE.TXT` and `THIRD-PARTY-NOTICES.TXT` are preserved under `licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/10.0.15/`. |
| `Microsoft.WindowsDesktop.App.Runtime.win-x64` — bundled WPF runtime pack | `10.0.15` | MIT | Official [NuGet package](https://www.nuget.org/packages/Microsoft.WindowsDesktop.App.Runtime.win-x64/10.0.15), archive from `https://api.nuget.org/v3-flatcontainer/microsoft.windowsdesktop.app.runtime.win-x64/10.0.15/microsoft.windowsdesktop.app.runtime.win-x64.10.0.15.nupkg`; Microsoft author and NuGet.org repository signatures verified with `dotnet nuget verify --all`. Package SHA-256 is recorded below; original `LICENSE` is preserved under `licenses/third-party/Microsoft.WindowsDesktop.App.Runtime.win-x64/10.0.15/`; the package provides no separate third-party notice file. |

Current runtime package SHA-256 values (exact official NuGet `.nupkg` files verified by signature):

| Package | SHA-256 |
|---|---|
| `Microsoft.NETCore.App.Runtime.win-x64.10.0.15.nupkg` | `7423F58917342B9E4BF276FB164D5726D2C90FE2FE989C552B9E39056256A035` |
| `Microsoft.WindowsDesktop.App.Runtime.win-x64.10.0.15.nupkg` | `A036C174BAC57A716E21DEDCCF96459804E4D8D8C31A08E3A8DE649BF7684497` |

Original extracted license file SHA-256 values:

| File | SHA-256 |
|---|---|
| `licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/10.0.15/LICENSE.TXT` | `D7A68596AB69B06F51CA278A6545148E4269A9381C26D597C13DF5D88E08CF5B` |
| `licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/10.0.15/THIRD-PARTY-NOTICES.TXT` | `6D15E10A101C6BFFF2AB4429ED061BF76C456FC4B23AD6B03E0D0F8377148A21` |
| `licenses/third-party/Microsoft.WindowsDesktop.App.Runtime.win-x64/10.0.15/LICENSE` | `A89886665765362EB77E0F8E26602C924520041D1711B2EEDC136434FE4D01AB` |

NuGet author/repository signatures were verified for all five library packages above plus both self-contained runtime packs using `dotnet nuget verify --all`. `Microsoft.NET.ILLink.Tasks 10.0.15` is a build-time asset and is not listed in the published app dependency manifest or bundled in the release; it is not treated as a redistributed runtime component.

## Release package

`PDF2HWP.exe` remains a `win-x64`, self-contained, single-file application binary. A release is a package directory, not necessarily one file:

```text
artifacts/win-x64-singlefile/
  PDF2HWP.exe
  THIRD_PARTY_NOTICES.md
  licenses/third-party/...
```

`eng/publish-win-x64.ps1` copies the audit and original license/notice bundle beside the EXE. Validate the result with `eng/verify-license-assets.ps1`. Do not redistribute the EXE without these accompanying materials.

## Historical runtime audits

The previous .NET 8 runtime audits remain preserved as history; they are not the current release inventory. Original files remain unchanged in their 8.0.27 and 8.0.34 directories. The .NET 8 line reached end of support on 2026-11-10.

| Historical package | SHA-256 |
|---|---|
| `Microsoft.NETCore.App.Runtime.win-x64.8.0.34.nupkg` | `8924CFEF40729B5E5EB75112146626C0B81E45D29436917D32C311C3F795D205` |
| `Microsoft.WindowsDesktop.App.Runtime.win-x64.8.0.34.nupkg` | `3F522C10D9FD93F42035BFB9AD8EE8300AD8B634C5D00E409BFF99DFBCEC548F` |

Historical original-license hashes:

| File | SHA-256 |
|---|---|
| `licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/8.0.34/LICENSE.TXT` | `D7A68596AB69B06F51CA278A6545148E4269A9381C26D597C13DF5D88E08CF5B` |
| `licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/8.0.34/THIRD-PARTY-NOTICES.TXT` | `B60B2912DA28EAA6518593C9E2EFB5334EE062D3C42E80D8FDFA806B3DC52977` |
| `licenses/third-party/Microsoft.WindowsDesktop.App.Runtime.win-x64/8.0.34/LICENSE` | `A89886665765362EB77E0F8E26602C924520041D1711B2EEDC136434FE4D01AB` |
| `licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/8.0.27/LICENSE.TXT` | `CFC21F5E8BD655AE997EEC916138B707B1D290B83272C02A95C9F821B8C87310` |
| `licenses/third-party/Microsoft.NETCore.App.Runtime.win-x64/8.0.27/THIRD-PARTY-NOTICES.TXT` | `97C1A7B3DA6A4C6AD516448719F45114B41A4D4C5AA300A944476E2E4F5DA438` |
| `licenses/third-party/Microsoft.WindowsDesktop.App.Runtime.win-x64/8.0.27/LICENSE` | `AE48DF11A335DC1A615F4F938B69CBA73BCF4485C4F97AF49B38EFB0F216353B` |

The current release policy pins 10.0.15 for Release win-x64 builds. Microsoft lists .NET 10 as active LTS through 2028-11-14. The currently installed SDK is 10.0.403; the 10.0.404 SDK is required for the current SDK servicing baseline.
