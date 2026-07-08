DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T103902Z-cpd
TIMESTAMP=2026-07-06T10:43:03Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T103902Z-cpd.json

역할: 크피디 (KPD, Claude Code bounded support delegate — Read/Grep/Glob only, 파일 미수정)
범위: post-C162 clean main; ACTION_ITEMS.md item #1(`touch-latency-procreate-class-input-pipeline`) Remaining actions #6 + NLE100 반응속도 / 앱 실행속도 / 자막 생성속도 최적화

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md`
- `ios/Taption/TaptionApp.swift`
- `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift` (1–1229 + 핵심 함수)
- `ios/Taption/UI/Release/ContentViewModel+Waveform.swift` (applyWaveformLoadProgress 외 367–516)
- `ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift` (1–60)
- `ios/Taption/UX/Release/VideoPlaybackUXController.swift` (AVPlayerItem 생성부)
- grep 근거: `TimelineViewportCanvas.swift:798`, 렌더클록/웨이브폼 20파일 fan-out

---

결론:
이번 턴 최고 효과/리스크 비 slice는 **신규 코드 최적화가 아니라, item #1 Remaining actions #6이 명시적으로 요구한 "per-interaction 프레임 예산 로그"(p95 frame time / dropped frames / publish count / layout count / AVPlayer item rebuild count)를 먼저 심는 계측 slice**다. 근거: (a) 큐가 "Remaining acceleration ideas should start from fresh post-C161 proof"라고 못박았는데 그 fresh proof 하네스가 아직 코드에 없음, (b) 순수 로깅이라 렌더링/타이밍 semantics를 바꾸지 않아 protected 파일 behavior 리스크가 낮음, (c) iPad 미연결이라도 simulator/build/analyzer로 증명 가능. 이 slice가 있어야 retained CALayer/Metal vs proxy-frame scrub 중 무엇을 할지 근거로 고를 수 있다(현재는 어느 것이 실제 병목인지 미측정 상태).

---

findings:

**(1) 지금 live item에서 제거 가능한 항목 — 없음 (코드 관점 1건은 device-proof만 남음)**
- 상위 5개(#1~#5)는 전부 connected-iPad proof에서 막혀 있고 iPad 미연결이라 이번 턴 code-close 불가.
- 코드가 사실상 다 landing된 항목: **#3 `manual-vad-menu-and-explicit-speech-region-detection`** — Current progress 1–11 모두 구현/테스트/빌드 완료, Remaining actions는 오직 2개(미디어 오픈 시 no-auto-VAD 시각 proof, multiclip overlay sync 시각 proof)뿐이며 둘 다 iPad 시각 proof. → 삭제 불가, 그러나 "device-proof only" 라벨로 압축 가능.
- item #1 Remaining actions #6 자체에서 제거 가능한 것: **actionable residue는 딱 2개**("retained CALayer/Metal timeline surfaces" 또는 "fresh post-C161 primitive reduction" + "device log budget")뿐. 나머지 C132~C161 landed 나열 산문은 `complete_action_item.md`로 이관하고 한 줄 포인터만 남기는 docs 압축 대상.

**(2) 실제 병목 후보 3개 (근거 파일/함수)**
- **B1 — 측정 부재(메타 병목).** `TimelineViewportCanvas.swift:798`에 `c117_render_clock_body_publish_count`만 존재. grep 결과 `p95_frame|dropped_frame|layout_count|item_rebuild` 전부 미구현. 즉 NLE 반응속도의 실제 병목이 render publish인지 layout인지 AVPlayer rebuild인지 **현재 근거 없이 추정만** 가능. 큐가 요구한 예산 로그가 이 gap.
- **B2 — AVPlayer item rebuild(scrub/edit 반응).** `VideoPlaybackUXController.swift:237-238 makeLightweightPlayer`가 `AVPlayerItem(asset:)`을 만들지만 rebuild counter가 없음. NLE multiclip trim/move/delete가 composition/item을 재생성하면 scrub 지연의 유력 원인. 큐 #6이 "edit-time proxy frame snapshots for scrubbing instead of live AV composition rebuilds"로 직접 지목. 미계측이라 빈도 불명.
- **B3 — 웨이브폼 partial마다 전체 저해상 캐시 재빌드(첫 로드 비용).** `ContentViewModel+Waveform.swift:384 applyWaveformLoadProgress`가 accepted partial마다 `WaveformLowResolutionCache.build(peaks: 전체, ...)`를 재실행(O(peaks×levels) 반복). `shouldRecordProgress`로 빈도는 bounded되었으나 긴 미디어에서 잔여 first-load CPU 후보. (자막 생성속도 쪽 `makeWhisperProgressiveSnapshotApplyPlan`은 C159로 single row-stats pass + `Task.detached(.utility)` off-main 이미 완화됨 → 이번 턴 대상 아님, protected 취급.)

**(3) 추천 patch slice 1개 — "per-interaction 프레임 예산 계측 + analyzer 게이트"**
- 내용: 렌더클록 body / playback tick / layout pass / AVPlayerItem 생성 지점에서 **passive 샘플링**만 하여 한 interaction 종료 시 `nle_interaction_frame_budget` automation 이벤트 1건(`p95_frame_ms`, `dropped_frame_count`, `publish_count`, `layout_count`, `avplayer_item_rebuild_count`)을 emit. 신규 aggregator + analyzer 확장.
- touched files (Dex 구현용 제안):
  - NEW `ios/Taption/UX/Release/TimelineInteractionFrameBudget.swift` (비-protected 신규 aggregator)
  - `ios/Taption/UX/Release/TimelinePlaybackRenderClockPublishPolicy.swift` (비-protected; frame/publish 카운터 hook)
  - `ios/Taption/UX/Release/VideoPlaybackUXController.swift` (비-protected; item rebuild counter 증가 — makeLightweightPlayer / replaceCurrentItem)
  - `ios/Scripts/analyze_nle_perceived_delay.py` + `ios/Scripts/test_analyze_nle_perceived_delay.py` (신규 필드 gate + unit test)
  - (선택) layout_count 샘플은 render clock 경유로만 받고 `TimelineViewportCanvas.swift`는 **읽기 전용 1-line sample**로 최소화 — 이 파일 편집은 리스크로 별도 표시(아래 defer 참조).
- focused simulator/build commands:
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  - `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py`
  - `cd ios && Scripts/build_simulator.sh` (iPad 미연결이므로 simulator로 이벤트 emit 관찰)
  - (신규 aggregator 단위) `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:...FrameBudget -quiet`

**(4) docs 업데이트 방침**
- `ACTION_ITEMS.md` item #1 Remaining actions #6: 병합 후 "device log budget(p95/dropped/publish/layout/AVPlayer rebuild per interaction)"을 landed로 표기, retained CALayer/Metal slice는 "이 예산 로그의 첫 측정치 기준으로 착수"로 재기술. C132~C161 landed 나열은 `complete_action_item.md`로 이관 + 한 줄 포인터.
- item #1은 **닫지 않는다** — physical same-direction two-finger UITouch proof 미충족 유지.
- `docs/quality_validation/test_result.md`: Dex 검증 시 신규 analyzer gate row 추가(로컬/simulator 게이트임을 명시, connected-device proof와 분리).
- `AGENTS.md` 체크포인트/버전은 이번 slice에서 bump 안 함(계측만, release 무관).

**(5) 이번 턴 건드리면 안 되는 protected/risky 파일**
- AGENTS.md "건드리지 말아야 할 영역" 전체: `TimelineTrackpadView`, `TimelineViewportCanvas`, `TimelineViewportState`, `TimelineTrackpadGesturePolicy`, `TimelineTrackpadCompletionPolicy`, `SubtitleBoundaryDragging/Snapping`, `PairedFileResolver`, `SubtitleTextSliceControlView`, `TouchWidgetPopupViews`, `TimelineSubtitleSegmentVisuals`, `SubtitleEditHistoryFocusResolver`, `ContentViewModel.swift`, `Pad/*`, `Phone/*`, `TaptionOrientationPolicy`, `Monetization/*`, `AdMobHomeBannerView`, `SubtitleVideoExportRenderer`, `SubtitleOverlayPresentationMetrics`, `SubtitleSegmentRenderWindow`, `AppUILocalization`, `AppUIStrings`, `HelpContent`.
- 자막 timing semantics/off-main 최적화 경로 `ContentViewModel+WhisperProgressiveRecognition.swift` — C159로 이미 완화, 이번 turn 미변경(자막 생성속도는 계측 결과 확인 전 손대지 않음).
- 리스크 표시: 계측은 반드시 **passive**여야 하며 render-clock throttle/publish 타이밍(TimelineRenderPerformanceTuning의 deferral/throttle 상태)을 절대 바꾸지 말 것. `TimelineViewportCanvas`는 protected이므로 여기에 sampling을 넣어야 하면 Dex가 직접, 최소 1-line 읽기 전용으로.
- release/commit/push/version bump/TestFlight/계정·결제·광고 콘솔 결정 없음.

defer:
- physical two-finger UITouch proof, connected-iPad VAD 시각 proof, multiclip overlay sync proof — iPad 미연결로 이번 턴 불가(측정 하네스만 준비).
- retained CALayer/Metal timeline surface 및 proxy-frame scrub 실제 구현 — 신규 예산 로그 첫 측정치가 병목을 지목한 뒤 착수(현재 미측정이라 착수 근거 부족).
- 웨이브폼 partial 캐시 재빌드(B3) 최적화 — 계측으로 first-load CPU 기여 확인 후 별도 slice.

덱스 확인 포인트:
1. 이번 slice를 "계측 우선(instrumentation-first)"으로 채택할지, 아니면 곧장 retained-layer 구현으로 갈지 — KPD 판단은 미측정 상태이므로 계측 우선 권장(evidence-first, hypothesis-driven 규율 부합).
2. 신규 aggregator를 `TimelineViewportCanvas`(protected) 밖 `TimelinePlaybackRenderClockPublishPolicy`/신규 파일로 두는 배치 승인 여부, 그리고 `TimelineViewportCanvas` 내부 1-line sample이 필요할 경우 Dex 직접 처리 확인.
3. `analyze_nle_perceived_delay.py` 게이트에 신규 필드를 추가할 때 기존 `playback_start` alias 23-test 통과를 깨지 않는 하위호환 방식(신규 optional 필드) 채택 확인.
4. item #1 Remaining actions #6의 C132~C161 landed 산문을 `complete_action_item.md`로 이관하는 docs 압축을 이번 배치에 포함할지, 별도 docs-only 턴으로 뺄지.
