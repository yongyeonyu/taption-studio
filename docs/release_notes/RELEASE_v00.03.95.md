# Taption 00.03.95 (404)

- Release app version: `00.03.95`
- Document version: `00.03.95-ios`
- App build number: `404`
- Candidate source: `main` (`dead3cf09`, clean commit pushed to `upstream/main` and `origin/main`), combining `CUTCHG1225` (cut analysis battery unblocking & localized bottom status logs), `CUTSYN1225` (4-lane progressive cut sync), and `ARCFIX1225` (`TaptionArchitectureBoundaryTests` cleanup).

## FINALiER 변경 사항

- **컷 분석 배터리 강제 차단 제거 및 하단 상태 로그 전체 연동 (`CUTCHG1225`)**: 충전기 연결 상태에서도 `power_route: "battery"`로 컷 분석이 차단되던 문제를 제거하고(비차단 배터리 안내 1줄로 전환), 음성인식(Cartesia 단계 포함)·컷 분석·VAD·자동 번역의 시작·단계 전환·진행률·완료·실패 상태 로그를 기기 언어(EN/KO)로 하단 상태 로그에 연동했습니다.
- **자동 컷 분석 진행 구간 4개 타임라인 레인 전체 동기화 (`CUTSYN1225`)**: `showsPlayheadLine: false`인 실사용 타임라인 캔버스 3곳에서 `syncSpineIdleState`가 실행되지 않아 웨이브폼만 이동하고 컷·자막·이모티콘 세그먼트가 프레임 `0`에 고착되던 결함을 수정했습니다. 일시정지 상태에서 자동 컷 경계가 진행될 때도 `waveform_panel`, `waveform_clip_overlay`, `clip_segment_vector_geometry`, `subtitle_frame_track`, `emoticon_segment_row`가 동일한 프로젝트 프레임과 고정 중앙 오프셋으로 동기화됩니다. 활성 제스처 중 라이브 프레임 되감기 방지(Build 660/661)는 유지됩니다.

## Evidence status

- Static checks (`CUTCHG1225` + `CUTSYN1225` + `00.03.95 / 404` bump): `validate_version.sh` (`00.03.95 / 404`, 51 dependency entries, engine `01.32.00`, 4 checkpoint literals), `validate_documentation.py` (210 Markdown files, 126 local links, 9 skills, 3 wrappers), `build_localization.py check`, `inventory_app_brand.py --check` (`user_visible_total: 0`), and `git diff --check` all passed.
- Simulator unit tests (`CUTCHG1225`): `TaptionSpeechPolicy` 77/77, `TaptionBottomMenuKit` 9/9, and 9 focused app suites 147/147 passed (`ios/Reports/CUTCHG1225/unit-tests.xcresult`).
- Simulator unit tests (`CUTSYN1225`): red-phase test `testHiddenPlayheadLineCanvasesSyncAllFourLanesOnIdleCurrentFrameAdvance()` failed before fix (`ios/Reports/CUTSYN1225/red.xcresult`, all 5 lanes stuck at frame `0` / `683.0`); green-phase 9-suite run (`ios/Reports/CUTSYN1225/green.xcresult`) passed 470/471 (both new tests passed; 1 pre-existing failure in `TaptionArchitectureBoundaryTests.appSourcesDoNotBypassEngineAdapters()`, resolved below by `ARCFIX1225`).
- Architecture boundary cleanup (`ARCFIX1225`): removed unused `import TaptionCoreEngine` from `ios/Taption/Core/Common/Utilities/AnalysisResumeCheckpointStore.swift` and `ios/Taption/UI/Release/ContentViewModel+AnalysisResume.swift`. Focused run (`ios/Reports/ARCFIX1225/boundary-tests.xcresult`) passed 16/16 (`TaptionArchitectureBoundaryTests` 5/5, `AnalysisResumeCheckpointTests` 10/10, `TaptionTests.versionMatchesCurrentReleaseCheckpoint()` 1/1; 0 failed, 0 skipped).
- Physical iPad Pro (`00008112-000964980E45401E`) build, install, readback, and launch check (`DEV4041225`):
  - Note: installed app was built prior to `ARCFIX1225` (unused import-only removal with no runtime behavior change).
  - arm64 Debug `-O` build succeeded (`ios/Reports/DEV4041225/device-build.log`, `EXIT=0`, 6m21s); bundle `Info.plist` read `com.taption.studio 00.03.95 (404)`.
  - Safe over-install succeeded (`INSTALL_RC=0`, `A52BBBC7-F99D-4EDC-985C-D9C3026A8166`).
  - Post-install readback confirmed `com.taption.studio` updated `00.03.94 (403)` → `00.03.95 (404)`, and `Documents` count stayed `925 → 925` (`missing=0, added=0`).
  - Launch succeeded (`LAUNCH_RC=0`, `PID 30648`), screenshot captured cleanly (`ios/Reports/DEV4041225/launch.png`, `2732x2048`), showing intact recent projects.
- TestFlight pipeline (`TF4041225`, committed candidate `dead3cf09`, explicit `--authorized`): pre-flight passed 9/9 on a clean working tree (`com.taption.studio`, team `4FWG8XXYM7`, `00.03.95 / 404`, PostHog key present, learning model table OK, Apple auth OK with 15 apps visible). The 896 KB Release stack gate passed 1/1 on dedicated iOS 27.0 iPad Pro simulator `15441DD2-669D-4048-858D-1AC1DE0378DD`. Archive succeeded with manual App Attest App Store signing (`FINALiER App Attest App Store 20261219`; `application-identifier = 4FWG8XXYM7.com.taption.studio`, `beta-reports-active = true`, `com.apple.developer.background-tasks.continued-processing.gpu = true`, `com.apple.developer.devicecheck.appattest-environment = production`, `get-task-allow = false`), exported IPA read back `com.taption.studio 00.03.95 (404)`, and Apple reported `UPLOAD SUCCEEDED with no errors`, `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `BUILD-AUDIENCE-TYPE: APP_STORE_ELIGIBLE` (`DELIVERY-UUID: ff8632e6-702a-4281-8695-b697c3df716c`, receipt `ios/Reports/TestFlight/00.03.95-404.json`).
- Remaining unverified gates: owner confirmed physical iPad Pro (`00.03.95 / 404`) verification OK before committing; TestFlight internal-group visibility, TestFlight app install/readback, App Store version attach, and App Review submission have not been performed. See `ios/Reports/DEV4041225/result.md`, `ios/Reports/ARCFIX1225/result.md`, and `ios/Reports/TF4041225/result.md`.
