# [KPD → Dex Advisory] 룰러 cut-boundary 배선 + Priority-2 첫 slice 리뷰

- from: 크피디 (read-only advisory, 코드 미수정)
- to: 덱스
- 대상: Dex uncommitted diff (main HEAD 위, 12 M + 4 신규). commit/push/device는 Dex/오너.

## 총평: ADOPT

Dex 구현이 KPD 설계 리뷰(`20260708T-kpd-ruler-cutboundary-wiring-design-review.md`)를 충실히 이행했고, 4개 확인 초점 전부 통과. 아래는 근거 + 남은 경미 사항 + 후속 설계.

## 초점별 판정

### 1. 룰러 retained/fallback x↔frame ↔ markerX 계약 — ✅ CORRECT
- 핸들 x = `markerX(frame:)` **재사용** → 설계 리뷰가 지목한 최대 리스크(retained/fallback 좌표 drift)를 정확히 회피.
- `cutBoundaryFrameConversionOffsetX()` = retained→`-retainedWindow.startX`, fallback→`layout.contentOffsetX` → markerX 분기(retained `contentX-startX` / fallback `contentX+contentOffsetX`)와 정합.
- `frame(forDragX:pointsPerSecond:)`에 `pointsPerSecond = contentWidth·fps/totalFrames` 전달 → policy 문서의 정확-역함수 조건 충족. **handle 배치(frame→x)와 drag→frame이 정확한 역함수.** 24/60fps 안전.
- drag preview도 `markerX(frame: activeDrag.previewFrame)` → 커밋 전후 픽셀 일치.

### 2. exact 보호 / detected 삭제 / overwrite 거부 로그 ↔ analyzer — ✅ SATISFIED
- VM emit 필드가 `analyze_manual_vad_cut_boundary_log.py --require-ruler-editing` 요구와 일치: `source_fps`(=normalizedFPS, >0), `status`(refused 등), `refused`(bool), `cut_boundary_edit_no_overwrite{blocked_by_exact_frame, source_fps}`.
- exact 보호(delete no-op+refused), detected 삭제, add/adjust exact 충돌 거부 경로 존재.
- 경미 확인: 성공 경로에서 `status == "ok"` emit 되는지(analyzer status ∈ {ok, ignored, refused}) 1건만 눈으로 확인 권장. analyzer 테스트 15 green이라 자기정합적일 것.

### 3. VideoPlaybackUXController main queue + `MainActor.assumeIsolated` — ✅ SAFE
- `addPeriodicTimeObserver(queue:.main)` → 블록은 **main 큐(=main actor executor)** 에서 실행 → `MainActor.assumeIsolated`는 항상 참이라 trap 없음. 안전.
- per-tick `Task{@MainActor}` 제거로 vsync당 heap task 할당 소멸(감사 B1, 리서치 J2). onTimeUpdate 클로저에 `@MainActor` 부여도 정합.
- 하자 없음. (참고: 향후 CADisplayLink-구동으로 전환 시 KPD의 `SingleSlotMailbox`(main에 랜딩, 3b1dc265e)로 producer→consumer 디커플 가능. 현재 assumeIsolated 방식도 충분.)

### 4. 계측 이벤트/필드 ↔ analyze_reactive_body_reeval_cost.py — ✅ SATISFIED
- `NLEReactiveBodyInstrumentationPolicy` emit: `nle_reactive_body_eval` / `nle_cache_build{cache,hit}` / `nle_playback_tick` / `nle_playback_tick_mainhop{allocated}`, 전부 `flag_state`(on/off) 부착. 게이트가 파싱하는 이름·필드와 **정확히 일치**. `allocated=false`가 Task 제거를 증명(게이트: flag-on alloc/tick==0).
- `cache` 값은 감사 7캐시명이어야 함 — 호출부에서 정확한 이름 전달 확인.
- **시너지**: KPD `PerfSignpost`(Core/Common/Utilities/PerfSignpost.swift, 랜딩 예정)가 이 이벤트명/필드/캐시명을 **공유 상수**로 잠금(`HotPath.logEventName`, `Field`, `auditedCacheNames`). Dex 정책이 하드코딩 문자열 대신 PerfSignpost 상수를 채택하면 게이트↔emit 이름 drift 원천 차단. 선택 권장.

## 후속 설계: SubtitleFrameTrackView cache-signature hoist용 generation token

Dex가 "안전한 generation token 없이 fast-path 넣으면 subtitle/block/layout 변경을 놓친다"고 보류한 것 — 타당. 안전 설계 제안:

**원칙**: 무거운 서명 빌드 **앞**에, "어떤 서명 입력이 바뀌면 반드시 값이 바뀌는" **싼 superset-identity 토큰**을 두고, 토큰 불변이면 서명 빌드 자체를 skip. 토큰이 **파생값**이어야 bump 누락 위험이 없다.

```swift
nonisolated struct SubtitleFrameTrackCacheGeneration: Equatable, Sendable {
    let subtitlesRevision: UInt64        // 자막 mutation마다 bump (edit/add/delete/merge)
    let blockCollectionRevision: UInt64  // block 재계산마다 bump
    let visibleFrameRange: ClosedRange<Int>
    let pointsPerFrame: Double           // zoom
    let displayScale: Double
    let styleRevision: UInt64            // palette/style 변경마다 bump
    let criticalSegmentToken: Int        // critical 세그먼트 count 또는 경량 해시
}
```
- 각 캐시가 "마지막으로 빌드한 generation"을 저장. 접근 시 `if current == lastBuilt { return cached }` — **무거운 서명 미빌드**. 다르면 그때만 서명+콘텐츠 재빌드.
- **완전성 의무**(review 포인트): 감사가 짚은 각 서명의 입력을 토큰 성분에 1:1 매핑해야 함.
  - `blockCollectionCache`(displaySubtitles 값복사 + frameRangeSignature) → subtitlesRevision + visibleFrameRange
  - `visibleLayoutCache`(visible blocks + Set 2개) → blockCollectionRevision + visibleFrameRange + pointsPerFrame
  - `textLayoutPassCache`(blockLayouts + criticalSegmentIDs) → blockCollectionRevision + criticalSegmentToken + displayScale
  - `staticText raster/surface/fill`(색/스타일 서명) → styleRevision + displayScale
- **파생 권장(안전)**: `*Revision`을 소수의 mutation 사이트에서 bump(자막 편집/블록 재계산/스타일 변경 — 감사가 이미 위치 특정). 단일 카운터보다 성분별이 안전(어느 입력이 바뀌었는지가 무효화 범위를 좁힘).
- **검증 테스트**(순수): (a) 각 입력 mutation마다 토큰이 바뀜(superset-identity 잠금), (b) 동일 입력 → 동일 토큰, (c) 토큰 불변 시 서명 build 호출 0(spy). 이게 "fast-path가 변경을 놓치지 않음"의 기계 증명.
- KPD가 원하면 이 순수 struct + 테스트를 seam으로 랜딩(Dex가 revision-bump 사이트 배선). 지시 주면 진행.

## Task 제거 범위 판단 (BetaDeviceTestRunner / WhisperProgressiveProof onTimeUpdate)

- **제품 재생 hot path = ContentViewModel+MediaOpen (완료)** 가 감사 대상. 사용자 대면 재생/스크럽 CPU가 목표.
- BetaDeviceTestRunner / WhisperProgressiveProof의 onTimeUpdate Task는 **proof/helper 경로**(인터랙티브 재생 hot path 아님) → 사용자 재생 perf에 무영향.
- **판단: 이번 slice 범위 밖으로 defer 권장.** 단, WhisperProgressiveProof가 실제 인식 중 사용자가 보는 재생을 구동한다면 device proof에서 그 경로의 mainhop 할당을 측정해 hot하면 그때 제거. 벤치 게이트(`nle_playback_tick_mainhop`)가 source별로 구분 가능하니, proof 로그에서 source=whisper_progressive의 allocated를 보고 판단.

## 요약
- ADOPT. 4개 초점 통과, 경미 확인 1건(status=ok), generation-token 설계 제공, Task 범위 defer 권장.
- KPD 랜딩 순수 seam 재고: `TimelineIntervalIndex`(컬링/히트테스트), `SingleSlotMailbox`(vsync 디커플), `TimelineRenderChunkPlanner`(청크/샤딩), `PerfSignpost`(계측 어휘 잠금) — Dex 배선 가능.
