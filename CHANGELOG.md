# PDF2HWP Changelog

Record verified, release-relevant product or operator changes here. No release entries have been verified for this pre-release project yet.

## Unreleased

### Added

- Add an unverified Microsoft Store MSIX packaging scaffold and submission checklist; actual packaging and submission remain blocked.
- Pin the audited .NET runtime for Release win-x64 EXE and Store builds, preserve its signed package license materials, and fail verification when runtime and notice versions differ.

### Fixed

- Restrict Windows CI artifacts to independently checked structured evidence and gate uploads on verified staging, while suppressing raw verification output from the workflow console.
- Isolate Windows CI TRX and Store verifier synthetic fixtures in unique temporary directories, and validate NuGet package-list inventories against evaluated direct references and the restored package graph while preserving sanitized failure evidence.
- Reuse a cached source PDF SHA-256 only while file length, last-write time, and the Windows filesystem change time remain stable; recompute when a reliable change stamp is unavailable.
- Atomically reserve compatibility-sample output directories, reject non-empty explicit output directories, and allow only one concurrent generator to write to a path, protecting tracked sample fixtures from overwrite.
- Store Visual Fidelity render artifacts inside a marked conversion workspace so normal completion cleans them and startup can reclaim stale workspaces after a crash.
- Clear each conversion-attempt snapshot before validation and after completion so a failed new attempt cannot record pages from an older job.
- Map synchronous result-folder, report-export, and diagnostics errors to visible UI status messages instead of letting them escape the event handlers.
- Continue adding the remaining PDFs after an individual batch-import failure, while preserving cancellation behavior and reporting failed items.
- Remove the selected conversion history entry by matching its persisted value, so JSON reloads do not make deletion silently fail; preserve the generated output file.
- Preserve page pixels for offset, asymmetric PDF CropBoxes by avoiding a second PDFium bounds crop; cover rotations 0/90/180/270 with pixel-level regression tests.
- Preserve validation warnings as `CompletedWithWarnings` in conversion results, history, progress, and the WPF status display instead of presenting them as successful completion.
- Connect the WPF HWPX path to PDFium rendering, job-scoped raster reuse, page-background packaging, and package/reopen validation; preserve PDF rotation and CropBox geometry.
- Prevent publication after validation cancellation, keep retry from mutating the workspace during conversion, preserve corrupt local-state files, and wire settings/recent-file/report interactions.
- Disable unsupported conversion modes and verification controls until their processing paths exist; replace placeholder PDF pipeline assertions with generated-package, rotation/crop, cancellation, and sample-23 checks.

### Changed

- Migrate Core, Infrastructure, Tests, the internal compatibility generator, and the WPF app to .NET 10 LTS; pin Release win-x64 runtime 10.0.15 and audit official signed runtime packages and original notices.
- Add a manually dispatched GitHub Actions verification workflow and a MakeAppx-based MSIX/MSIXUPLOAD fallback that shares the Store manifest, runtime pin, and publish output with the WAP path.
- Prepare a Windows-hosted verification workflow with immutable action pins, one resolved target SHA shared by all jobs, protected-asset hashing, least-privilege GitHub CLI authentication for attestation checks, full solution-project NuGet coverage, runtime servicing metadata checks, and a seven-day evidence allowlist; workflow execution remains pending default-branch registration.
- Describe the desktop output as HWPX-only in the app subtitle and package metadata while HWP binary export remains unsupported.
- Verify the PDFium release provenance and bundled license notices; include the original dependency/runtime notice bundle beside the single-file EXE and add a reproducible audit gate.
- Require a valid TRX with at least 122 executed tests and zero failures/skips, with a bounded timeout and explicit testhost policy-block classification.
