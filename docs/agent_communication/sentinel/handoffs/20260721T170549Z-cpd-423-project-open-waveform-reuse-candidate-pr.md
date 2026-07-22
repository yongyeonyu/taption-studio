DEX_REVIEW_READY
역할: 크피디 구현 팀원
범위: P0 project-open waveform lifecycle and source-space reuse candidate PR
읽은 파일:
- AGENTS.md
- docs/agent_communication/README.md
- docs/handoff/README.md
- docs/handoff/DEX_handoff.md
- 근거 로그: ios/Reports/Automation/owner-current-file-open-delay-20260722/20260722-012913-ipad-current-file-open-delay-latest.jsonl
- ios/Taption/UI/Release/ContentViewModel+Waveform.swift
- ios/Taption/Core/Release/Media/WaveformAsyncLoader.swift
- ios/Taption/UI/Release/ContentViewModel+NLERuntimeMedia.swift
- ios/Taption/UI/Release/ContentViewModel+ProjectPhotoLibraryRestore.swift
- ios/Taption/UI/Release/ContentViewModel+RecentProjectOpen.swift
- ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift (AISSProjectMappedClip)
- ios/Taption/UI/Release/ContentViewModel+ProjectOpenTiming.swift (milestone vocabulary)

결론: **격리 worktree(`/private/tmp/taption-kpd-waveform-reuse`, base `origin/main@714369dbf`)에서
`kpd/project-open-waveform-reuse`로 8개 수용기준을 구현했고, 후보 PR #19를 열었습니다.
main에 머지하지 않았고 기존 dirty main worktree는 건드리지 않았습니다. 빌드 PASS,
focused 13/13 PASS. 기기 open-delay 개선 수치는 미검증이며, 실제 디코드 회피(재사용)
경로는 `AISS_NLE_WAVEFORM_SOURCE_REUSE` 기본 OFF 뒤에 있습니다.**

- exact head SHA: `6cb51c4df0057a87d348e369b36b45ee17cae28f`
- base: `origin/main@714369dbf407ce9d9e9673804d4c94adfc266633`
- branch: `kpd/project-open-waveform-reuse` (pushed)
- PR: **#19** https://github.com/yongyeonyu/taption/pull/19 (label `kpd-handoff`, base `main`, NOT merged)
- version: `01.03.91 (423)`

findings (수용기준별):
1. project generation / stale publish 0 — `projectSwitchGeneration`(ContentViewModel.swift)
   를 `beginMediaLoadSession`에서 1회 증가. `scheduleNLEMultisourcePlayerRebuild` 완료
   콜백에 `projectSwitchGeneration` 가드 추가 → 이전 프로젝트의 지연 composition/player
   완료는 publish 0 (`nle_multisource_composition_rebuild_stale status=stale_project_result_ignored`).
   기존 waveform은 `waveformRequestID` 가드로 이미 stale=0.
2. 이전 프로젝트 task 명시적 cancel + terminal diagnostics —
   `nle_multisource_composition_superseded`(이전엔 silent였던 `nleMultisourceCompositionTask?.cancel()`),
   `waveform_load_superseded`(applyWaveformLoadResult / applyCombinedWaveformSpeechRegionLoadResult의
   이전 silent early-return). orphaned extraction이 이제 terminal event를 남김.
3. same-source source-space 재추출 금지 + 재사용 — shared peak memoizer가 이미 source
   cacheKey로 dedup(테스트: A→B 추출 1회). 신규 `WaveformAsyncLoader.residentSourcePeaks(forCacheKey:)`
   가 추출 없이 resident source peaks 반환.
4. cut/gap/trim/reorder NLE waveform을 source peaks 합성 — 신규 순수
   `NLECompositionWaveformSynthesizer`가 `AISSProjectMappedClip`의 timeline↔source frame
   범위로 매핑(cut frame 정합, gap=0). `reloadWaveformAndSpeechRegionsForNLEMultisourceComposition`
   의 single-media-instance 케이스에 `AISS_NLE_WAVEFORM_SOURCE_REUSE`(기본 OFF) 뒤로 결선,
   실패 시 전체 composition decode로 폴백.
5. 다른 source 잘못된 peak 재사용 0 — 필요한 clip source peaks가 없거나 다르면 synth가
   nil 반환(→decode). 테스트로 증명.
6. is_player_ready 진실화 — NLE composition/probe/skip 및 photo-restore 전 사이트에서
   `currentItem.status == .readyToPlay`로 교체(기존 `player != nil`). `nlePlayerIsReady` 헬퍼 추가.
7. milestone 분리 로깅 — 기존 project-open trace vocabulary(project_shell_interactive/
   subtitles_first_painted/media_attach_started/ready/waveform_deferred_started/
   waveform_loaded) + is_player_ready 진실화로 actual-ready 구분. frame hot path에
   무제한 로그 미추가(신규 이벤트 전부 one-shot).
8. 421 parallel decoder flag + serial fallback 보존 — `AISS_WAVEFORM_PARALLEL_DECODE`
   비접촉, 신규 게이트는 동일 getenv idiom의 별도 flag.

검증:
- `git diff --check` PASS
- `ios/Scripts/validate_version.sh` PASS (`Version OK: 01.03.91`)
- simulator `build-for-testing` (iPad Pro 11-inch (M5), Debug) **SUCCEEDED (0 errors)**
- focused **13 executed / 13 PASS / 0 FAIL / 0 SKIP**
  - selectors (괄호 포함):
    - `TaptionTests/NLECompositionWaveformSynthesizerTests` — 8
      (testSingleClipFullSourceCoversWholeTimeline, testTrimShiftsSourceStartWithoutRescaling,
       testCutAndGapSilencesTheGapAndMapsBothClips, testReorderPlacesLaterSourceRangeFirst,
       testMissingSourcePeaksAbortsSynthesis, testDifferentSourcesAreNotCrossReused,
       testEmptyOrDegenerateInputsReturnNil, testSourceReuseFeatureGateDefaultsOff)
    - `TaptionTests/WaveformSourceReuseDedupTests` — 2
      (testSameSourceExtractionRunsOnceAcrossTwoLoads, testMemoizerStoredKeysStayBounded)
    - `TaptionTests/NLEPlayerReadinessTruthTests` — 2
      (testReadinessTruthOnlyWhenReadyToPlay, testItemStatusStringStillMapsAllStates)
    - `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` — 1 (Swift Testing)
  - xcresult: `ios/Reports/TestResults/kpd-focused-rerun-020320.xcresult`,
    `ios/Reports/TestResults/kpd-versioncheck-*.xcresult`
- full `TaptionTests` 미실행(범위 밖). XCUI/device 실행은 Dex 소유.

변경 파일 (14, +710/-32 vs base):
- 신규: `ios/Taption/Core/Release/Media/NLECompositionWaveformSynthesizer.swift`
- 신규 테스트: `ios/TaptionTests/Core/NLECompositionWaveformSynthesizerTests.swift`,
  `ios/TaptionTests/Core/WaveformSourceReuseDedupTests.swift`,
  `ios/TaptionTests/UI/NLEPlayerReadinessTruthTests.swift`
- 수정: `ContentViewModel.swift`(+2 state), `ContentViewModel+Waveform.swift`(generation bump,
  terminal diag, reuse 결선), `ContentViewModel+NLERuntimeMedia.swift`(supersede diag, project-switch
  가드, is_player_ready), `ContentViewModel+ProjectPhotoLibraryRestore.swift`(is_player_ready,
  primary source key), `WaveformAsyncLoader.swift`(residentSourcePeaks + test hooks),
  `AppVersion.swift`, `TaptionTests.swift`, `taption.xcodeproj/project.pbxproj`,
  `docs/release_notes/RELEASE_v01.03.91.md`, `docs/planning_queue/ACTION_ITEMS.md`

device A/B 명령 (Dex):
```bash
# base
git fetch origin && git checkout kpd/project-open-waveform-reuse   # head 6cb51c4df
# build/install/readback 423
cd ios && Scripts/install_connected_device.sh
# readback 기대: com.taption.app 01.03.91 (423)

# A. lifecycle/ready-truth/terminal-diag는 기본 ON — 별도 flag 불필요.
#    프로젝트를 열고, 다른 프로젝트로 빠르게 전환한 뒤 앱 컨테이너 로그에서 확인:
#    - nle_multisource_composition_superseded / waveform_load_superseded (orphaned extraction terminal)
#    - project_photo_video_restored 의 is_player_ready == (item_status=="ready_to_play")
#    - nle_multisource_player_ready 의 ready_probe_attempt / item_status

# B. source-reuse decode-avoidance A/B (기본 OFF):
#    getenv 게이트라 installed-app에는 env 주입이 어려움 → 시뮬레이터/Xcode-launched
#    또는 XCUITest 실행에 scheme env `AISS_NLE_WAVEFORM_SOURCE_REUSE=1` 로 켠다.
#    같은 Photos source의 raw 영상을 1회 연 뒤(=source peaks 상주) 그 source 기반
#    프로젝트를 재오픈:
#      OFF(기본): waveform_loaded elapsed_ms ~40-51s, cache_hit=false (기존)
#      ON: nle_multisource_waveform_source_reused 로그 + waveform_loaded elapsed_ms 대폭 감소 기대(미검증)
#    산출 비교: 동일 프로젝트/기기에서 OFF vs ON 의 waveform elapsed_ms, ready_to_play 도달 시각.
```
(참고: 순수 installed-app A/B가 필요하면 후속으로 게이트를 UserDefaults/디버그 토글로
승격 필요 — getenv는 릴리즈 설치본에서 항상 OFF로 읽힘.)

rollback gate:
- 기본 OFF라 재사용 경로는 inert; lifecycle/ready-truth/terminal-diag만 활성.
- 문제 시: PR #19 미머지 유지 또는 브랜치 삭제로 즉시 원복(main 무변경). 부분 원복은
  `git revert 6cb51c4df`. 재사용만 끄려면 flag 미설정(기본값) 유지.
- checkpoint tripwire: 범프 되돌릴 경우 AppVersion.swift(2) + TaptionTests 4리터럴 +
  pbxproj(8+8) 동반 원복 필요.

defer / 미검증(명시):
- 기기 open-delay 수치 개선: 미검증. decode-avoidance 경로 기본 OFF, Dex 기기 측정 대기.
- 순수 installed-app에서의 flag 토글: getenv 한계로 scheme env 또는 후속 UserDefaults 토글 필요.
- criterion 4 "기존 결과와 동일" byte-parity: composition decode와 source resample은 서로 다른
  수치 파이프라인이라 float byte-identical은 목표 아님; coverage/cut-frame/duration 정합을
  순수 테스트로 증명. 실기기 시각 parity는 Dex 확인 대상.

덱스 확인 포인트:
1. `kpd/project-open-waveform-reuse@6cb51c4df` 최신에서 build/install → readback
   `com.taption.app 01.03.91 (423)`.
2. focused 4 selector(위, 괄호 포함) 재실행 → 13/13, xcresult 실행수 확인.
3. 기기 로그에서 A(기본 ON) 항목: superseded terminal events, is_player_ready 진실화,
   빠른 프로젝트 전환 시 stale publish 0.
4. B(flag ON) 항목: `AISS_NLE_WAVEFORM_SOURCE_REUSE=1` 로 source-reuse가 실제로
   `nle_multisource_waveform_source_reused`를 남기고 composition decode를 건너뛰는지,
   그리고 다른 source로 전환 시 fallback(`..._source_reuse_fallback`) 되는지.
5. main 랜딩 여부는 오너/Dex 판단(현재 미머지).
