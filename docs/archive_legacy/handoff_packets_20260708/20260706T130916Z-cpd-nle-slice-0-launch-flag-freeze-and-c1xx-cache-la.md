DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T130916Z-cpd
TIMESTAMP=2026-07-06T13:12:55Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T130916Z-cpd.json

역할: 크피디
범위: NLE slice-0 launch flag freeze + C1xx cache-lane freeze design review (read-only, 코드 미수정)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (`nle-render-engine-restructure-retained-surfaces`, slice-0)
- docs/workflow_operations/HANDOFF.md
- ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift (전체 172)
- ios/Taption/UX/Release/PlaybackTickLeafIsolationPolicy.swift (전체)
- ios/Taption/UX/Release/WaveformRetainedRenderWindowPolicy.swift (전체)
- ios/Taption/Core/Common/Utilities/AppEnvironment.swift (전체)
- ios/TaptionTests/Core/WaveformLowResolutionCacheTests.swift (`withWaveformColumnMode`, 267–279)
- ios/Scripts/audit_live_action_item_gates.py (`nle_render_engine_restructure_item`, 750–783; 소비처 grep)
- 소비처 grep: WaveformPanelView.swift:175/227/309, SubtitleGlobalCanvasView.swift:93
- 선행 CPD packet 2건(20260706T121312Z F2, 20260706T125256Z executor-lane kickoff)

결론:
현재 브랜치 F2 작업(`timeline_drag_preview_updated` payload/sink guard)과 slice-0 잔여(flag freeze, C1xx freeze)는 서로 물리적으로 안 겹칩니다. 앞선 executor-lane packet이 frozen struct 설계를 이미 냈지만 **두 가지 빠진 지점**이 있어 그걸 보정하는 게 이 리뷰의 핵심 값입니다: (1) launch-freeze owner를 `TimelineRenderPerformanceTuning` 단일로 봤는데, **per-check getenv를 하는 hot-path flag 파일이 2개 더 있습니다**(`PlaybackTickLeafIsolationPolicy`, `WaveformRetainedRenderWindowPolicy`). 이 둘을 freeze 범위에서 빼면 "핫패스에 per-check getenv 없음"이라는 slice-0 목표가 8곳 중 6곳만 달성됩니다. (2) `WaveformLowResolutionCacheTests`의 collision은 "테스트 실패"가 아니라 **조용히 통과하면서 의미가 무효화**되는 false-confidence라 더 위험합니다. 그리고 C1xx freeze는 audit/docs로는 실효가 없고 owner 지시(#4 grep CI gate)상 **source sentinel이 유일한 강제 수단**입니다.

findings:

**(1) launch-resolved frozen flag struct — exact owner files**
- 1차 owner(주): `ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift`
  - freeze 대상 = 순수 env 파생 6값: `usesSubtitleSegmentDrawingGroup`, `usesAsyncWaveformCanvas`, `usesAsyncTimelineRulerCanvas`, `subtitleRenderWindowMarginFactor`, `waveformColumnMode`, 그리고 `usesSubtitleStaticRenderDiagnosticsLogging`의 **env 부분만**.
  - 유지(freeze 금지): `deferralStateLock`(NSLock)과 그 4개 mutable setpoint(`…SuppressedUntil/…ThrottledUntil/…DeferredUntil×2`). 이건 getenv 락이 아니라 Whisper 스레드↔render-clock cross-thread 락 → 합치면 STT 프리웜 후 throttle/defer 회귀. `static let` once-init로 6값만 얼리면 이 6개엔 락 불필요.
- **추가 owner(선행 packet 누락, 반드시 포함 판단 필요)**:
  - `ios/Taption/UX/Release/PlaybackTickLeafIsolationPolicy.swift` — `isEnabled`가 `getenv("AISS_PLAYBACK_TICK_LEAF_ISOLATION")`를 **playback-tick 핸들러에서 tick당** 호출(WaveformPanelView.swift:175, SubtitleGlobalCanvasView.swift:93). Slice-1 flag.
  - `ios/Taption/UX/Release/WaveformRetainedRenderWindowPolicy.swift` — `isEnabled`가 `getenv("AISS_WAVEFORM_RETAINED_WINDOW")`를 **render body/스크롤 경로에서** 호출(WaveformPanelView.swift:227/309). Slice-2 flag.
  - → 이 둘도 `static let` launch-resolve로 바꿔야 slice-0 목표가 완성됩니다. 세 파일 모두 owner 보호목록 밖(`Core/Common/Utilities`, `UX/Release`)이라 grant 없이 수정 가능.
- 테스트 owner: `ios/TaptionTests/Core/TimelineRenderPerformanceTuningTests.swift`(deferral 테스트 — 락 유지 시 무변경 통과), `ios/TaptionTests/Core/WaveformLowResolutionCacheTests.swift`(C2 rewrite 필요, 아래).

**(2) getenv / env-mutation 테스트 collision**
- `WaveformLowResolutionCacheTests.withWaveformColumnMode`(267–279): 프로세스 실행 중 `setenv("AISS_WAVEFORM_COLUMNS_MODE", …)` → `waveformColumnMode`를 live read. `static let`로 freeze하면 setenv가 no-op.
  - **선행 packet 정정**: 이 케이스는 "테스트 실패"가 아니라 **조용히 통과**합니다. 유일한 assert가 `legacyMS >= 0` / `optimizedMS >= 0`(263–264)뿐이라, legacy/optimized 두 경로가 모두 frozen `.optimized`로 도는데도 벤치마크는 green. 즉 hard fail보다 나쁜 서린-class false-confidence(패리티 벤치가 무의미해짐). 동일 PR에서 setenv→주입(mode를 함수 인자로 넘기는 방식)으로 rewrite 필수.
- **추가 collision 위험(공유 프로세스 순서 의존)**: `static let` lazy once-init라 **프로세스 내에서 이 flag를 처음 만지는 테스트가 값을 pin**합니다. 어떤 테스트가 첫 접근 전에 setenv를 걸어두면 frozen 값이 전 테스트에 오염 → 테스트 실행 순서에 따라 비결정적. 대책: freeze는 프로세스 시작 전 주입(UITests의 `launchEnvironment`) 기준으로만 신뢰하고, in-process setenv 유닛테스트는 injection으로 전환. (UITests 3케이스는 launchEnvironment 사전주입이라 freeze와 무관 — 안전.)

**(3) C1xx cache-lane freeze — audit script / docs gate / source sentinel 중 무엇으로?**
- 현재 상태: `audit_live_action_item_gates.py:752–756`는 "C1xx cache-lane freeze"를 remaining_slice0 **정적 문자열**로 나열하고 static blocked_reason만 냅니다. 새 캐시가 추가돼도 **탐지·차단 못 하고** 영원히 "missing"만 반복. docs gate도 동일하게 advisory라 기계적 억제력 0.
- 권고: **source sentinel(grep-count CI gate)이 1차 강제 수단.** 근거 = owner wrapper-minimization 지시 #4가 이미 "no new @Published/@StateObject cache on timeline surfaces (grep CI gate)"를 **명시**함 → audit/docs 방식은 owner mandate와 불일치. 현재 timeline 표면 파일 10개에 `@StateObject`/`CacheOwner` 29개(SubtitleFrameTrackView 단독 10개)가 baseline. sentinel은 이 열거 파일들에서 `@StateObject|CacheOwner|c1\d\d` 카운트를 frozen baseline과 비교, 초과 시 CI fail.
- 3계층 배치 권고: **sentinel이 강제**, **audit script가 그 결과를 소비**(정적 문자열을 sentinel count vs baseline 실게이트로 승격 → live-action 감사에 실제 freeze 상태 반영), **docs는 baseline 숫자+사유만 기록**. spine 랜딩 직후 baseline 동결 선언은 매니저 권한.

**(4) F2 guard 다음 smallest next patch (+ rollback risk / validation)**
- 권고 순서: F2 guard(현 브랜치, 옵션①만) → **Slice-0a frozen flag struct**.
- 최소 패치 정의: `TimelineRenderPerformanceTuning`의 순수 env 6값을 `static let ResolvedFlags`로 launch 1회 해석 + 접근자 이름/시그니처 전부 보존(소비처 8곳 call-site 0 변경). deferral quartet 락은 **손대지 않음**. 동일 PR에 `WaveformLowResolutionCacheTests` setenv→injection rewrite 포함.
  - Dex 결정 포인트: 위 (1)의 sibling 2파일(`PlaybackTickLeafIsolationPolicy`, `WaveformRetainedRenderWindowPolicy`)을 **같은 PR에 포함(권고)** vs 별도 후속. 빼면 slice-0 "no per-check getenv" 목표 미완(6/8).
- rollback risk: **낮음.** 기본값 불변(동작 동일, read 타이밍만 launch로 이동) → rollback flag 불필요, 되돌림 = 파일 revert. 유일 실질 리스크는 C2 테스트(같은 PR에서 해소) + sibling 2파일 미포함 시 목표 부분달성. 세만틱 변화 = env flag가 launch-immutable → 세션 중 AISS_* 런타임 flip 불가(production 무영향, 테스트/하네스만 해당 → injection으로 대응).
- validation (cheapest-first, 실행/판정은 매니저):
  - `git diff --check`
  - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -quiet` (deferral 락 유지 증명)
  - 동 destination `-only-testing:TaptionTests/WaveformLowResolutionCacheTests` (C2 rewrite 정상)
  - `python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py` (F2 emit 불변 재확인, 23 tests)
  - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

defer (덱스 결정 필요):
- F2 옵션②(capture-enable 게이트)는 emit 기본동작 변경 → analyzer/BetaDeviceTestRunner가 default-on jsonl에 의존하는지 확인 전 flip 금지(서린 false-confidence). 하네스가 opt-in env를 세팅하는지 먼저 검증. KPD 단독 채택 금지.
- deferral quartet 락→`OSAllocatedUnfairLock` 교체는 별도 티켓(이번 슬라이스 밖).
- C1xx sentinel baseline 숫자 동결/선언은 매니저 권한 — spine 랜딩 즉시.
- 파일 수정 0, dirty worktree(live_action_item runbook 4개) 보존.

덱스 확인 포인트:
1. frozen struct owner를 `TimelineRenderPerformanceTuning` **1파일 한정**으로 갈지, sibling 2파일(`PlaybackTickLeafIsolationPolicy`, `WaveformRetainedRenderWindowPolicy`)까지 같은 PR에 넣어 slice-0 목표를 완성할지(권고: 포함).
2. `WaveformLowResolutionCacheTests` setenv→injection rewrite를 freeze와 동일 PR로 묶을지 vs `waveformColumnMode`만 non-frozen 유지할지(후자는 freeze 목적 약화 + false-confidence 잔존).
3. C1xx freeze 강제를 **source sentinel(grep CI gate) 1차 + audit 소비 + docs 기록** 3계층으로 승인할지(owner 지시 #4와 정합).
4. deferral quartet 락 유지(env flag 6개만 freeze) 경계 승인.
