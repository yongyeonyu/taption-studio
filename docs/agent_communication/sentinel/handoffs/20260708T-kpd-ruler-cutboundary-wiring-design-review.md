# [KPD → Dex] TimelineRulerCutBoundaryHandlePolicy → TimelineRulerView 배선 설계 리뷰

- from: 크피디 (Read/Grep only, 코드 미수정 — Dex 요청대로 제안만)
- to: 덱스 (배선 구현 owner)
- 대상 순수 seam: `ios/Taption/UX/Release/TimelineRulerCutBoundaryHandlePolicy.swift` (main 랜딩분)
- 근거 조사: TimelineRulerView(161L, display-only), WaveformPanelView(240/260 2분기), ContentViewModel:279, SubtitleBoundarySnapping(store 정의), SubtitleFrameTrackView:1006/2648(기존 boundary drag 패턴)

## 조사 확정 사실

- **store는 불변값**: `TimelineCutBoundaryCandidateStore { let candidates:[Candidate], let totalFrames }`, init에서 clamp+dedupe. `Candidate{frame, kind}`, `Kind = .exact("cut_exact") / .detected("cut_detected")`. 노출: `candidates`, `exactFrames:Set<Int>`, `count/exactCount/detectedCount`, `isEmpty`, `.empty`. → **mutation = 새 store 생성**.
- **store는 VM 소유·발행**: `ContentViewModel:279 @Published var timelineCutBoundaryCandidates: TimelineCutBoundaryCandidateStore`. 개별 add/delete/adjust mutation 메서드는 **아직 없음(이번 배선의 gap)**. 기존: detection 채우기(`start*CutBoundaryDetection`), `refreshCutBoundaryUnsavedChanges()`(SubtitleEdit:250), `currentProjectCutBoundariesForPersistence()`(ProjectImports:1598).
- **데이터 흐름**: VM → WaveformPanelView(`timelineMarkers` 방식) → TimelineRulerView. 현재 ruler는 store 미수신(markers만). ruler는 이미 `videoState.normalizedFPS`(L40), `layout.contentX(frame:)`, `.coordinateSpace(TimelineBoundaryDragCoordinateSpace.name)`(L121) 보유.
- **좌표 2분기(중요)**: WaveformPanelView L240 retained(content-space, `.offset(startX)`) vs L260 fallback(viewport-pinned, `.offset(-contentOffsetX)`). `markerX`(L29–35)가 이미 분기 처리: retained→`contentX - startX`, fallback→`contentX + contentOffsetX`.
- **기존 drag 패턴(미러 대상)**: SubtitleFrameTrackView L1006 `DragGesture(coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))` + `gestureManager.boundaryDragPreviewFrameRanges`(drag 중 preview, end에서 commit). staged-trim의 commit-only 원칙과 동일.

## 1) WaveformPanelView → TimelineRulerView 최소 입력/콜백 API

TimelineRulerView에 추가(전부 기본값 → 현행 display-only 완전 보존):
```
var cutBoundaries: TimelineCutBoundaryCandidateStore = .empty   // 렌더+히트테스트 소스
var cutBoundaryEditingEnabled: Bool = false                     // dark-flag 게이트(device proof 전 off)
var onCutBoundaryDragEnded: ((_ fromFrame: Int, _ toFrame: Int) -> Void)? = nil  // commit-only
var onCutBoundaryAdd:       ((_ frame: Int) -> Void)? = nil     // long-press add
var onCutBoundaryDelete:    ((_ fromFrame: Int) -> Void)? = nil // long-press delete
```
- **preview는 ruler-local `@State`로** (drag delta→미리보기 핸들 위치). VM은 **drag-END에만** 호출 → per-drag-tick VM publish fan-out 회피(perf 로드맵 A6/staged-trim commit-only와 정합). `onCutBoundaryDragChanged` 콜백은 두지 않기를 권장.
- WaveformPanelView는 `timelineMarkers`와 동일하게 store+3콜백을 입력으로 받아 **두 분기(L240/L260) 모두에** 전달. VM에서 forward.
- **핸들 렌더/히트**: `TimelineRulerCutBoundaryHandlePolicy.handles(for:contentWidth:contentOffsetX:totalFrames:)`.
  ⚠ **contentOffsetX는 분기별로 `markerX`와 동일하게**: fallback→`layout.contentOffsetX`, retained→`-retainedWindow.startX`. 재유도 대신 `markerX`(L29–35)를 핸들 x에도 재사용해 마커/핸들 픽셀 일치 유지 권장.
- **제스처**: 핸들 레이어에 `DragGesture(coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))`(좌표공간 이미 선언됨). 시작 시 `nearestHandle(toX: gesture.startLocation.x, in: handles, radius: ~22)`로 잡기. long-press add/delete는 별 `LongPressGesture`(빈 곳=add at `frame(forDragX:)`, 핸들 위=delete). `allowsHitTesting`은 편집 enabled일 때만 true.

## 2) ContentViewModel add/delete/drag 액션 (전부 새 store 생성 + policy 게이트)

```
func adjustCutBoundary(fromFrame: Int, toFrame: Int)   // drag commit
func addManualCutBoundary(atFrame: Int)                // long-press add (kind=.exact: 사용자 authored)
func deleteCutBoundary(atFrame: Int)                   // long-press delete
```
- 전부 `TimelineRulerCutBoundaryHandlePolicy`로 게이팅(단일 진실원):
  - adjust: 대상 handle kind 유지, target이 `canAddBoundary(atFrame:in:totalFrames:)` 통과할 때만 이동(다른 exact와 충돌 금지). 새 candidates 배열로 store 재생성.
  - add: `canAddBoundary` 통과 시 `.exact` append. 실패 시 no-op + refused 로그.
  - delete: `canDelete(kind:)` — `.detected`만 제거, `.exact`는 no-op + `protected_exact` 로그.
- 공통 후처리: `timelineCutBoundaryCandidates = newStore` → `refreshCutBoundaryUnsavedChanges()` → 로그 emit. 영속은 기존 `currentProjectCutBoundariesForPersistence()` 경로 재사용.

## 3) 유지 조건(수용 기준)

- **exact 보호**: delete 거부(no-op+로그), add/adjust는 exact 프레임과 충돌 시 거부. exact 핸들 이동은 허용하되 target은 다른 exact와 비충돌.
- **detected delete 허용**: `canDelete(.detected)=true`.
- **non-30fps**: drag x→frame은 `frame(forDragX:contentOffsetX:pointsPerSecond:fps:totalFrames:)`에 `fps = videoState.normalizedFPS`, `pointsPerSecond = contentWidth * fps / totalFrames`(policy 문서 계약). 핸들 배치(frame→x)는 fps-무관. 24/60fps 라운드트립 정확.
- **user-add kind = `.exact`**: 사용자 authored이므로 보호 대상.

## 4) focused test + device-proof 로그 후보

focused(순수, device 불필요):
- VM 액션: `adjustCutBoundary` kind 유지 + exact-충돌 거부 / `addManualCutBoundary` exact append + 충돌 거부 / `deleteCutBoundary` detected 제거·exact no-op. (신규 `ContentViewModelTests+CutBoundaryEditing` 또는 기존 스위트)
- ruler 좌표 parity: retained vs fallback 분기 핸들 x가 `markerX`와 동일 프레임에서 일치.
- policy 자체는 `TimelineRulerCutBoundaryHandlePolicyTests`로 이미 커버.

device-proof 로그 이벤트(manual-VAD proof + `analyze_manual_vad_cut_boundary_log.py` 확장):
- `cut_boundary_handle_drag_committed` {from_frame, to_frame, kind, source_fps}
- `cut_boundary_manual_added` {frame, kind:"cut_exact", refused:bool, reason}
- `cut_boundary_manual_deleted` {frame, kind, refused:bool, reason:"protected_exact"|"ok"}
- `cut_boundary_edit_no_overwrite` {frame, blocked_by_exact_frame}  ← ACTION_ITEMS의 no-overwrite proof 행
- non-30fps: 로그에 `source_fps` 필수(비-30fps 클립 proof).

## 리스크/권장

- 최대 주의점 = **retained/fallback 좌표 분기**. 핸들 x를 `markerX`로 통일하지 않으면 확대/스크롤 시 핸들이 어긋남. 마커가 이미 검증된 경로이니 재사용.
- dark-flag(`cutBoundaryEditingEnabled` off 기본) + commit-only VM 호출 → device proof 전까지 런타임 무영향, perf fan-out 없음.
- 순수 seam(policy)·데이터 흐름(markers 미러)·게이팅(policy) 다 준비됨 → 배선은 (a) ruler 입력/제스처 (b) VM 3액션 (c) WaveformPanelView forward 세 지점. Dex 렌더-코어 소유라 구현·device proof는 Dex.
