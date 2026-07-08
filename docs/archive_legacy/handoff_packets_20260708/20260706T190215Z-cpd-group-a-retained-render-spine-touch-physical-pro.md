DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T190215Z-cpd
TIMESTAMP=2026-07-06T19:08:02Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T190215Z-cpd.json

I now have enough to produce the read-only review handoff. I verified the full chain: gate wrappers → both analyzers → app-side instrumentation → context classification.

DEX_REVIEW_READY
역할: 크피디
범위: Group A retained render spine + touch physical proof boundary after a409c9d33 (read-only, no edits, dirty worktree 없음/보존, Jammini/Antigravity 미사용)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (Live order, Group A, `nle-render-engine-restructure-retained-surfaces` 314–626, `touch-latency-procreate-class-input-pipeline` 628–695)
- ios/Scripts/run_nle_retained_engine_playhead_probe.sh + test
- ios/Scripts/analyze_nle_perceived_delay.py (retained-engine-v1 profile 전체)
- ios/Scripts/run_beta_device_test.sh (NLE analyzer wiring 428–444, pipefail)
- ios/Scripts/analyze_device_timeline_log.py (two-finger slice 분류/게이트 8455–9110, exit 11154)
- ios/Scripts/run_physical_two_finger_slice_manual_gate.sh
- ios/Scripts/audit_live_action_item_gates.py (touch_event_source 게이팅 441–470, 640–710)
- ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift (ProofContext 4–40, replay 553–700, physical callback wrap 1147–1233)
- ios/Taption/UI/Release/EditorCanvasView+Actions.swift (stamp 471–660, context 848–854)

결론:
1. **터치 물리 게이트는 replay 대해서는 false-pass 불가 — 이중 방어 확인됨.** replay 경로(`performAutomationTwoFingerSliceReplay`)는 `isTwoFingerSliceReplayActive=true`를 먼저 세팅하고 `withPhysicalUITouchCallback`을 절대 감싸지 않는다. 앱 stamp 로직(`if replay … else if physical`)과 analyzer 분류(`is_two_finger_slice_replay`를 physical보다 먼저 체크)가 둘 다 replay 우선이라, `touch_replay_source` 태그가 붙는 한 replay가 `touch_event_source=ui_touch` physical 카운터로 새는 경로는 없다. `touch_event_source=ui_touch` 요구 추가는 이 구멍을 실제로 닫았다.
2. **하지만 물리 게이트는 "XCUITest 합성 UITouch"를 여전히 physical로 오분류할 수 있다 (남은 false-confidence 경계).** `touch_event_source=ui_touch` + `touch_surface_event_path=physical_uikit_callback`는 "real UIKit callback vs internal replay"만 구분하지, "사람 손가락 vs XCUITest가 주입한 UITouch"는 구분하지 못한다. XCUITest 합성 터치도 `touchesBegan/Moved/Ended`를 거쳐 `finishCurrentMode`→`withPhysicalUITouchCallback`로 들어가 `touch_replay_source` 없이 physical 필드가 찍힌다. 현재는 "수동 operator 게이트"라는 운영 관행과 "XCUITest가 same-direction 2-finger slice를 안정적으로 만들기 어렵다"는 실무적 사실에만 의존하고, provenance 필드로는 보증되지 않는다.
3. **slice-1 retained playhead proof harness는 자기 go/no-go 기준을 기계로 강제하지 못한다 (weak).** ACTION_ITEMS 425–431의 핵심 게이트는 "flag-on CPU ≤ flag-off"인데, `run_nle_retained_engine_playhead_probe.sh`는 `AISS_NLE_RENDER_SPINE=1` 단일 패스만 돌리고, flag-off 대조 실행도, 두 analyzer 어디에도 flag-on≤flag-off 비교 로직도 없다. `--max-cpu-p95 80`은 절대 상한일 뿐이고, 이 80은 legacy text-visible 프로브와 같은 값이라 "개선"을 증명하지 못한다. 이 상태로 device pass가 나와도 slice-1 go/no-go로는 불완전하다.
4. **강한 게이트(120Hz/CPU/frame-drop/observer)는 device analyzer 쪽에 있고 실제로 blocking임은 확인됨.** `run_beta_device_test.sh`는 `set -euo pipefail`이고 `analyze_device_timeline_log.py | tee`에서 analyzer가 exit 5를 내면 pipeline이 실패해 run이 abort된다. 즉 `--min-display-fps 119 --max-cpu-p95 80 --max-frame-drop-count 0 --require-observer-source-bound --require-display-observer-decoupled --require-frame-drop-evidence`는 non-blocking이 아니다. (이건 강점.) 다만 sample floor가 `--min-playback-samples 1 --min-render-packet-samples 1`, engine_render_profile가 `layer_node_count≥1`·`frame_input_sample_count≥1` 단 1샘플로 통과하므로, "지속 120Hz"가 아니라 "한 순간 통과"가 가능하다. `--min-display-fps`가 display_fps_max(peak)를 보는지 sustained/p95를 보는지 Dex가 확인 필요(현재 summary는 `display_fps_max`만 노출).

findings (심각도순):
- F1 (proof gap, 최우선): slice-1 harness에 flag-off 대조 + flag-on≤flag-off 비교 게이트가 없음. → 안전 다음 슬라이스: `run_nle_retained_engine_playhead_probe.sh`에 `AISS_NLE_RENDER_SPINE=0` 짝 실행 + 두 요약 JSON 비교 스텝(또는 `analyze_nle_perceived_delay.py`에 `--baseline-summary`/CPU delta 게이트) 추가. 보호된 timeline 런타임 파일 안 건드림, Owner files에 명시된 `ios/Scripts/* analyzer gate profiles` 범위라 non-overlap. 파일: `ios/Scripts/run_nle_retained_engine_playhead_probe.sh`, `ios/Scripts/analyze_nle_perceived_delay.py`(+ `test_analyze_nle_perceived_delay.py`, `test_run_nle_retained_engine_playhead_probe.py`).
- F2 (weak sample thresholds): retained-engine-v1의 `ENGINE_RENDER_PROFILE_MIN_THRESHOLDS`와 device analyzer `--min-*-samples 1`이 1샘플 통과 허용. → `frame_input_sample_count`/render-packet/playback sample floor를 프로브 창×~120Hz에 맞게 상향, `layer_pool_reuse_count>0`(per-frame heap alloc-zero 직접 증거) 추가 제안. 파일: `ios/Scripts/analyze_nle_perceived_delay.py`(GATE thresholds), `run_nle_retained_engine_playhead_probe.sh`(min-sample args).
- F3 (false-confidence, 물리 터치): XCUITest 합성 UITouch가 physical로 집계될 수 있음. → 앱이 UI-test 런너 attach(`NSClassFromString("XCTest")`) 또는 전용 env를 감지해 `touch_input_provenance=xctest_synthetic` 같은 마커를 stamp하고, `is_two_finger_slice_physical_uitouch`가 그 마커 부재(human/manual)를 추가 요구하도록 강화. 파일: `ios/Taption/UI/Release/EditorCanvasView+Actions.swift`(475–479, 574–578, 649–651), `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`(1570–1580 stamp), `ios/Scripts/analyze_device_timeline_log.py`(8541–8547 physical 판정), `ios/Scripts/audit_live_action_item_gates.py`(443–448 source 검증) + 해당 테스트. ※ 이건 앱 런타임/터치 파일 수정이라 Dex 직접 owner이며 보조1(UIKit touch source parity)과 경계가 겹치므로, 구현 전 소유권 분리 필요(보조1은 audit, Dex는 stamp/analyzer).
- F4 (확인 필요): `--min-display-fps`가 peak(display_fps_max) 기준인지 sustained/p95 기준인지 Dex가 `analyze_device_timeline_log.py`에서 재확인. peak 기준이면 "지속 120Hz"를 증명하지 못함.

defer (이번 read-only 범위 밖 / 후속):
- Metal phase-3, subtitle-track pooled CALayer(slice 5) 관련은 손대지 않음 — slice-1 go/no-go 전.
- `TimelineDragPreviewClock` 삭제 게이트/6a input mailbox 구현 검토는 device 2연속 pass 전이라 defer.
- F3 앱측 provenance 구현은 보조1/Dex 소유권 분리 결정 전이라 draft만, 구현 보류.
- `analyze_device_timeline_log.py`(11000+줄) 전체 감사, morning/comprehensive report 경로는 미열람.

덱스 확인 포인트:
1. 채택/수정채택 판정: F1(flag-off 대조 게이트)을 slice-1 device proof 직전 "안전 다음 슬라이스"로 승인할지 — 보호 timeline 런타임 미변경, Owner files의 analyzer-profile 범위라 non-overlap.
2. F3 소유권 분리: XCUITest provenance 마커를 Dex 직접(앱 stamp+analyzer)으로 갈지, audit-only는 보조1에 남길지.
3. F4: `--min-display-fps 119`가 peak인지 sustained인지 확정 후 필요 시 sustained p95 게이트로 승격할지.
4. slice-1 device proof는 이 harness 강화(F1+F2) 이후 실행 권장 — 현재 wrapper 단독으로는 "flag-on CPU ≤ flag-off" go/no-go를 증명하지 못함.
5. 물리 2-finger 게이트: replay false-pass는 닫혔음 확인됨. 남은 blocker는 순수 current-session physical UITouch 수집이며, 게이트 자체는 건전(수동 operator 경로 유지).
