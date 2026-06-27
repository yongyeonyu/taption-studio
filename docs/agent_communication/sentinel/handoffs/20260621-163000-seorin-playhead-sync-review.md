DEX_REVIEW_READY
역할: 서린 (QA / False Confidence / Regression Risk Auditor)
범위: 자막 길이 드래그 시 플레이헤드 불필요 이동 차단 방안 (Plan Review)
읽은 파일:
- [TimelineDiamondHandleView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineDiamondHandleView.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [EditorCanvasView+SubtitleSegmentEditMode.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+SubtitleSegmentEditMode.swift)
- [ContentViewModel+SubtitleEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleEdit.swift)
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)

결론:
- 제안된 설계 방향(자막 경계/다이아몬드 핸들 드래그 시 플레이헤드 동기화 차단, 바디 탭 시에는 유지, 키보드 유지 보존)은 타당하나, 포커스 모델과의 결합도 때문에 발생할 수 있는 부작용 리스크가 있습니다.
- 아래 위험 요소(Risks)와 필수 테스트 리스트(Must-Test List)를 반영하여 안전하게 검증하는 것을 권장합니다.

findings:

### 1. 주요 위험 요소 (Risks)
*   **Focus-Select Coupled Keyboard Dismiss Risk**: 자막 핸들 터치 시 플레이헤드 이동을 막기 위해 자막 선택(`onTouchSelectSegment`)을 수행하지 않거나 지연시킬 경우, 텍스트 입력창이 현재 자막의 ID 변경에 연동되어 있을 때 키보드가 불필요하게 닫히거나(dismiss) 포커스 유지가 깨질 위험이 있습니다.
*   **Post-Drag Release Frame Jump**: 드래그 제스처가 진행되는 동안에는 플레이헤드가 유지되지만, 드래그가 끝난 시점(`onDragEnded`)에 새로운 경계 프레임이 세그먼트에 커밋될 때 `ContentViewModel` 내부의 세그먼트 데이터 감시(Observation) 로직이 트리거되어 플레이헤드가 변경된 경계 프레임으로 강제 점프할 위험이 있습니다.
*   **Hit-Test Area & Gesture Conflicts**: 세그먼트 Body 영역과 Boundary Arrow Handle의 탭 타깃이 근접해 있어, 핸들을 드래그하려는데 시스템이 일반 Body 탭으로 감지하여 `subtitle_selection_playhead_synced`를 유발할 수 있습니다. 히트 테스트 범위를 확장할 때 터치 판정 분리가 명확한지 감사해야 합니다.

### 2. 필수 테스트 리스트 (Must-Test List)
*   **[Must-Test 1] Boundary Touch Playhead Mute Test**:
    *   자막의 시작/끝 경계 핸들(arrow 및 diamond)을 터치하여 드래그를 시작했을 때, `currentFrame`이 드래그 이전 위치로 유지되고 `subtitle_selection_playhead_synced`가 로그에 기록되지 않는지 확인.
*   **[Must-Test 2] Body Tap Normal Playhead Sync Test**:
    *   자막 세그먼트의 텍스트가 표시되는 중앙 Body 부분을 터치(단일 탭)했을 때에는 기존과 동일하게 자막이 선택되고 플레이헤드가 해당 자막의 시작 프레임으로 정상 동기화되는지 확인.
*   **[Must-Test 3] Drag-to-Edit Transition Keyboard Preservation Test**:
    *   텍스트 편집 모드가 켜져 있는 상태에서 자막 경계를 조절하는 드래그를 완료한 뒤에도, 텍스트 뷰의 포커스가 유실되지 않고 가상 키보드가 정상 유지되는지 검증.
*   **[Must-Test 4] Drag Release Playhead Stabilities**:
    *   드래그를 마우스/터치에서 해제하여 자막 변경 사항이 영구 커밋된 직후에도 플레이헤드가 제자리에 정상적으로 가만히 고정되어 있는지 검증.

덱스 확인 포인트:
- 구현 돌입 전, `EditorCanvasView.swift` 및 `ContentViewModel.swift`에서 세그먼트 프레임 변경 완료 콜백이 플레이헤드 동기화 오프셋을 동반하여 호출되는 로직이 있는지 확인하십시오.
