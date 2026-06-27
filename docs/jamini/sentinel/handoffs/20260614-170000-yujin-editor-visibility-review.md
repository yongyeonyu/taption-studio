DEX_REVIEW_READY
역할: 유진 (Interaction / Workflow)
범위: Subtitle Editor Edit Visibility vs Segment Edit Layout Conflict Review

# Handoff Report — Subtitle Editor Edit Visibility & Layout Conflict

## 1. Observation
- iPad landscape 환경의 자막 에디터 편집 모드(`editingSubtitleEditor`) 진입 시, 소프트웨어 키보드가 나타나면 편집 중인 자막 트랙(Subtitle Segment Row)이 키보드나 타임라인 뒤에 완전히 가려져 보이지 않는 심각한 가시성 차단 현상이 감지되었습니다.
- 이는 타임라인 세그먼트 편집 시에는 트랙을 위로 올리는 리프팅(Lift) 정책이 작동하지만, 자막에디터 패널 편집 시에는 이 오프셋 리프트가 `0`으로 제한되어 트랙이 바닥에 그대로 머물러 있기 때문입니다.

## 2. Layout Policy Synthesis (공유 및 분리 정책)

### A. 공유해야 할 레이아웃 정책 (Unified Lift Offset)
- **자막 트랙 가시성 보장**: 텍스트를 타이핑하는 동안에도 현재 편집 대상인 자막의 Waveform 및 좌우 스냅 경계선은 시각적으로 키보드 위에 확실히 드러나야 합니다.
- **키보드 회피(Avoidance)**: `KeyboardNavigationOverlayPolicy.subtitleSegmentsKeyboardLiftInset`이 `isSubtitleEditorTextFocused` 상태에서도 `keyboardHeight` 또는 적절한 비율의 리프트 오프셋을 반환하도록 개선하여, 자막 세그먼트 패널 전체를 키보드 위쪽 공간으로 밀어 올려야 합니다.

### B. 분리해야 할 레이아웃 정책 (Targeted Height Management)
- **자막에디터 패널(SubtitleEditorPanelView)의 높이**:
  - *자막에디터 편집모드*: 에디터가 주 화면이므로 패널 높이를 과도하게 쪼그라뜨리지 않고, 편안한 텍스트 입력창 높이(최소 180~200pt 이상)를 확보한 채 키보드 바로 위에 배치해야 합니다.
  - *타임라인 세그먼트 편집모드*: 타임라인 편집(드래그, 슬라이스, 경계 조정)이 주 화면이므로 에디터 패널 높이를 최소화(예: 80pt 이하)하여 타임라인 트랙 영역의 작업 가독성을 최대화합니다.

---

## 3. Refactoring Risks & Owner Seam (파일 분리 시 주의점)

향후 `EditorCanvasView.swift` 및 Layout 헬퍼를 분리/리팩토링할 때 주의해야 할 결합 영역(Owner Seams)입니다.

1. **Coordinate Space(좌표계) 동기화 오류**:
   - `widgetFrame(for:from:topReservedHeight:)` 등은 컨테이너 내부 좌표계(local bounds)를 기준으로 계산합니다.
   - 키보드는 OS 글로벌 윈도우 기준의 프레임을 반환하므로, 두 좌표계 간의 변환 오차 및 안전 영역(`safeAreaInsets.bottom`) 계산 오차가 생기면 뷰가 키보드 아래로 묻히거나 반대로 과도하게 붕 뜨는 현상이 유발됩니다.
2. **SwiftUI State Churn 및 1프레임 렌더링 딜레이**:
   - 키보드가 팝업되는 시점에 `@State`인 `keyboardHeight`가 변경되면서 화면 전체가 다시 렌더링(re-render)됩니다.
   - 이때 `SubtitleEditorPanelView` 내부에 포커싱된 텍스트필드가 렌더링 사이클 지연으로 인해 일시적으로 unmount/mount를 겪으며 포커스를 잃고(blur), 키보드가 도로 내려가는 악순환(race condition)이 발생하기 쉬운 위험 Seam입니다.
3. **`SubtitleEditorPanelView` 내부 스크롤 뷰 포커스 잠금**:
   - 에디터가 쪼그라들 때 내부 스크롤 뷰가 활성 자막 셀을 가운데로 스크롤(`scrollTo`)해 주어야 합니다. `timelineSelectionFocusToken`과의 트리거 시점이 어긋나면 텍스트 커서가 찌그러진 프레임 밖으로 가려지는 현상이 생깁니다.

---

## 4. Verification Plan

- **Manual Verification Sequence**:
  1. 앱에 비디오를 로드하고 자막에디터 패널에서 특정 자막 행을 선택해 편집 모드에 진입합니다.
  2. 키보드가 올라왔을 때, 화면 하단 자막 트랙이 키보드 바로 위로 밀려 올라와 Waveform과 세그먼트 경계가 모두 온전히 보이는지 확인합니다.
  3. 자막에디터 패널의 높이가 가독성 있게 확보되는지 대조합니다.
- **Focused Tests Run**:
  - 캔버스의 레이아웃 스펙 계산 유닛 테스트가 정상 빌드 및 통과되는지 확인합니다:
    ```bash
    xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorWidgetLayoutTests -quiet
    ```
