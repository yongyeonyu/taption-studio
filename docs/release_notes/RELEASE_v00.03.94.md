# Taption 00.03.94 (403)

- Release app version: `00.03.94`
- Document version: `00.03.94-ios`
- App build number: `403`
- Candidate source: `main` (`04381c696`, clean commit pushed to `upstream/main` and `origin/main`), combining `CARTPR1223` (Cartesia direct-video consent & stage progress/logging) and `BGRESM1224` (100% background analysis, `-5` segment rollback resume, 100% background video encoding with CPU compositor fallback, and active-export cache-cleanup race fix).

## FINALiER 변경 사항

- **Cartesia 직접 영상 진행률·전송 확인 개선 (`CARTPR1223`)**: 미저장 일반 영상에서도 Cartesia 클라우드 전송 확인·실행 및 명시적 폴백 안내를 지원하고, WAV 변환·업로드·서버 대기 단계별 진행률과 상세 상태 로그를 보강했습니다.
- **백그라운드 분석 만료 오염 버그 수정 (`BGRESM1224`)**: `00.03.93 (402)` 실기기 로그에서 확인된 포그라운드/비활성(`.inactive`) 중 OS 만료 시 `hasExpiredBackgroundContinuation = true`로 오염되어 다음 백그라운드 진입 2 ms 만에 자동 자막을 자가 취소하던 결함을 수정하고, `.active` 복귀 시 새 식별자로 갱신하도록 보완했습니다.
- **`-5` 세그먼트 롤백 체크포인트 및 자동 이어하기 (`BGRESM1224`)**: 저장된 `.finalier` 프로젝트와 미저장 일반 영상 모두에 원자적 디스크 체크포인트를 저장하고, 자동 자막·화자인식·번역은 완료 자막 5개 전, 컷 분석은 64프레임 창 정렬 기준 확정 경계 5개 전, VAD는 음성 구간 5개 전부터 재개해 수동 편집을 보호합니다. 인프로세스 복귀 시 즉시 자동 재개하며, 콜드 재실행 시에만 1탭 `[이어서 진행]` 배너를 표시합니다.
- **백그라운드 영상 인코딩 보장 (`BGRESM1224`)**: `Info.plist`에 `com.taption.studio.burned-export.*`를 등록하고, 백그라운드 GPU가 거부될 때 `CoreImage/CPU` 소프트웨어 렌더러 + `VideoToolbox` 하드웨어 인코더로 자동 전환합니다. 자막영상·전체영상·스마트컷·프로젝트/FCP 번들·배치 큐 출력에 백그라운드 lease를 추가하고, 진행 중인 내보내기 임시 폴더를 런치/백그라운드 자동 캐시 정리가 지우지 못하도록 보호했습니다.

## Evidence status

- Static checks (`BGRESM1224`): `validate_version.sh` (`00.03.94 / 403`, 51 dependency entries, engine `01.32.00`), `build_localization.py check`, `inventory_app_brand.py --check` (`user_visible_total: 0`), `validate_documentation.py`, and `git diff --check` passed.
- Simulator unit tests (`BGRESM1224-iPad`, iOS 27.0): all 12 requested suites executed in `ios/Reports/BGRESM1224/unit-tests-final.xcresult` (159/160 passed, 0 skipped under load avg 85.44; the single timing-sensitive timeout `outputPreparationProgressAndCenteredLogStayLiveUntilDelivery()` passed in 1.159s solo in `queue-progress-solo.xcresult` at load avg 13.50 alongside `versionMatchesCurrentReleaseCheckpoint()`).
- 896 KB Release stack gate: `ios/Scripts/check_release_stack.sh` passed (`Release stack gate passed: 1 test(s) at 896 KB.`).
- Physical iPad Pro (`00008112-000964980E45401E`) production install & readback: arm64 Debug `-O` build succeeded (`device-build.log`), over-installed cleanly (`com.taption.studio`), read back `00.03.94 (403)` (`apps-after-install.json`), and `Documents` count stayed `876 → 876` (0 missing).
- Physical `TaptionPhysicalUITests`: `build-for-testing` succeeded (`ipad-phys-build.log`, `-O`), and 12s Korean speech fixture was staged into `com.taption.studio.tests/Documents/test/`. Live execution of `testPhysicalDeviceVideoExportContinuesAfterBackgrounding`, `testPhysicalDeviceVADContinuesAfterBackgrounding`, and `testPhysicalDeviceAutoTranslationContinuesAfterBackgrounding` is pending because the iPad Pro became `unavailable` before `test-without-building`.
- TestFlight pipeline (`TF4031224`, committed candidate `04381c696`, explicit `--authorized`): pre-flight passed 9/9 on a clean working tree. The 896 KB Release stack gate passed 1/1 on dedicated iOS 27.0 iPad Pro simulator `8541F37E-544A-4ECA-AB73-36BF1A2A7BBE`. Archive succeeded with manual App Attest App Store signing (`FINALiER App Attest App Store 20261219`; `com.apple.developer.devicecheck.appattest-environment = production`, `com.apple.developer.background-tasks.continued-processing.gpu = true`, `beta-reports-active = true`, `get-task-allow = false`), exported IPA read back `com.taption.studio 00.03.94 (403)`, and Apple reported `UPLOAD SUCCEEDED`, `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `BUILD-AUDIENCE-TYPE: APP_STORE_ELIGIBLE` (`DELIVERY-UUID: d8d6f142-d197-4817-a370-74f2908cd2ea`, receipt `ios/Reports/TestFlight/00.03.94-403.json`).
- Remaining unverified gates: physical background XCUITest 3-test run (`video_export`, `vad`, `translation`) and live Cartesia/export background switch check once iPad Pro reconnects; TestFlight internal-group visibility and TestFlight install/readback; App Store attach and App Review submission. See `ios/Reports/BGRESM1224/result.md` and `ios/Reports/TF4031224/result.md`.
