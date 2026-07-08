DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T125256Z-cpd
TIMESTAMP=2026-07-06T12:56:09Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T125256Z-cpd.json

I have enough to produce the design handoff. I did not modify any files; output follows the handoff contract.

---

DEX_REVIEW_READY
역할: 크피디
범위: NLE render-engine executor lane kickoff — Slice-0 잔여 + Slice-1 spine 구현 설계(read/search only, 코드 미수정)

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (`nle-render-engine-restructure-retained-surfaces`, 58–320)
- docs/agent_communication/sentinel/handoffs/20260706T125003Z-cpd-claim-nle-render-engine-executor-lane.md
- docs/agent_communication/sentinel/handoffs/20260706T121312Z-cpd-nle-render-engine-slice-0-f2-diagnostic-guard.md
- ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift (전체 172줄)
- ios/TaptionTests/Core/TimelineRenderPerformanceTuningTests.swift (전체)
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift (`scrubTimelineNavigation`, 333–416)
- ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift (`prewarmWhisper…`, 805–844)
- ios/Taption/UI/Release/TimelineViewportCanvas.swift (render-clock 시작/설정, 1115–1170)
- flag 소비처 8개 파일 grep(아래 표), `AISS_*` env writer grep(setenv/launchEnvironment)

결론:
대표님 owner-directed lane claim은 이해했고, 매니저(덱스)가 최종 리뷰/채택/커밋/메인 push/release/디바이스 proof owner라는 경계도 반영했습니다. 요청대로 **코드는 한 줄도 수정하지 않고** dirty worktree(live_action_item runbook 4개)를 보존했으며, 아래는 read/search 기반 파일별 변경계획·충돌위험·삭제manifest·검증명령·보류위험 handoff입니다. 핵심 발견 2가지를 먼저 올립니다:

- **[C1] "NSLock+getenv 제거"는 그대로 실행하면 correctness 회귀입니다.** `TimelineRenderPerformanceTuning`의 NSLock은 getenv를 지키는 락이 **아니라**, Whisper 인식 스레드가 런타임에 쓰고 render-clock이 읽는 4개 mutable deferral setpoint(`…SuppressedUntilUptime`/`…ThrottledUntilUptime`/`…DeferredUntilUptime`×2)를 지키는 cross-thread 락입니다. env flag(launch 불변)와 deferral state(런타임 가변)를 한 refactor로 뭉개면 STT 프리웜 후 throttle/defer가 깨집니다. → **frozen struct는 env flag 6개만 얼리고, deferral quartet의 락은 유지**해야 합니다.
- **[C2] launch-freeze는 in-process setenv 유닛테스트 1건을 깹니다.** `ios/TaptionTests/Core/WaveformLowResolutionCacheTests.swift:270`이 프로세스 실행 중 `setenv("AISS_WAVEFORM_COLUMNS_MODE", …)` 후 `waveformColumnMode`를 live로 읽어 검증합니다. `static let`로 launch-freeze하면 이 setenv가 no-op이 되어 테스트가 실패합니다. (UITests의 3케이스는 `launchEnvironment`로 **프로세스 실행 전** 주입이라 freeze와 무관.)

findings:

**A. Slice-0a — Launch-resolved frozen flag struct (owner 파일: `TimelineRenderPerformanceTuning.swift` 단일)**
- 변경계획:
  1. 순수 env 파생 6값을 `static let resolved`(nested `struct ResolvedFlags: Sendable`, 모든 필드 `let`)으로 launch 1회 해석. Swift `static let`이 thread-safe once-init을 보장하므로 이 6개엔 락 불필요.
     - 대상 6: `usesSubtitleSegmentDrawingGroup`, static-diagnostics의 **env 부분만**, `usesAsyncWaveformCanvas`, `usesAsyncTimelineRulerCanvas`, `subtitleRenderWindowMarginFactor`, `waveformColumnMode`.
  2. `usesSubtitleStaticRenderDiagnosticsLogging`는 **hybrid**(env AND 런타임 suppression 락 read)이므로 분리: `staticRenderDiagnosticsEnabledByFlag`(frozen) + suppression 게이트(락 유지)를 합성하는 computed로 남김. 시맨틱 불변.
  3. deferral quartet setter/getter(`throttle…`/`defer…`/`should…`)와 그 NSLock은 **그대로 유지**(또는 별개 티켓으로 `OSAllocatedUnfairLock` 검토, 이번 슬라이스 밖).
  4. public 정적 접근자 이름(`.usesX`, `.playbackRenderClockDisplayFPS(…)` 등)은 전부 보존 → 8개 소비처 call-site 변경 0.
- 충돌위험: **낮음.** 소비처 8파일(아래)은 전부 read-only 접근자 사용, 시그니처 불변이면 무변경. 이 파일은 owner 보호목록이 아님(`Core/Common/Utilities`), 보조1/2/3 범위(keyboard/screenshot/docs)와 겹치지 않음.

| 소비처 파일 | 접근자 | freeze 후 영향 |
|---|---|---|
| ContentViewModel+Playback.swift:1447 | `postSTTPlaybackVisualActivationDelay` | 무변경(const) |
| TimelineViewportCanvas.swift:1126,1158 | defer/displayFPS | 무변경(deferral은 락 유지) |
| TimelineRulerView.swift:49 | `usesAsyncTimelineRulerCanvas` | frozen read, 무변경 |
| SubtitleSegmentRenderWindow.swift:19 | `subtitleRenderWindowMarginFactor` | frozen read, 무변경 |
| WaveformPanelView.swift:516 / DetailedWaveformView.swift:75 / WaveformFallbackTimelineView.swift:25 | `usesAsyncWaveformCanvas` | frozen read, 무변경 |
| ContentViewModel+WhisperProgressiveRecognition.swift:814–836 | suppress/throttle/defer setter | 락 유지 필수(C1) |
| SegmentTimelineChromeStyleResolver.swift:2983 | `usesSubtitleSegmentDrawingGroup` | frozen read, 무변경 |
| SubtitleFrameTrackView.swift:2359,2415 | `usesSubtitleStaticRenderDiagnosticsLogging` | hybrid 유지(C1) |
| WaveformLowResolutionCache.swift:142,151 / WaveformColumnRenderCache.swift:42 | `waveformColumnMode` | frozen read + **C2 테스트 rewrite 필요** |

- 삭제manifest(Slice-0a): 신규 타입 추가 없음(대표님 wrapper-minimization 지시 준수 — frozen struct는 기존 per-check getenv 경로를 **대체**하는 것이지 추가가 아님). 삭제 대상은 per-check `environmentValue()` 반복 호출 경로뿐. `TimelineRenderPerformanceTuning` enum 밖 신규 파일 0.
- 기존 테스트 grandfather: `TimelineRenderPerformanceTuningTests.swift`의 deferral 테스트(18–55)는 락 유지 시 그대로 통과. `WaveformLowResolutionCacheTests.swift:268–275`는 setenv→injection 방식으로 **동일 PR에서 rewrite 필요**(C2).

**B. Slice-0 F2 잔여 — `timeline_drag_preview_updated` payload/sink guard**
- 상태: 앞선 F2 진단 handoff(20260706T121312Z)에서 원인·최소수정을 이미 제출. 요지 재확인: 16-key payload dict가 `shouldSeek` 무관하게 매 tick build/emit(PlaybackTimeline.swift:370–394), `logAutomation` 유일 가드는 `previewMode`뿐.
- 권고 최소수정(우선순위): ①`logAutomation(_:fields:)`의 `fields`를 `@autoclosure`로 → preview dict alloc 제거, call-site 0 변경. **단독으론 실기기 tick당 파일 I/O 미해결.** ②capture-enable 게이트(예 `AISS_AUTOMATION_LOG_PATH` 세팅 여부) 추가 시 출하 앱 no-op — **emit 기본동작 변경이라 KPD 단독 채택 금지, 덱스 판정 필요.**
- 충돌위험: ContentViewModel+PlaybackTimeline / +Import / AutomationLogger는 Slice-1 spine 신규파일과 물리적으로 안 겹침. 단 `ios/TaptionTests/UI/ContentViewModelTests+Boundary.swift`가 이 이벤트를 assert하므로 게이트 도입 시 automation-enabled 경로로 도는지 확인 필요.

**C. Slice-1 spine — 신규 3파일 경계(신규 생성, 기존 파일 무변경 원칙)**
- `ios/Taption/UX/Release/TimelineSnapshot.swift` (신규): 불변·versioned 문서/지오메트리 스냅샷. 빌더는 **기존 mutation func의 documentVersion bump에서만 off-main 재빌드**(undo/command-queue rework 금지). 메모리 O(segments), 절대 O(frames) 금지(기존 `TimelineFrameXCoordinateCache`의 `(0...totalFrames)` 배열 안티패턴 회피). 경계: 순수 값타입 `Sendable`, UI import 0.
- `ios/Taption/UX/Release/TimelineRenderClock.swift` (신규): **단일** CADisplayLink, `preferredFrameRateRange(min 80,max 120,preferred 120)` + `DeviceResourceManager` tier cap. AVPlayer time를 `CMTimebase` **read-only** 샘플링, POD `FrameInput`(time,offset,scale,dragOverlay) emit — 핫패스에 Combine/SwiftUI invalidation 0. **NLE_GOAL_PROTOCOL**: source-FPS AVPlayer periodic observer는 EXACTLY 현행 유지(모델 bookkeeping). 경계: 레거시 `TimelinePlaybackRenderClock`/`TimelineDragPreviewClock` **무변경**(플래그 뒤 병행).
- `ios/Taption/UI/Release/TimelineTrackHostView.swift` (신규): UIKit 호스팅 + 플레이헤드 CALayer 1개(transform-move). 기존 `TimelineViewportCanvas`의 ~30-param init **파사드 뒤**에 배치 — 두 call-site(waveform panel, subtitle track) 무변경. Slice-1 범위는 **플레이헤드 CALayer 하나만** 플래그-온으로 구동, 나머지 표면(파형/눈금/미니맵/자막트랙)은 후속 슬라이스.
- 충돌위험: `TimelineViewportCanvas.swift`는 owner 보호목록이나 **본 item 한정 grant** 대상. 단 Slice-1은 파사드 뒤 신규 host 삽입 지점만 건드리므로 init 시그니처/두 call-site는 불변 유지 권고 → 파사드 30-param 서명 변경은 별도 게이트. 신규 3파일은 보조1/2/3 및 F2 경로와 물리적으로 안 겹침.
- 삭제manifest(Slice-1): 이번 슬라이스에서 **삭제 0**(플래그 뒤 병행 원칙). 삭제는 device 2회 연속 pass 후 다음 슬라이스에서 — 첫 삭제 후보는 playhead detachment watchdog(playhead X와 viewport offset이 동일 snapshot·동일 CATransaction에서 파생되면 desync가 구조적으로 불가). 매니저 게이트.

검증명령(로컬, cheapest-first — KPD는 제안만, 실행/판정은 매니저):
- 정적: `git diff --check`
- frozen flag focused: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -quiet`
- C2 회귀 확인: 동 destination `-only-testing:TaptionTests/WaveformLowResolutionCacheTests`
- F2 게이트 소비 재실행: `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py` (23 tests)
- Slice-1 spine 단위: 신규 `TimelineSnapshotTests`/`TimelineRenderClockTests`(FrameInput POD·zero per-frame alloc XCTMemoryMetric) 착수 시 추가
- build: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- 시뮬레이터 스크린샷 패리티: 방금 랜딩한 screenshot-diff 하네스(Scripts/compare_screenshots.py)
- **연결 iPad 120Hz go/no-go device proof는 매니저 게이트로 이관**(KPD 판정 금지)

defer(보류해야 할 위험 — 덱스 결정 필요):
- **C1**: deferral quartet 락을 절대 frozen struct에 합치지 말 것. 원하면 락→`OSAllocatedUnfairLock` 교체는 **별도 티켓**.
- **C2**: `WaveformLowResolutionCacheTests`의 setenv→injection rewrite를 frozen freeze와 **동일 PR**에 묶을지, 아니면 `waveformColumnMode`만 non-frozen(live getenv) 유지할지 매니저 선택. 후자는 freeze 목적 일부 약화.
- **F2 옵션②**(capture-enable 게이트)는 emit 기본동작 변경 → analyzer/BetaDeviceTestRunner 하네스가 default-on jsonl에 의존하는지 확인 전 flip 금지(서린-class false-confidence). 하네스가 opt-in env를 세팅하는지 먼저 검증.
- **C1xx freeze 선언**(C149–C152가 2026-07-06 하루에 4캐시 증식)은 매니저 권한 — spine 랜딩 즉시 선언 요청.
- 신규 3파일이 owner-approved teardown grant를 쓰지만 `TimelineViewportCanvas` init 파사드 서명 변경은 별도 게이트(두 call-site 불변 유지 권고).
- 파일 수정 0, dirty worktree(runbook 4개) 보존.

덱스 확인 포인트:
1. Slice-0a frozen struct 범위를 **env flag 6개 한정**으로 승인하는가(C1: deferral quartet 락 유지)?
2. C2 테스트 rewrite를 freeze와 동일 PR로 묶을지 vs `waveformColumnMode` non-frozen 유지 — 어느 쪽?
3. F2 최소수정을 옵션①(@autoclosure)만 채택할지, ①+②(capture 게이트, emit 기본동작 변경)까지 채택할지?
4. Slice-1 신규 3파일 경로(`UX/Release/TimelineSnapshot.swift`, `UX/Release/TimelineRenderClock.swift`, `UI/Release/TimelineTrackHostView.swift`) 및 "이번 슬라이스 삭제 0·플래그 뒤 병행" 경계 승인하는가?
5. 다음 실제 구현 착수 순서: (a) Slice-0a frozen struct → (b) F2 guard → (c) Slice-1 spine 순으로 진행할지, 아니면 매니저가 재배치할지?
