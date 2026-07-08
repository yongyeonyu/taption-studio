DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T131631Z-cpd
TIMESTAMP=2026-07-06T13:20:37Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T131631Z-cpd.json

역할: 크피디
범위: NLE slice-0 next implementation — launch-resolved frozen flag freeze **patch map** (read-only, 코드 미수정)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift (전체 172)
- ios/Taption/Core/Common/Utilities/AppEnvironment.swift, DebugLaunchArguments.swift (전체)
- ios/Taption/Core/Beta/AdminEnvironment.swift (launch-resolved 락 패턴 참고)
- ios/Taption/UX/Release/PlaybackTickLeafIsolationPolicy.swift, WaveformRetainedRenderWindowPolicy.swift (전체)
- ios/Taption/Core/Release/Media/WaveformLowResolutionCache.swift (전체 357, columns API)
- ios/Taption/UX/Release/WaveformColumnRenderCache.swift (:42 columnMode 서명)
- ios/TaptionTests/Core/WaveformLowResolutionCacheTests.swift (전체, `withWaveformColumnMode` 267–279)
- ios/TaptionTests/Core/TimelineRenderPerformanceTuningTests.swift (deferral 락 테스트)
- ios/TaptionTests/UX/PlaybackTickLeafIsolationPolicyTests.swift (:145–147 default-only), NLEClipStripTimelineLayoutTests.swift(:64/:89 소스문자열 assert)
- ios/Taption/TaptionApp.swift(:18–28 launch init), TaptionUITests/TaptionUITests.swift(:67–107 launchEnvironment 사전주입)
- 전체 소비처 grep 12곳 + 전체 setenv/launchEnvironment grep
- 선행 CPD packet 20260706T130916Z (설계 골격)

결론:
선행 packet이 shape는 냈지만 owner 지시 "zero consumer churn"을 만족하는 **정확한 구현 방식**은 안 골랐습니다. 핵심 판단: **별도 `ResolvedFlags` struct를 만들지 말고, 기존 접근자 이름/시그니처를 그대로 둔 채 `computed var { getenv }` → `stored static let = resolve()`로 in-place 전환**하는 게 유일한 진짜 zero-churn 경로입니다(소비처 12곳 + NLEClipStrip 소스문자열 assert 2곳 전부 무변경). 프로세스 전체에서 런타임 env를 토글하는 테스트는 `WaveformLowResolutionCacheTests` **단 1곳**뿐이라, freeze로 깨지는 건 그 파일 하나이고 sibling 2파일 테스트는 default-only라 안전합니다. 아래는 Dex가 추가 탐색 없이 바로 칠 수 있는 패치 맵입니다.

findings:

**(1) exact new type/API 제안 + 파일 위치 — Approach A (권고): in-place `var`→`let`**

별도 타입 신설 없음. 각 flag 파일에서 접근자만 stored `static let`으로 승격 = launch 1회 해석. `static let` lazy-init은 Swift가 once/atomic 보장 → render↔Whisper cross-thread 첫 접근도 락 없이 안전.

`TimelineRenderPerformanceTuning.swift` (순수 env 파생 6값):
- L23–28 `usesSubtitleSegmentDrawingGroup`: `static var {…}` → `static let = boolValue(name:"AISS_SUBTITLE_SEGMENT_DRAWING_GROUP", defaultValue: defaultUsesSubtitleSegmentDrawingGroup)`
- L111–116 `usesAsyncWaveformCanvas` → `static let = boolValue(name:"AISS_ASYNC_WAVEFORM_CANVAS", …)`
- L118–123 `usesAsyncTimelineRulerCanvas` → `static let = boolValue(name:"AISS_ASYNC_TIMELINE_RULER_CANVAS", …)`
- L125–131 `subtitleRenderWindowMarginFactor` → `static let = doubleValue(name:"AISS_SUBTITLE_RENDER_MARGIN_FACTOR", defaultValue:0.28, range:0.2...0.8)`
- L133–139 `waveformColumnMode` → `static let = { guard let raw=environmentValue("AISS_WAVEFORM_COLUMNS_MODE"), let m=WaveformColumnMode(rawValue:raw) else { return .optimized }; return m }()`
- L30–41 `usesSubtitleStaticRenderDiagnosticsLogging`은 **env + 런타임 suppression 혼합** → 분할:
  - 신설 `private static let envUsesSubtitleStaticRenderDiagnosticsLogging: Bool = boolValue(name:"AISS_SUBTITLE_STATIC_RENDER_DIAGNOSTICS", defaultValue: defaultUsesSubtitleStaticRenderDiagnosticsLogging)`
  - 기존 **`var` 이름/시그니처 유지**: suppression 윈도우 체크(L31–36 deferralStateLock 경로) 그대로 두고 마지막 `return` 만 `envUses…`로 교체. 소비처(SubtitleFrameTrackView:2359/2415) 무변경.
- **유지(freeze 금지)**: `deferralStateLock`(NSLock) + mutable quartet(`…SuppressedUntil / …ThrottledUntil / …DeferredUntil×2`)와 throttle/defer/FPS 함수들. 이건 getenv 락이 아니라 Whisper↔render-clock cross-thread 상태 → 얼리면 STT 프리웜 throttle/defer 회귀. 6값만 얼리면 이들엔 락 불필요(불변).
- `boolValue/doubleValue/environmentValue`는 `private static func` 유지(초기화자에서 호출 OK, `defaultUses…`는 이미 static let → 사이클 없음).

sibling 2파일 (같은 방식, `isEnabled` 승격):
- `PlaybackTickLeafIsolationPolicy.swift` L19–31: `static var isEnabled {…}` → `private static func resolveIsEnabled()->Bool {…같은 switch…}` + `static let isEnabled = resolveIsEnabled()`. `defaultIsEnabled` static let 유지.
- `WaveformRetainedRenderWindowPolicy.swift` L30–42: 동일 패턴.
- 세 파일 모두 owner 보호목록 밖(`Core/Common/Utilities`, `UX/Release`) → grant 불필요.

**Approach B (struct `ResolvedFlags`) — 비권고 근거**: 접근 경로가 `TimelineRenderPerformanceTuning.resolved.xxx`로 바뀌어 소비처 12곳 churn + `NLEClipStripTimelineLayoutTests`(:64/:89)가 소스에 `TimelineRenderPerformanceTuning.usesAsyncWaveformCanvas` 리터럴을 grep-assert하므로 **테스트가 깨짐**. injection 관점 이점은 (3)의 columnMode 파라미터화로 이미 충분히 확보되므로 struct 도입 불필요.

**(2) call-site 호환 계획 — Approach A 하 zero churn (12곳 전부 무변경)**
읽기 문법이 전부 `Type.property` 프로퍼티 접근이라 `var`→`let` 전환에도 호출측 텍스트 동일:
- `WaveformColumnRenderCache.swift:42` (`waveformColumnMode.rawValue`)
- `WaveformLowResolutionCache.swift:142/151` (`waveformColumnMode ==`) — 단, (3) 리팩터로 이 두 줄은 파라미터 참조로 바뀜(아래)
- `TimelineRulerView.swift:49`, `WaveformFallbackTimelineView.swift:25`, `DetailedWaveformView.swift:75`, `WaveformPanelView.swift:516` (async canvas 4곳)
- `SubtitleFrameTrackView.swift:2359/2415` (static diagnostics)
- `SegmentTimelineChromeStyleResolver.swift:2983` (drawing group)
- `SubtitleSegmentRenderWindow.swift:19` (margin factor)
- `WaveformPanelView.swift:175/227/309`, `SubtitleGlobalCanvasView.swift:93` (sibling isEnabled)
- **소스문자열 assert**: `NLEClipStripTimelineLayoutTests.swift:64/89` — 이름·호출부 보존 시 통과. **struct로 가면 여기서 깨짐**(A 선택 결정 근거).

**(3) `WaveformLowResolutionCacheTests` setenv false-confidence rewrite (동일 PR 필수)**
- false-confidence 정체(정정 포함): freeze 후 `withWaveformColumnMode`(267–279)의 `setenv`가 **no-op** → 세 모드 분기가 전부 frozen `.optimized`로 수렴. 그 결과 parity 테스트 `testOptimizedColumnsMatchBaselineColumns`(92)·`…MatchLegacyOptimized…`(131)은 optimized vs optimized를 비교해 **자명하게 green**(패리티 의미 소멸), 벤치 2개(168/215)는 `>=0` 만 assert라 역시 green. hard fail보다 나쁜 서린-class 무효화.
- 리팩터 (R1, 최소·권고): `WaveformLowResolutionCache.columns(...)`에 **후행 default 파라미터** 추가 —
  `func columns(width:…, speechRanges:…, columnMode: TimelineRenderPerformanceTuning.WaveformColumnMode = TimelineRenderPerformanceTuning.waveformColumnMode)`.
  본문 L142/151의 전역 참조를 파라미터 `columnMode`로 교체. default-arg는 호출 시점에 frozen flag를 읽으므로 **production 동작 불변 + 기존 12 호출부 무변경**.
- 테스트 변경: `withWaveformColumnMode`(267–279) 삭제, 각 케이스가 `columnMode: .baseline / .optimized / .optimizedLegacy`를 **명시 전달**(92/131/168/215). → setenv 제거로 결정적, 프로세스 순서-핀 문제 원천 소거, 세 알고리즘 실제 대비.
- (R2 test-only는 세 private 알고리즘이 `private`라 노출 없이는 불가 → R1이 실질 유일해).

**(4) sibling policy 포함 결정 + 리스크 — 포함 권고**
- 근거: 두 flag는 hot-path per-tick getenv(`PlaybackTick.isEnabled` = playback-tick 핸들러, `WaveformRetained.isEnabled` = render body/스크롤). 빼면 slice-0 "핫패스 per-check getenv 0" 목표가 **6/8**만 달성 + freeze 패턴 3파일 불일치.
- 리스크 최소: **런타임 env 토글 테스트는 `WaveformLowResolutionCacheTests` 1곳뿐**(전체 grep 확인). sibling 테스트는 `PlaybackTickLeafIsolationPolicyTests:145–147`·`WaveformRetainedRenderWindowPolicyTests` 모두 default-only assert → freeze 후에도 무변경 통과, rewrite 불필요. UITests는 `launchEnvironment` 사전주입(프로세스 시작 전)이라 `static let` getenv freeze와 호환, 게다가 timeline perf flag 4종은 UITests에서 미설정(기본값).
- 빼는 리스크: 목표 부분달성 + 동일 슬라이스 내 flag 파일 간 freeze 규율 불일치.

**(5) 최소 테스트 명령 (cheapest-first; 실행/판정은 매니저)**
```
git diff --check
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderPerformanceTuningTests -quiet   # deferral 락 유지 증명
cd ios && xcodebuild test … -only-testing:TaptionTests/WaveformLowResolutionCacheTests -quiet                                                                                        # R1 rewrite가 세 모드 실제 대비
cd ios && xcodebuild test … -only-testing:TaptionTests/PlaybackTickLeafIsolationPolicyTests -only-testing:TaptionTests/WaveformRetainedRenderWindowPolicyTests -quiet                # sibling freeze default 무변경
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet                                                                     # 소비처 12곳 컴파일
python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py                                                                                                                  # F2 emit 불변(23 tests)
```

**(6) rollback plan**
- 리스크 낮음: 기본값 전부 불변 → 동작 동일, read 타이밍만 launch로 이동. 런타임 rollback flag 불필요.
- 되돌림 = 세 flag 파일 + WaveformLowResolutionCache/테스트 파일 `git revert`(격리된 파일 집합).
- 유일 세만틱 변화: `AISS_*` flag가 launch-immutable → 세션 중 런타임 flip 불가. production 무영향(env는 launch 전 세팅). in-process 유닛 토글만 영향받고 그건 R1 injection이 흡수.
- 주의: `static let` lazy-init는 첫 접근에 pin → 사전주입 env(UITests launchEnvironment)만 신뢰. R1이 유일한 런타임-토글 테스트를 제거하므로 프로세스-순서 오염 잔존 없음.

defer (덱스 결정 필요):
- deferral quartet 락 → `OSAllocatedUnfairLock` 교체는 별도 티켓(이번 슬라이스 밖, 접근성/동작 무관).
- C1xx cache-lane freeze(source sentinel grep CI gate)는 이 flag-freeze와 물리적 독립 → 선행 packet 권고 유지, 본 패치와 분리 진행.
- 파일 수정 0, dirty worktree(runbook/handoff 4건) 보존.

덱스 확인 포인트:
1. 구현 방식 = **Approach A(in-place `var`→`let`, struct 미신설)** 승인 여부. B는 소비처 churn + NLEClipStrip 소스문자열 assert 파손이라 비권고.
2. sibling 2파일(`PlaybackTickLeafIsolationPolicy`, `WaveformRetainedRenderWindowPolicy`) **같은 PR 포함**(권고, 6/8→8/8) vs 후속.
3. `WaveformLowResolutionCache.columns`에 `columnMode` **default 파라미터 추가(R1)**를 freeze와 동일 PR로 묶고 `withWaveformColumnMode` 삭제 승인.
4. `usesSubtitleStaticRenderDiagnosticsLogging` **분할**(env는 `static let`, suppression 윈도우 `var` 유지) + deferral quartet 락 무변경 경계 승인.
