DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T102514Z-cpd
TIMESTAMP=2026-07-06T10:30:42Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T102514Z-cpd.json

역할: 크피디 (KPD, Claude Code CLI bounded support delegate)
범위: post-C161 `docs/planning_queue/ACTION_ITEMS.md` item #1 `touch-latency-procreate-class-input-pipeline` Remaining actions #6, plus NLE/global-canvas/subtitle-frame-track/waveform/Whisper/app-launch hot paths. 코드 수정 없음 / iPad 미연결 → closure 없음 / simulator·source·build proof 가능한 진행 slice만 판단.

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md
- ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift (전반부 + apply/plan/publish 경로)
- ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift
- ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift (geometry + signature + cache owner)
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift (body 681~849, cache 클래스 120~389, layout+2259~2465 참조)
- ios/Taption/UI/Release/SubtitleFrameTrackView+Layout.swift
- ios/Taption/UI/Release/SubtitleFrameTrackTextLayoutPassCache.swift
- ios/Taption/UX/Release/SubtitleSegmentSplitPreview.swift
- ios/Scripts/analyze_nle_perceived_delay.py (budget/gate 필드 확인)

---

## 결론 (요청 6항목)

### (1) 현재 live item에서 제거 가능한 항목 판단
- **item #1 자체는 simulator로 close 불가**입니다. 유일한 open blocker는 physical same-direction two-finger UITouch slice proof(`touch_event_source=ui_touch`)이며 이는 connected-iPad 전용입니다. 즉 iPad 미연결 상태에서 item #1은 진행만 가능하고 완료는 불가 → 대표님 목표("closure 하지 말고 진행 slice")와 정확히 일치.
- **제거(이관) 권장 대상은 Remaining action #6 본문**입니다. 현재 #6은 C132~C161 landed 목록을 통째로 인라인한 changelog로 비대해져 있습니다. C114/C116/C117/C119/C124/C132 gate는 이미 문장 안에서 "no longer active blockers"로 명시됨. 이 완료 인벤토리는 `complete_action_item.md`로 이관하고, #6에는 forward-looking 문장 두 개만 남기는 doc-hygiene 제거가 안전합니다: (a) "next optional speed slice = retained CALayer/Metal 또는 fresh post-C161 primitive reduction, 더 이상 strict text-visible gate의 required blocker 아님", (b) "device log budget(p95 frame time / dropped frames / publish / layout / AVPlayer rebuild count) 필요".
- **제거하면 안 되는 것**: #7/#9(waveform·VAD cache) — 이건 simulator slice가 아니라 connected-device `cache_hit=true` proof gate이므로 미연결 상태에선 손대지 말고 그대로 보류. #8 source-space/timeline-space invariant도 보존 필수.

### (2) post-C161 실제 병목 후보 3개 (근거 포함)
1. **Global canvas per-body-eval O(N) signature 재구성** — `SubtitleGlobalCanvasSnapshotGeometryCacheOwner.geometry(...)`는 매 body 평가마다 `SubtitleGlobalCanvasGeometrySignature`를 새로 만든다: 전체 subtitles를 `SubtitleSignature`로 map(각 4회 rounded mult) + overlappingIDs sort + clips map. geometry 결과는 캐시되지만 **cache key 자체가 O(N) 할당+비교**다. frame track과 달리 여기선 항상 fresh array를 만들어 Swift Array `==`의 CoW buffer-identity fast-path를 못 탄다 → playback marker-bucket tick마다 순수 오버헤드. (빈도는 marker bucket으로 device-pixel 단위 throttle되어 있어 효과는 中.)
2. **Whisper progressive placeholder-timeline 전량 재구성/renumber (window packet당)** — `makeWhisperProgressiveSnapshotApplyPlan`은 off-main(C159/C161로 Task.detached utility화, 잘 됨)이지만 매 snapshot마다 `whisperProgressivePlaceholderSegments(around:duration:fps:)` 전체 gap 타임라인 재생성 + `(recognized+placeholder)` 전량 sort + `SubtitleTimelineRows.renumber` + 그 뒤 `makeWhisperProgressiveSubtitlePublishPatch` O(N) diff. 긴 클립 장시간 인식에서 window packet마다 O(전체 타임라인). off-main이 main-actor stall은 막지만 반복 O(N) 작업량 자체는 남음. (subtitle timing semantics 인접 → 리스크 中.)
3. **Retained CALayer/Metal-backed timeline surfaces** — raw 잠재 효과는 가장 큼(waveform/subtitle/global chrome를 매 tick SwiftUI `Canvas` 재드로우 대신 retained surface로). 그러나 **protected owner 파일(TimelineViewportCanvas / 타임라인·터치위젯 no-touch 영역) 대량 개입 + GPU frame-time은 simulator로 신뢰 proof 불가(device-only)** → 이번 미연결 slice로는 부적합. 후보로만 기록.

부가 확인: waveform은 C150/C152/C156 + `WaveformColumnRenderCache`/retained window로 이미 정리, app launch는 C157/C158(temp-workspace scan deferral + built-in font normalization)로 정리됨 → 둘 다 diminishing returns. frame track block-collection 캐시는 split preview 없을 때 `SubtitleSegmentSplitPreview.rows`가 `context.subtitles`를 **동일 CoW buffer 그대로 반환**(SubtitleSegmentSplitPreview.swift:17)하므로 playback hot path에서 signature 비교가 O(1)로 이미 효율적 — 여기는 건드릴 필요 없음(중요: block-collection은 병목 아님).

### (3) 가장 큰 효과 / 낮은 리스크 patch slice 1개 (추천)
**추천: "post-C161 fresh simulator perceived-delay/render budget baseline" 계측 slice.** (retained CALayer/Metal 아님)
- 근거: 남은 memoization은 전부 diminishing이고 hot playback path는 이미 O(1)에 가깝다. 어느 후보(#2-1 global-canvas vs #2-3 retained surface)가 실제로 남은 main-actor 시간을 먹는지 **fresh post-C161 proof가 없다** — action #6 본문 스스로가 "Remaining acceleration ideas should start from fresh post-C161 proof" + "device log budget(p95 frame time/dropped/publish/layout/AVPlayer rebuild) 필요"를 요구한다. AGENTS.md "추측보다 증거를 우선" + doom-loop 규율과도 정합.
- 내용: 이미 존재하는 진단 카운터를 analyzer gate로 승격. `analyze_nle_perceived_delay.py`는 이미 `playback_position_publish_count`, `c117_*_publish_count`, `playback_toggle_start_command_p95_ms`, `touch_move_to_visual_p95_ms`를 게이트한다. 여기에 **이미 emit되는** global-canvas `hit/rebuild count`, frame-track `visibleLayout miss/rebuild`, `text-layout-pass rebuild`, AVPlayer item rebuild count를 per-interaction budget 필드로 묶어 fresh simulator scrub/playback 프로파일 한 장을 생성한다.
- 이 slice가 최선인 이유: 완전 simulator/unittest-provable, protected drawing owner 파일 무개입, subtitle timing semantics 무변경 → **리스크 최저**. 그리고 이 프로파일이 나오면 다음 실제 코드 patch(#2-1 global-canvas signature O(1)화가 가치 있는지 vs 바로 retained surface로 갈지)를 추측이 아니라 수치로 고를 수 있게 해준다 = **효과/리스크 비 최고**.
- 이 baseline 위에서의 **top 후속 코드 slice**(프로파일이 global-canvas rebuild/tick을 유의미하게 보이면 실행): global-canvas signature를 ContentViewModel의 subtitle mutation revision token(+ totalFrames/fpsMilliframe/overlappingIDs-hash/clips revision)으로 key하여 per-eval O(N) map을 O(1) 비교로 축소. 이것도 순수 로직·unit-testable·UI 무변경(LOW risk).

### (4) touched files (추천 slice 기준, 예상)
- `ios/Scripts/analyze_nle_perceived_delay.py` (budget 필드/gate 추가)
- `ios/Scripts/test_analyze_nle_perceived_delay.py` (신규 필드 통과/실패 케이스)
- 진단 emit 보강이 필요하면 최소 범위로: `ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift`(cache hit/rebuild를 automation log로 노출 — 현재 카운터는 있으나 로그 emit 여부 덱스가 확인) 및 frame-track diagnostics 집계 지점. **주의: 타임라인/터치위젯 no-touch 영역(TimelineViewportCanvas, TimelineTrackpad*, SubtitleBoundary*)은 건드리지 않음.**
- 후속 O(1) 코드 slice로 넘어갈 경우에만: `ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift`(signature struct) + `ContentViewModel`의 subtitle revision token 노출.

### (5) focused simulator/build commands
```bash
# analyzer 단위 게이트 (가장 싼 proof 먼저)
python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py

# generic iOS build (컴파일 무결성)
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet

# 필요 시 simulator 프로파일 캡처 (실기기 미연결이므로 simulator만)
cd ios && Scripts/build_simulator.sh
cd ios && Scripts/capture_simulator_snapshot.sh
```
(전체 simulator regression은 대표님 요청 시에만. touch item #1 자체 close용 `--require-xcui-trackpad-two-finger-slice-proof`는 physical body 없이는 돌리지 않음.)

### (6) 완료 후 문서 처리 방침 (덱스 handoff)
- **ACTION_ITEMS.md**: (a) item #1 Remaining action #6의 C132~C161 landed 인벤토리를 `complete_action_item.md`로 이관, #6엔 forward-looking 2문장만 유지. (b) 채택 시 #6에 "post-C161 fresh simulator budget baseline" sub-action을 신규 추가하고 근거 필드(p95/publish/layout/geometry-rebuild/AVPlayer-rebuild)를 명시. item #1의 physical UITouch open blocker와 order(1/10)는 변경 금지.
- **complete_action_item.md**: 이관된 C-series 요약 + (baseline slice 완료 시) analyzer 통과 필드/커맨드 근거 append.
- **test_result.md**: baseline slice 완료 시 최신 snapshot row에 analyzer 통과 수치(추가 budget 필드 포함)만 갱신. build/install은 behavior proof 아님을 명시.
- **HANDOFF.md**: 새 채팅 continuity 필요 시에만 갱신.
- 판정 라벨은 덱스가 부여(채택/수정채택/보류/폐기). release/commit/push/version-bump은 크피디 범위 밖 — 미수행.

## findings
- F1 (中/제거): item #1 #6 본문이 landed C-series changelog로 비대 → complete_action_item.md 이관 대상. item #1 close는 device-only.
- F2 (中/perf): global-canvas geometry cache는 결과는 캐시하나 **signature를 매 body-eval O(N) 재구성**(CoW fast-path 미적용). 실제 hot 후보.
- F3 (中/perf): Whisper progressive는 window packet마다 placeholder 전량 재생성+renumber+diff. off-main이나 O(N) 작업량 잔존.
- F4 (참고/오탐 방지): frame-track block-collection 캐시는 split preview 없을 때 동일 buffer 반환으로 이미 O(1) — 병목 아님, 손대지 말 것.
- F5 (리스크): retained CALayer/Metal은 최대 효과지만 protected owner 파일 + device GPU proof 필요 → 이번 미연결 slice 부적합, 후보 보류.

## defer
- retained CALayer/Metal timeline surface 구현 (device frame-time proof 필요 시점까지).
- waveform/VAD `cache_hit=true` device proof(#7/#9), keyboard-stuck(#2) affected-workflow proof, Medium lifecycle(#5) — 전부 connected-iPad 전용.
- global-canvas signature O(1) 코드 patch는 baseline 프로파일이 rebuild 비용을 확증한 뒤 실행(evidence-gated).

## 덱스 확인 포인트
1. 추천 slice를 "계측 baseline"으로 채택할지, 아니면 계측 생략하고 바로 global-canvas signature O(1) 코드 patch로 갈지 — 대표님/덱스 판단 필요(나는 evidence-first로 baseline 우선 권장).
2. SubtitleGlobalCanvasView의 hit/rebuild 카운터가 이미 automation log로 emit되는지(안 되면 최소 emit 추가 필요). 덱스가 로그 필드 존재 여부 확인 요망.
3. #6 changelog 이관 시 어느 문장을 live로 남길지 최종 결정(문서 편집은 덱스 owner).
4. simulator 프로파일 캡처 시 사용할 표준 fixture 미디어/줌 조건 지정(재현성 위해).
