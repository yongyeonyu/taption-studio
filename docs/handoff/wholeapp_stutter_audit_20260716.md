# 전체 앱 버벅임 — device-free 감사 결과 + 적용분/이월분 — 2026-07-16

오너 보고: **"전체 앱 동작이 버벅임"**. 확인 결과 3개 표면 동시 해당(오너 확인):
① 줌 0~50% 스크롤·핀치·재생 ② **줌 무관 — 재생 중 항상** ③ **타임라인 밖에서도**
(자막목록 스크롤·타이핑·메뉴). 즉 저줌 전용 문제가 아니라 **줌 비의존 전역 비용**이
동시에 존재한다.

Branch `perf/stutter-root-invalidation` (origin/main 기준). build-unverified;
`swiftc -parse`만 수행. **성능 수치 미측정 — Dex 기기 A/B가 승격 게이트.**

## 기존 레인과의 관계 (중복 아님)

`docs/handoff/lowzoom_jank_research_and_fence_20260716.md`의 저줌(0~50%) 리서치는
**위젯 호스트 body 재평가**를 #1로 지목하고 수정을 이미 구현해 뒀다
(`AISS_NLE_WIDGET_HOST_FENCE`, commit `446ed75b1`, **default OFF**). 그 레인은
**표면 ①**만 커버한다. 본 감사는 그와 겹치지 않는 **줌 비의존(②③)** 렌즈로 수행.

> **표면 ① 최단 경로는 새 코드가 아니라 그 플래그 A/B + 승격이다.** (Dex 기기 레인)

**문서 정정**: 위 문서의 후속 레버 **B1 "per-tick Task{@MainActor} 홉 제거"는 이미
완료·기본 ON**(mailbox+CADisplayLink, `VideoPlaybackUXController.swift:374`). 계획
문서가 stale — 착수 금지.

## 감사 방법

8개 병렬 렌즈(재생틱/@Published 무효화/hot-path 로깅/메인스레드 블로킹/목록 스크롤/
텍스트 편집/런치·오픈/전역 애니메이션) → 42건 발견 → **건당 적대적 verifier**
(refute 우선, "이미 구현됨?" grep 재확인, 저줌 레인 중복 여부) → **20건 CONFIRMED /
22건 REJECT**. 총 51 에이전트. Phase 3 diff 회귀 검사 = **0건**(무관 확인).

## 적용분 (이 브랜치, 3커밋)

### 1. `106e21cd3` 루트 무효화 — 미변경 playhead-snap write 차단 ★핵심
`isPlayheadSnapped`는 god-object의 bare `@Published`이고 **ContentView가 유일 관찰자**.
Combine은 `willSet`에서 equality 검사 없이 `objectWillChange`를 쏘므로 **같은 값 재기록도
에디터 트리 전체를 재평가**했다 — 스크럽/팬 틱마다(최대 120Hz), 오직 leaf 하나
(`TimelinePlayheadView`의 playhead 선 색)를 위해 ~200-parameter `EditorCanvasView`
재구성 + ~120 클로저 할당. 재생 틱은 이미 가드가 있었다(`syncPlaybackState`) — 동일
패턴을 미가드 4곳에 확장(scrub bypass / magnet-disabled early-out / snap 대입 /
`seek(toFrame:)`). 저장값·스냅 의미 불변, 중복 publish만 제거. 양방향 테스트 5건 동봉.

### 2. `96a80d267` 자막 인덱스 캐시 O(N) → O(1) ★전역
`subtitleIndexByIDCache`가 **캐시 조회 전에** `timelineSourceFingerprint`(문서 전체
5필드/세그먼트 해시)를 계산 → **hit 경로가 O(N)**. `subtitleIndex(for:)`/`subtitle(for:)`/
`editableSubtitle(for:)`/`hasEditableSubtitleID(_:)` 전부가 이 비용을 상속(스크롤 행·틱
호출자 포함). `subtitles.didSet`이 이미 `subtitleSourceRevision`을 올리고 캐시를 nil 하므로
content hash는 revision이 이미 가진 사실의 재유도였다. 형제 캐시(TimelineCache/
ScriptEditableSegments/PlayheadSnapCandidateIndex)는 전부 revision으로 이미 이주 —
**이 캐시만 홀로 남아** `installTextOnlyCaches`가 손으로 복원해야 했던 이유이기도 하다.
revision은 엄격히 더 보수적(모든 변형에 증가)이라 stale hit 불가. 파라미터 제거로 "self
revision을 외부 배열 맵에 스탬프" 잠재 위험도 구조적으로 차단. 정확성 테스트 4건 동봉.

### 3. `3abed94a6` hot-path 상수 재유도 제거 (free cleanup, 임팩트 낮음)
- `PlaybackRefreshClock.supportedDisplayFPS`의 `profile _:` — **읽지도 않는 파라미터**인데
  기본인자가 호출부마다 평가되어 `DeviceResourceProfile` 전체(thermal/memory/processor
  existential 조회 + systemVersion String 브리지)를 만들고 버림. observerInterval/
  observerFPS/PlaybackSeekPolicy/TimelineScrubSeekCoalescer의 기본인자이기도 해 낭비가
  전파. 호출부 0 → 파라미터 삭제.
- `VideoTimelinePanels` 4곳이 XCUI probe 키를 `ProcessInfo.processInfo.environment[...]`로
  조회 — 이 accessor는 **접근마다 환경 딕셔너리 전체를 생성**. 2곳이 hot(ForEach 옆
  ViewBuilder, auto-scroll display-link 틱). `getenv` launch-frozen으로 동결
  (`NLEClipTrimHandlesVisualPolicy` 기존 패턴).
- `VideoPlayerPanelVolume.isDisabledForCurrentProcess` 동일 문제(computed var) → frozen let.

## 이월 — Dex/오너 (우선순위 순)

### A. ★최대 후보: `AutomationLogger` 메인스레드 동기 디스크 쓰기 (impact=high)
`AutomationLogger.append`가 **큐/배치/async 없이** JSONEncoder.encode + FileHandle.write
(**unbuffered write(2) syscall**)를 **NSLock 잡은 채 메인스레드에서 인라인** 실행.
`logAutomation` 호출부 500+(뷰모델 전역 + 뷰 코드). 타이핑 180ms 디바운스 후
`subtitle_text_edited` 로그 → **자연스러운 타이핑 중 단어마다 메인스레드 디스크 쓰기**.
표면 ③(타이핑·메뉴 버벅임)과 정확히 일치. 형제 클래스 `InteractionDiagnosticsLogger`는
이미 batching + `writeQueue.async`로 해결됨 — **AutomationLogger가 미이주 쌍둥이**.
분리 가능한 3단계(A/B 귀속 위해 개별 랜딩 권장):
- **(A) 로테이션 off-main — 가장 작은 diff, 큰 효과**: `rotateIfOversizedLocked()`가
  `Data(contentsOf:)` 최대 8MB 읽기 + 4MB atomic write를 **메인스레드 동기** 실행.
  형제(`InteractionDiagnosticsLogger`)처럼 writeQueue로. 단독으로도 주기적 수백ms 히치 제거.
- **(B) 스크럽 로깅 스로틀 — 아래 별도 항목 참조.**
- **(C)** log() → pendingRecords 버퍼 + serial writeQueue 배치 드레인(형제 포팅). 
  **필수**: `flush()` + background/terminate·`reset()`·UITest 리더(`readDiagnosticsEntries`)/
  BetaDeviceTestRunner 단언 지점 배선 — 없으면 로그-tail 단언이 flaky. 크래시 시 버퍼분
  유실은 명시적 트레이드오프(input.jsonl이 이미 수용).

### B. ★스크럽 언스로틀 로깅 — **오너 판단 필요(의도적·테스트 고정)**
`PlayheadWidgetPlacementDiagnosticPolicy.shouldLog`(`TimelinePlayheadView.swift:203`):
```swift
if !isPlaying || isFailure { return true }   // not-playing = 무조건 로그
```
스로틀 상수명이 `playbackOKSampleInterval`이고 **재생 중에만** 적용된다. 그러나
**스크럽은 not-playing이면서 연속**이라, 스크럽 틱마다 시그니처가 바뀌며 **최대 120Hz
언스로틀 로깅** → 매 건이 위 (A)의 메인스레드 동기 디스크 쓰기. 표면 ①②와 직결.

⚠️ **단, 이는 실수가 아니라 의도된 설계이며 테스트로 고정돼 있다**:
`PlayheadVisualStateTests.swift:197-205`가 `isPlaying:false, elapsed:0.1 → true`를 단언,
테스트명도 `...CoalesceOnlyCleanPlaybackMovement`("재생 이동만 병합"). 작성자가 **스크럽
= not-playing + 연속**인 경우를 예상하지 못한 설계 갭. 수정하면 스크럽 진단 해상도가
낮아지므로 **오너 승인 + 테스트 계약 갱신 + Dex A/B 필요** → KPD 단독 변경 보류.
권고안: `isFailure`는 무조건 유지, 최초 1회는 로그, 그 외 재생/스크럽 공통 스로틀.

### C. 기타 CONFIRMED (측정/설계 판단 필요)
- `ContentView.swift:729` — body에서 **O(n log n) 전체 자막 sort + 3 배열 할당**을 두 Int
  (`removedRealSubtitleCount`/`removedSpeechRangeCount`)만 읽으려고 eager 실행. 멀티클립
  프로젝트면 body 평가마다. 수정: `applyNLETimelineGapCleanup`(결과 소비함)은 그대로 두고
  **카운트 전용 형제 함수** 신설 후 `currentNLEClipDeletionConfirmation`만 전환. (impact=medium)
- `SubtitleEditorRowView.swift:307` / `SegmentTimelineBlockView.swift:629` — 뷰포트 밖으로
  재활용되는 **모든 행이 no-op 텍스트 커밋** 발사, 건당 문서 전체 해시 2회. 가드
  (`draftText != segment.text`) 자체는 자명하나 **텍스트 커밋 seam**을 건드리므로 측정 권고.
- `NLEReactiveBodyInstrumentationPolicy.swift:21/40` — 트레이스 플래그 OFF여도 페이로드/
  딕셔너리 2개를 **틱마다 eager 생성**. `isEnabled` 가드를 호출부 앞으로.
- `SubtitleEditorPanelView.swift:917` — `resolveIfNeeded()`에 "if needed" 검사가 없어 패널
  body 평가마다 UIView 서브트리 전체 재탐색.
- `SubtitleEditorPanelView.swift:115` — GeometryReader+PreferenceKey가 KVO contentOffset
  옵저버와 **중복**된 per-frame 스크롤 오프셋 소스 2개.
- `SubtitleEditorPanelLayoutMetrics.swift:361` — 지속 스크롤 시 look-ahead가 0으로 떨어져
  행이 보이는 프레임에 생성됨.
- `TimelineViewportCanvas.swift:1348` — `configurePlaybackRenderClock()`가 재생 틱마다
  무조건 실행, 상수 입력 재계산 + `CADisplayLink.preferredFrameRateRange` 재기록.

## Dex 측정 계획 (요청)

0. **선행/최우선**: `AISS_NLE_WIDGET_HOST_FENCE=1` A/B(기존 문서 §3 계획) — 표면 ①.
1. 본 브랜치 A/B(main vs `perf/stutter-root-invalidation`), ≥300 자막 프로젝트:
   - **스크럽 레인**: playhead 드래그 중 `ContentView.body` 평가 수(기존 reactive-body
     계측 로그) — 커밋 1로 비-seek 틱에서 0에 수렴 기대. frame time p50/p95.
     ※ `EditorCanvasView.body` 수는 안 줄어드는 게 정상(별도 레버).
   - **목록 스크롤 / 타이핑 레인**: 커밋 2(O(N)→O(1)) 효과. main-thread p95.
   - **회귀**: 스냅 색상 정합(저줌→핀치인 임계 통과 시 스냅 표시), 자막 편집/삭제/
     재정렬 후 행 선택·점프 정확성(인덱스 맵), undo/redo, 120Hz.
2. 이월 A(로테이션 off-main)는 **로그가 8MB 초과해 로테이션이 실제 발생하는 장세션 레인**
   에서 따로 측정.
3. 이월 B는 오너 승인 후 스크럽 레인 A/B.

## 동봉 테스트 (xcresult 실행 수 확인 — @Test 셀렉터 괄호 주의)
- `TaptionTests/UI/ScrubPlayheadSnapRootInvalidationTests.swift` (5)
- `TaptionTests/UI/SubtitleIndexCacheRevisionTests.swift` (4)
