DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T181204Z-cpd
TIMESTAMP=2026-07-06T18:16:19Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T181204Z-cpd.json

역할: 크피디 (KPD, read-only)
범위: ACTION_ITEMS Group A/D proof boundary and false-confidence review (HEAD 489fd31d6)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (retained-engine + Group D sections), complete_action_item.md (2026-07-07 entries)
- ios/Scripts/analyze_photos_project_reopen_log.py, ios/Scripts/analyze_project_open_timing.py
- ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift, +NLEMulticlip.swift, +PlaybackTimeline.swift
- ios/Taption/UX/Release/TimelineScrubSeekCoalescer.swift
- ios/Taption/Core/Common/Diagnostics/AutomationLogger.swift, ios/Taption/test/BetaDeviceTestRunner(+NLE).swift

결론:
세 영역 모두 진짜 리스크는 게이트가 fail-closed로 잘 짜여 있으나 **"게이트를 통과시킬 실제 앱 emission 자체가 없거나(TTI), 통과 경로가 beta 하네스에만 열려 있거나(reopen), 스크럽 seek cadence를 렌더 엔진 종결로 오독할 수 있는(slice-1)"** proof-boundary 착시다. 어느 것도 현재 소스로는 "manual current-session 종결"을 만들 수 없다.

findings:
1. project-open TTI 계측이 앱에 존재하지 않음 (false-confidence 高). `analyze_project_open_timing.py`의 REQUIRED_EVENTS(`project_row_touch_down`, `project_shell_interactive`, `project_subtitles_first_painted`, `media_attach_started/ready`, `waveform_deferred_started`, `project_open_complete`)와 trace 필드(`project_open_trace_id` 등)는 analyzer + test에만 있고 `ios/Taption` 어디에서도 emit되지 않는다. 실기기 로그에 돌리면 전부 `missing_*`로 fail한다 → 이 analyzer는 아직 TTI 증거가 될 수 없다. 게다가 기본 실행 시 max_* threshold가 모두 None이라, 손으로 만든 fixture 로그(순서·존재만 충족)면 실제 지연이 아무리 커도 `status: pass`가 나온다. ACTION_ITEMS의 "measurement gate before tuning"은 미구현 상태다.

2. Photos reopen `player_ready` 종결이 구조적으로 beta 하네스 전용. analyzer의 `player_ready()`는 `player != nil`을 명시적으로 거부하고 `item_status ∈ {ready_to_play,...}`를 요구(좋음). 그러나 `composition_rebuild_completed`(NLEMulticlip:2648)는 rebuild 완료 시점에 `item_status`를 **동기 스냅샷**한다. AVPlayerItem.status→readyToPlay는 비동기라 이 시점엔 보통 `unknown`이다. 따라서 chain의 player_ready 스텝은 `beta_device_test_player_ready`(BetaDeviceTestRunner+NLE.swift:89, 750ms sleep 후 emit) 하네스 이벤트로만 만족된다. 결과: (a) 진짜 수동 reopen이 영상이 정상 복원돼 재생돼도 `missing_player_ready`/failed로 읽히는 false-negative, (b) 반대로 item이 요구한 "connected-iPad manual reopen behavior proof"는 이 analyzer로는 수동 관찰만으로 절대 닫히지 않음 — 사실상 beta 하네스 강제.

3. reopen current-session trace 격리가 launch 단위라 오귀속 위험. 앱은 `project_open_trace_id` 계열을 emit하지 않고 `automation_session_id`만 넣는데, 이는 `AutomationLogger.sessionID = UUID()` **프로세스 launch당 1개**(AutomationLogger.swift:49) 고정이다. reopen analyzer의 SESSION_ID_FIELDS가 이걸 trace로 잡으므로 `--latest-trace`/`--trace-id`는 reopen 단위가 아니라 launch 단위로만 묶인다. 한 launch 내 여러 reopen, 또는 concatenated 로그에서 `first_event`(가장 이른 것) + beta-ready fallback 조합이 **이전 성공 reopen의 ready 이벤트로 실패한 현재 reopen을 종결**시키는 false-positive가 가능하다.

4. slice-1 120Hz/CPU를 max-cadence 스크럽으로 오독 가능 (Group A). 489fd31d6는 `TimelineScrubSeekPerformancePolicy` global-canvas overview FPS를 `maximumDisplayFPS`로, `minimumPreviewFrameDelta`를 항상 1로 올렸다. 이건 AVPlayer **seek preview cadence** 변경이지 retained-surface 렌더 변경이 아니다. `TimelineSnapshot.swift` / `TimelineRenderClock.swift` / `TimelineTrackHostView.swift`는 아직 NEW(미존재)다. 스크럽 중 display-fps 프로브가 ~120Hz로 읽히거나 스크럽이 매끄럽다는 느낌을 slice-1 retained-render 120Hz 종결로 오독하면 안 된다. 오히려 seek cadence 상승은 decode/CPU를 올려 flag-on/off CPU 비교를 오염시킨다.

5. "in-flight seek coalescing" 주석 주장 미검증. TimelineScrubSeekCoalescer는 time-interval + frame-delta≥1로만 coalesce하며 in-flight seek를 추적하지 않는다. 스크럽 콜사이트 `scrubTimelineNavigation`(PlaybackTimeline:362-373)은 coalescer 통과 후 `seek(...)`를 직접 호출하고, 이 지점엔 눈에 보이는 in-flight seek 가드가 없다. 주석의 "decode pressure는 cap이 아니라 in-flight coalescing이 흡수"라는 주장은 `seek()` 구현에 실제 in-flight drop이 있어야만 성립한다(미확인).

unacceptable proof (덱스가 종결 증거로 받아선 안 되는 것):
- `analyze_project_open_timing.py`의 `pass` — 앱이 해당 signpost를 emit하지 않는 한 어떤 로그로도 무의미(합성 fixture pass 포함). threshold 없이 나온 pass도 불가.
- `composition_rebuild_completed`의 `is_player_ready=true`만으로의 reopen 종결(analyzer가 이미 거부하지만, 수동 경로는 ready item_status를 만들 수 없음을 명심).
- 다른 reopen/세션의 `beta_device_test_player_ready ready_to_play`가 현재 reopen 종결로 집계되는 것(launch 단위 trace 한계).
- 스크럽 중 120Hz display-fps 또는 "느낌상 부드러움"을 slice-1 retained-engine 120Hz proof로 사용.

덱스 확인 포인트 (다음에 요구할 정확한 증거):
1. Group D reopen: launch 단위 `automation_session_id`와 **별개의 per-reopen open trace id**를 chain 전체에 stamp하고, `player_ready` 증거를 그 reopen의 동일 AVPlayerItem이 KVO로 실제 `readyToPlay`에 도달한 뒤 샘플링하도록 요구. rebuild 완료 시점 동기 스냅샷 item_status는 종결 증거로 거부. 단일 connected-iPad 수동 reopen + fresh app-container 로그 + `--trace-id=<그 reopen id>`로만 판정.
2. Group D TTI: analyzer를 신뢰하기 전에 앱이 8개 이벤트 + monotonic timestamp + per-open trace id를 실제 emit하는지부터 확인. emit 확인 후에만 명시적 `--max-*` threshold와 함께 실행. 그 전에는 TTI를 "미계측"으로 표기.
3. Group A slice-1: 동일 clip/tier/제스처에서 zoom>1 retained playhead CALayer 경로의 flag-on vs flag-off CPU p95 + true-vsync display-fps 증거를 seek cadence와 **분리**해 요구. seek()에 in-flight seek drop 가드가 실재하는지 먼저 확인한 뒤에만 max-cadence 스크럽을 decode-safe로 인정.

defer (source-owner 경계 밖 — 구현 제안 안 함): 실제 signpost/trace id 계측 구현, readyToPlay KVO 대기 배선, seek in-flight 가드 추가, retained clock/snapshot 신설은 모두 Dex owner 구현 사항. 본 리뷰는 proof-boundary 지적까지만.
