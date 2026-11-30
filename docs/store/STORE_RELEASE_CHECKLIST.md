# Store 제출 게이트

현재 `STORE_PACKAGING_BLOCKED`다. 실제 제출은 하지 않았다.

## A. BUILD
- [ ] 공식 Restore/Release Build/Test PASS
- [ ] 일반 EXE publish 및 라이선스 검사 PASS
- [ ] MSIX 빌드 PASS
- [ ] 실제 MSIX 검증 PASS
- [ ] WACK PASS 또는 보류 사유 기록

## B. HANCOM
- [ ] 보호 3페이지 샘플의 읽기 전용 수동 검증, 손상/복구 경고 없음, 페이지 수와 렌더링 확인. `HANCOM_3PAGE_MANUAL_REQUIRED` 유지.

## C. PARTNER CENTER
- [ ] 개발자 계정 활성화, 앱 이름 예약
- [ ] Package Name, Publisher, PublisherDisplayName 실제 값 입력

## D. STORE ASSETS
- [ ] 정식 아이콘, 실제 스크린샷, 한국어 등록 정보, 공개 개인정보 처리방침 URL (`PRIVACY_POLICY_URL_REQUIRED`), 지원 연락처 (`SUPPORT_CONTACT_REQUIRED`)

## E. PACKAGE
- [ ] 1.0.0.0 또는 이전 제출보다 높은 적합한 버전, x64, 비밀정보 없음, 라이선스 고지 전체 포함 및 정확성 검증

위 조건을 충족하기 전 제출 금지. 일반 EXE와 별도로 패키지 설치·업데이트·파일 접근을 검증한다.

## Runtime lifecycle
- [ ] .NET 10 migration audit: runtime pack 10.0.15 is signed and LICENSE/NOTICE assets are verified. SDK 10.0.404 is now installed and selected. Re-run canonical tests in an environment where the testhost completes; test execution has timed out in the current environment.
- [ ] Run `.github/workflows/windows-store-verification.yml` manually on `feat/store-msix` after its `workflow_dispatch` definition is registered on the default branch; require all three jobs to pass and inspect the seven-day evidence artifacts.
- [ ] Complete WPF GUI smoke, Store package and WACK checks. The local test run was policy-blocked; MakeAppx package creation remains gated on real Partner Center identity, final visual assets, privacy URL and support contact.
