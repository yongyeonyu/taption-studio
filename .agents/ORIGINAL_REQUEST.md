# Original User Request

## Follow-up — 2026-06-13T20:17:05Z

Fixes and improvements to the subtitle segment editor mode in Taption, resolving UI/UX clipping, handle overlap, focus retention under keyboard, and arrow navigation bugs.

Working directory: /Users/u_mo_c/Documents/taption
Integrity mode: benchmark

## Requirements

### R1. Global Canvas Positioning and Visibility
Move the global canvas timeline slightly upward so it is fully visible and not clipped. Currently, it is drawn in `EditorCanvasView+Widgets.swift` or `VideoTimelinePanels.swift`.

### R2. Resize Handle Visibility
Hide the L-shaped corner resize handle ("ㄴ"자 핸들) when the editor is in subtitle text editing mode (both subtitle editor panel and timeline segment editor). This handle is drawn by `EditorLayoutSplitHandleLayer` in `EditorWidgetLayoutHandleView.swift`. It should be hidden when `editorMode.isEditing` is true.

### R3. Subtitle Editor Panel Frame Adjustments under Keyboard
Modify the frame of the subtitle editor panel when keyboard text editing is active so that the active/selected row is not obscured by the keyboard.
- Adjust the subtitle editor's widget frame height by subtracting the keyboard height during editing, keeping the overall safe area ignored to prevent other layouts from squishing.
- Modify `subtitleEditorWidgetFrame(from:topReservedHeight:)` or the corresponding layout calculations to account for `keyboardHeight` when `isSubtitleEditorTextFocused` or `editingSubtitleEditorID != nil` is true.

### R4. Arrow Navigation Dismiss Bug Fix
Fix the bug where pressing hardware keyboard arrow keys in the subtitle editor row text field causes the editing mode to exit.
- Inside `EditorCanvasView.swift`, the `onMoveUp` and `onMoveDown` callbacks of `GlobalKeyboardShortcutView` are currently bound to `selectAdjacentSubtitle(direction:)`, which terminates editing mode.
- Update these callbacks so that if `editorMode.isEditing` is true, they route to `moveKeyboardNavigationUp()` and `moveKeyboardNavigationDown()` respectively, preserving the editing mode during focus transfer.

## Acceptance Criteria

### UI/UX Layout
- [ ] Global canvas timeline is fully visible without clipping.
- [ ] L-shaped handle is invisible when editing mode (`editorMode.isEditing`) is active.
- [ ] Subtitle editor panel height is adjusted to fit above the keyboard during text editing.

### Keyboard Navigation
- [ ] Pressing Up/Down arrow keys on a hardware keyboard in subtitle editor editing mode successfully transfers focus to the adjacent row without exiting edit mode.

## Verification Plan

### Manual Verification
- Deploy to a connected iPad device using `Scripts/install_connected_device.sh`.
- Verify the global canvas positioning, resize handle visibility in editing mode, and subtitle editor frame height when editing with the software keyboard.
- Verify that pressing Up/Down arrow keys on a hardware keyboard navigates rows while remaining in edit mode.

## Follow-up — 2026-06-13T22:52:54Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: subtitle segment move drag-and-drop UX
요청: 자막 이동모드에서 magnet off + silence gap snap disable, subtitle reorder preview moves neighbors immediately, out-of-viewport drag should keep viewport revealing the dragged box. Review changed owner files only and write DEX_REVIEW_READY handoff with findings/tests.

HANDOFF_CONTRACT:
1. Chat ACK/WORKING은 참고용이다. 최종 신뢰 기준은 물리 파일이다.
2. review/draft 결과가 있으면 .agents/sentinel/handoffs/ 아래 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장한다.
3. .agents/sentinel/handoff.md는 기존 내용을 절대 overwrite하지 말고, 상단 index pointer만 prepend한다.
4. root conversation에 WORKING을 보내지 않는다. 확실히 ACK를 보낼 수 없으면 chat signal을 생략하고 파일 handoff만 완료한다.

태스크 상세:
1. 자막 전체 이동모드(Whole-segment move / drag) 시 다음 3가지 UX 개선에 관련된 소스 코드 owner 파일들을 식별하고 분석하십시오:
   - 자막 이동 중 자석 효과 비활성화(magnet off) 및 무음 세그먼트(silence gap) 스냅 비활성화.
   - 자막 순서 재배치 프리뷰 시 이웃 세그먼트들을 즉시 이동(moves neighbors immediately).
   - 뷰포트 영역 밖으로 드래그 시 드래그 중인 박스가 화면에 보이도록 뷰포트를 계속 갱신(out-of-viewport drag should keep viewport revealing the dragged box).
2. 각 항목별로 현재 어떻게 구현되어 있는지 분석하고, 요구사항을 구현하기 위한 최소 패치 지점과 코드 설계 가이드를 도출하십시오.
3. 이 동작을 검증하기 위한 focused unit tests/integration tests 후보들을 제시하십시오.
4. 분석 및 검증 결과 보고서를 `DEX_REVIEW_READY` 형식으로 작성하여 `.agents/sentinel/handoffs/` 디렉토리 아래 새 timestamp 파일(예: `20260614-xxxxxx-drag-drop-ux.md`)로 저장하십시오.
5. `.agents/sentinel/handoff.md` 상단에 새 handoff 파일 경로를 index pointer로 prepend하십시오.
6. 본인의 working directory인 `/Users/u_mo_c/Documents/taption/.agents/reviewer_yujin_drag_drop_ux/` 아래에 detailed `analysis.md`와 `handoff.md`를 작성하십시오.
7. 완료되면 parent agent (conversation ID: ed6791ce-fda5-451d-a55f-742eee0b4d2a)에게 결과를 보고하는 send_message를 호출하십시오.

규칙:
- 구현하지 말고 요청된 support/review/draft만 수행
- 요청 범위를 넓히지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 하지 말 것
- recurring timer, self-spawned heartbeat, idle nag task를 만들지 말 것
- active 상태에서는 ACK, WORKING, DONE, BLOCKED만 짧게 출력할 것
- 최신 DEX control update가 오래된 규칙보다 우선이다

## Follow-up — 2026-06-13T23:08:05Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: subtitle move yellow box vs red dashed insertion UX
요청: 대표님 피드백: 자막 이동모드 long press/drag에서 빨간 점선 위치가 맞고 노란 박스가 너무 앞/뒤로 밀림. 노란 박스를 빨간 점선 기준에 맞추고, 자막 재정렬 preview가 빨간 점선으로 반짝이며 새로고침되는 느낌을 제거해 일반 영상 편집 컷 이동처럼 깔끔하게 보이게 할 owner 파일/테스트 위험만 review. 구현하지 말고 DEX_REVIEW_READY 파일 handoff 작성.

HANDOFF_CONTRACT:
1. Chat ACK/WORKING은 참고용이다. 최종 신뢰 기준은 물리 파일이다.
2. review/draft 결과가 있으면 .agents/sentinel/handoffs/ 아래 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장한다.
3. .agents/sentinel/handoff.md는 기존 내용을 절대 overwrite하지 말고, 상단 index pointer만 prepend한다.
4. root conversation에 WORKING을 보내지 않는다. 확실히 ACK를 보낼 수 없으면 chat signal을 생략하고 파일 handoff만 완료한다.

## Follow-up — 2026-06-13T23:31:40Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: ios/Taption/UI/Release/EditorCanvasView.swift, ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift, ios/Taption/UI/Release/SubtitleEditorRowView.swift, ios/Taption/UI/Release/SubtitleEditorPanelView.swift, ios/Taption/UX/Release/EditorWidgetLayout.swift
요청: file-scoped workflow review only. 자막 세그먼트 에디터 모드에서 글로벌 캔버스가 너무 아래로 밀리고, 이전/다음 화살표 이동 시 선택된 자막 에디터 행이 하단에 가려지며, 자막 에디터 더블클릭이 편집 모드에 진입하지 않는 원인 후보와 안전한 수정 포인트만 정리해줘. 구현하지 말고 handoff만.

HANDOFF_CONTRACT:
1. Chat ACK/WORKING은 참고용이다. 최종 신뢰 기준은 물리 파일이다.
2. review/draft 결과가 있으면 .agents/sentinel/handoffs/ 아래 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장한다.
3. .agents/sentinel/handoff.md는 기존 내용을 절대 overwrite하지 말고, 상단 index pointer만 prepend한다.
4. root conversation에 WORKING을 보내지 않는다. 확실히 ACK를 보낼 수 없으면 chat signal을 생략하고 파일 handoff만 완료한다.

## Follow-up — 2026-06-13T23:42:40Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: ios/Taption/UI/Release/SegmentTimelineBlockView.swift, ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift, ios/Taption/UI/Release/SubtitleFrameTrackView.swift, ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift, ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift
요청: workflow review only. 사용자 요청은 자막 이동 모드를 과감히 축소해서 '화살표 꾹 눌러 노란 상태' 경로만 남기고, 나머지 이동 진입/미리보기는 일단 비활성화한 뒤 빨간 점선 기준으로 네모 박스가 따라가게 만드는 것. 어떤 경로를 잠그고 어떤 preview source를 box anchor로 삼아야 안전한지 findings만 handoff로 정리해줘. 구현하지 말 것.

HANDOFF_CONTRACT:
1. Chat ACK/WORKING은 참고용이다. 최종 신뢰 기준은 물리 파일이다.
2. review/draft 결과가 있으면 .agents/sentinel/handoffs/ 아래 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장한다.
3. .agents/sentinel/handoff.md는 기존 내용을 절대 overwrite하지 말고, 상단 index pointer만 prepend한다.
4. root conversation에 WORKING을 보내지 않는다. 확실히 ACK를 보낼 수 없으면 chat signal을 생략하고 파일 handoff만 완료한다.

## Follow-up — 2026-06-14T08:43:21+09:00

Read and review the files in the scope:
- ios/Taption/UI/Release/SegmentTimelineBlockView.swift
- ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift
- ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift

The user request is: 자막 이동 모드를 과감히 축소해서 '화살표 꾹 눌러 노란 상태' 경로만 남기고, 나머지 이동 진입/미리보기는 일단 비활성화한 뒤 빨간 점선 기준으로 네모 박스가 따라가게 만드는 것. 어떤 경로를 잠그고 어떤 preview source를 box anchor로 삼아야 안전한지 findings만 정리하시오. 구현은 절대로 하지 마십시오 (Support review only).

Create the files inside `/Users/u_mo_c/Documents/taption/.agents/reviewer_yujin_drag_scaling_review/`:
1. `analysis.md` (detailed explanation of which paths to lock, which preview source to use as box anchor, minimum patch location, UX/workflow risks)
2. `handoff.md` (structured handoff: Observation, Logic Chain, Caveats, Conclusion ending with DEX_REVIEW_READY)

## Follow-up — 2026-06-25T23:27:31+09:00

Taption iPad subtitle editor의 현재 dirty tree (build 73 기준)에서 재생 중 CPU p95 101% 병목, 플레이헤드 꼬리/자막 경계 blur, 120Hz SwiftUI invalidation 폭발, 자막 경계 바운더리 돌파 시 stutter를 종합적으로 해결한다. sync/time/frame 로직 변경이 허용되지만, 120Hz timeline cadence는 유지해야 한다.

Working directory: /Users/u_mo_c/Documents/taption
Integrity mode: development

## Critical Architectural Constraints (from lesson_n_learned.md)

아래 규칙은 실기기 iPad에서 반복적으로 증명된 교훈이며, 이번 최적화에서 반드시 준수해야 한다:

1. **120Hz cadence는 절대 낮추지 않는다.** CPU 압력을 줄이기 위해 60Hz cap을 거는 것은 금지. 120Hz를 유지하면서 tick당 작업량을 줄여야 한다.
2. **Timeline panes는 하나의 playback render clock을 공유한다.** waveform과 subtitle pane이 각각 CADisplayLink를 소유하지 않는다.
3. **Subtitle segment border와 playhead body tail은 하나의 2D renderer owner가 그린다.** SubtitleSegmentTrackCanvasLayer가 segment fill/border를 그리면 playhead body tail도 같은 Canvas가 그린다.
4. **1 physical pixel line은 pixel center에 정렬한다** — `(floor(x * scale) + 0.5) / scale`. Edge 정렬이 아닌 center 정렬.
5. **Hard 2D chrome은 filled rect primitive로 그린다** — `context.stroke(Path(...))` 사용 금지. 대신 pixel-aligned filled rect를 사용한다.
6. **Canvas border는 opaque-composited color를 사용한다** — 반투명 stroke 및 상시 `compositingGroup()` 금지.
7. **Playback 중 editing cursor(UITextView)는 자막 경계마다 이동하지 않는다.** Selection/visual chrome만 따라가고, 실제 text-view editing target 이동은 playback 정지 후 1회만 수행한다.
8. **재생 중 inline text focus acquisition 금지.** 정지 시점에만 지연 복구한다.
9. **Pixel-align the timeline motion transform, not only the primitives inside it.** 부모 SwiftUI `transformEffect`의 fractional x offset도 `displayScale` 기준으로 정렬한다.
10. **AVPlayerLayer는 이미 GPU 재생 경로이다.** 커스텀 Metal 재생 렌더러를 만들기 전에 CPU-side sync churn을 먼저 줄인다.

## Requirements

### R1. CPU p95 저감
재생 중 메인 스레드 CPU 점유율을 현재 p95 101%에서 p95 65% 이하로 낮춘다. 120Hz timeline cadence를 유지하면서 `addPeriodicTimeObserver` 콜백 빈도, SwiftUI `videoState` 배포 빈도, `emitPlaybackDiagnostic` 메인 스레드 연산을 최적화하여 메인 스레드 부하를 절감한다.

### R2. Playhead tail / segment border blur-free 복원
SubtitleSegmentTrackCanvasLayer가 segment fill, border, playhead body tail을 모두 pixel-aligned filled rect로 그려서, 정지 상태 및 재생 중 모든 프레임에서 iPad Retina 해상도(2x/2.2x) 기준 blur가 발생하지 않도록 한다. 부모 viewport transform도 displayScale 기준으로 정렬한다.

### R3. 120Hz SwiftUI invalidation 격리
playback tick마다 SwiftUI 뷰 트리 전체가 무효화되는 구조를 개선한다. `videoState` @Published 변경이 waveform/ruler/subtitle track 전체를 body 재평가하지 않도록 하되, 120Hz render cadence 자체는 유지한다. Timeline panes가 하나의 playback render clock을 공유하도록 한다.

### R4. Canvas 드로잉 경로 정리
`Canvas(rendersAsynchronously: true)` 전환 시 발생하는 드래그/스크롤 중 렌더링 프레임 불일치 blur 리스크를 해결한다. 동기 Canvas가 blur-free chrome을 보장하는 기본 경로로 유지되거나, 비동기 Canvas를 사용하되 pixel-locked drawing이 깨지지 않는 방법을 구현한다.

### R5. 자막 경계 바운더리 돌파 시 stutter 제거
재생 중 자막 세그먼트 경계를 통과할 때 발생하는 시각적 버벅임(stutter)을 제거한다. `selectedSubtitleID` 변경, active subtitle sync, keyboard focus churn이 메인 스레드에 병목을 주지 않도록 한다. Playback 중 editing target(UITextView)은 이동하지 않고 selection visual만 따라가며, 정지 시 1회 복구한다.

## Acceptance Criteria

### CPU Performance
- [ ] 실기기 iPad에서 60초 연속 재생 후 `playback_performance_sample` 로그의 `process_cpu_p95` ≤ 65
- [ ] 120Hz timeline render cadence가 로그 `effective_render_fps` ≥ 110으로 유지됨
- [ ] `emitPlaybackDiagnostic` 연산이 메인 스레드에서 실행되지 않음 (background queue 격리 확인)

### Pixel-Aligned Blur-Free Chrome
- [ ] 정지 상태에서 프레임 68, 90, 125, 147, 169, 204, 283에 playhead tail과 segment top border가 blur 없이 선명하게 표시됨 (실기기 iPad 스크린샷 증거)
- [ ] 드래그 중 VAD boundary에서 playhead tail이 gray로 표시되지 않고 정상 green 유지
- [ ] `context.stroke(Path(...))` 호출이 SubtitleSegmentTrackCanvasLayer의 hard chrome 경로에 존재하지 않음

### SwiftUI Invalidation
- [ ] playback tick에서 `SegmentTimelineBlockView.body` 재평가 횟수가 자막 경계 통과 시에만 발생 (초당 0~3회 수준, 30회/초 아님)
- [ ] waveform/ruler pane이 독립 CADisplayLink 대신 공유 render clock을 사용

### Boundary Stutter
- [ ] 재생 중 자막 경계 통과 시 `text_view_dismantled_unregistered` / `keyboardWillHide` / `reacquire` 이벤트 시퀀스가 발생하지 않음
- [ ] playback 중 `editingTimelineSubtitleID` 변경이 0회 (정지 후에만 변경)

### Build / Test
- [ ] `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` 성공
- [ ] 기존 단위 테스트 모두 통과
- [ ] 실기기 iPad 설치 및 60초 재생 테스트 성공


## 2026-06-30T15:00:23Z

### User Handoff Index Update
The user cleaned up previous watchdog probe entries in `docs/agent_communication/sentinel/handoff.md` and added `review_taption_localization_qa_20260629.md` as the Latest Handoff.

### DEX_TASK_PACKET 1
프로젝트: /Users/u_mo_c/Documents/taption
역할: 한결
범위: NLE/STT parallel architecture
요청: Taption STT worker, playback, editor state ownership 분리 구조를 현재 owner 파일 기준으로 검토하고, MainActor 병목/actor boundary/resource governor 개선안을 파일 handoff로 정리. 구현하지 말고 review/draft only.

### DEX_TASK_PACKET 2
프로젝트: /Users/u_mo_c/Documents/taption
역할: 서린
범위: Large STT iPad runtime logs/model lifecycle
요청: 실제 iPad Large STT 재현에서 확인해야 할 로그 필드, 모델 재다운로드 원인 후보, Medium gate/path 확인 포인트를 파일 handoff로 정리. 구현하지 말고 review/draft only.
## Follow-up — 2026-07-01T02:00:00Z

# Resuming from a compaction

You are continuing work on the task described above, but you have lost access to the full conversation history, and need to resume work efficiently using the progress summary below:

<summary>

### 1. Task Overview
- **Core Request**: Coordinate and compile reviews on:
  1. **NLE/STT Parallel Architecture**: `@MainActor` bottlenecks, actor boundaries, and resource governors.
  2. **Large STT Model Lifecycle**: Model download/prewarm, loop causes, and Medium model gate eligibility.
  3. **STT Medium Stuck Delete/Install State**: Cleaning dot-directories and empty parent folders on delete.
  4. **SubtitleFrameTrackView Splitting Design Draft**: Splitting the 2,073-line file to prevent merge conflicts.
- **Success Criteria**: Generate and save reviews under `docs/agent_communication/sentinel/handoffs/`, prepend pointers in `docs/agent_communication/sentinel/handoff.md`, and relay `DEX_REVIEW_READY` reports to the parent `aa4dc40d-4c66-45ce-ab51-5d55440a5ba6`.
- **Constraints**: Review/draft only (no production code edits). Maintain a dirty worktree.

### 2. Progress
- **Completed**:
  - Spawned and received reports from subagents **한결** and **서린** for NLE/STT parallel architecture, Large STT lifecycle, Medium stuck delete state, and `SubtitleFrameTrackView.swift` split design.
  - Written compiled sentinel handoff report: `docs/agent_communication/sentinel/handoffs/review_taption_sentinel_compiled_20260701.md`.
  - Updated Handoff Index: `docs/agent_communication/sentinel/handoff.md` with links to the compiled report and individual review files.
  - Appended request logs to `.agents/original_prompt.md`.
  - Sent final `DEX_REVIEW_READY` messages to the parent agent `aa4dc40d-4c66-45ce-ab51-5d55440a5ba6`.

### 3. Key Findings
- **NLE/STT Parallel Architecture**: Playback stutter is caused by `@MainActor` doing O(N log N) segment merging, renumbering, and overlap checks during progressive STT updates. The proposed three-tier architecture involves a background `STTWorkerActor`, a background `SubtitleRepositoryActor`, and a main-thread `ContentViewModel` consuming immutable cache snapshots. A `Dynamic Concurrency Governor` will reduce STT worker threads when playback is active or frame drops occur.
- **Large STT Lifecycle & Stuck State**: Re-download loops are triggered because `isCompleteWhisperMenuModelDirectory` checks only for `MelSpectrogram.mlmodelc`. Interrupted compiles leave folders empty or invalid. Hidden `.cache/huggingface` dot-folders escape delete scans due to `.skipsHiddenFiles` in `fileManager.enumerator`. Parents are left empty on variant deletion.
- **SubtitleFrameTrackView Splitting**: Splitting target identified as `SubtitleFrameTrackView.swift` (2,073 lines). Plan splits it into 4 parts: Cache (`+Cache.swift`), Subviews (`+Subviews.swift`), Helpers (`+Helpers.swift`), and Main Body (`SubtitleFrameTrackView.swift` ~600 lines) using `internal` visibility to bridge private structures.

### 4. Active Context
- **Subagents**:
  - `hangyeol` (Systems Architect / Architecture): `0156aaf9-cb9b-4335-b6cb-4f052f08ce48` / `a75f9e48-3a81-405d-b287-1b5cf9923143` (both completed task iterations).
  - `seorin` (QA Specialist): `514e4337-941f-4a0e-94cc-6a8019d647ca` / `d3a1691f-57e7-4060-bdef-092d78cde9b8` (both completed task iterations).
- **Worktree State**: Dirty (contains updated request logs and handoff files, no production code edits).

### 5. Next Steps
1. **Await Parent Decision**: Await instruction or implementation execution feedback from parent agent `aa4dc40d-4c66-45ce-ab51-5d55440a5ba6`.
2. **Victory Auditing**: If parent requests completion of this milestone, trigger a Victory Auditor subagent to perform mandatory validation.

### 6. Commitments & Constraints
- Review/draft only (no production code modifications).
- User-visible text and coordinates must remain in English.

</summary>
