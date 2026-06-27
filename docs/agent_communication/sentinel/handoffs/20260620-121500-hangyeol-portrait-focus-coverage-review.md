DEX_REVIEW_READY
역할: 한결
범위: ios/TaptionUITests/TaptionUITests.swift
읽은 파일: ios/TaptionUITests/TaptionUITests.swift, ios/Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift, ios/Taption/UI/Release/VideoTimelinePanels.swift
결론:
- 두 Portrait 모드 포커스 전이 시나리오 중 **`portrait subtitle-editor row tap` 시나리오를 1순위(우선순위 높음)**로, **`portrait timeline after scrub direct tap` 시나리오를 2순위(우선순위 낮음)**로 정의합니다.
- **1순위 선정 이유**: 세로(Portrait) 모드에서는 타임라인 조작 면적이 매우 좁고 키보드가 화면을 많이 차지하여, 사용자의 주요 편집 동작이 하단 타임라인보다 자막 리스트(Subtitle Editor Panel) 상에서 직접 위아래를 탭하며 이루어집니다. 따라서 자막 에디터 리스트 내부의 row tap을 통한 포커스 전이 및 키보드 유지 검증이 가장 기본적이고 빈번한 UX 검증 대상입니다.
- **2순위 선정 이유**: 글로벌 캔버스 스크럽으로 일시 정지/보존 중이던 포커스 상태를 타임라인 직접 탭으로 깨고 다른 세그먼트로 강제 이동시키는 것은 2차적인(Secondary) 엣지 케이스 흐름입니다.

findings:
1. **`portrait subtitle-editor row tap` (1순위) 최소 Assert 설계**
   - **셋업**: `XCUIDevice.shared.orientation = .portrait` 및 `extraEnvironment: ["AISS_FORCE_SUBTITLE_EDITOR_INLINE_EDIT": "1"]`로 설정.
   - **Initial State Assert**: 최초 자막 행 포커스 진입 및 키보드 표출 확인
     ```swift
     XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
     let initialHideCount = keyboardHideCount(app)
     let targetRow = app.textViews.matching(NSPredicate(format: "identifier BEGINSWITH %@", "field.subtitle_editor_text.")).element(boundBy: 1)
     let targetIndex = Int(targetRow.identifier.split(separator: ".").last ?? "") ?? -1
     ```
   - **Action**: 두 번째 자막 행 탭
     ```swift
     targetRow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
     ```
   - **Focus & Keyboard Assert**:
     ```swift
     // 1. 포커스가 지정한 타겟 자막 인덱스로 이동했는지 확인
     XCTAssertEqual(activeSubtitleEditorIndex(app), targetIndex, "Focus did not transfer to target row index")
     // 2. 키보드가 여전히 노출되고 있는지 확인
     XCTAssertTrue(app.keyboards.firstMatch.exists, "Keyboard should remain visible after row tap")
     // 3. 키보드 깜빡임이나 재생성이 일어나지 않고 동일 세션을 유지하는지 확인
     XCTAssertEqual(keyboardHideCount(app), initialHideCount, "Keyboard must not be dismissed/recreated on row tap")
     ```

2. **`portrait timeline after scrub direct tap` (2순위) 최소 Assert 설계**
   - **셋업**: `XCUIDevice.shared.orientation = .portrait` 및 `extraEnvironment: ["AISS_FORCE_TIMELINE_INLINE_EDIT": "1"]`로 설정.
   - **Initial State & Action**: 글로벌 캔버스 횡방향 스크럽으로 포커스 전이 suppression 상태를 유도한 후, 타임라인에서 현재 편집 중이 아닌 타일 직접 탭.
     ```swift
     let initialHideCount = keyboardHideCount(app)
     let initialEditingIndex = activeTimelineTextInputIndex(app, timeout: 8)
     // 스크럽 수행 및 텍스트 전송 보류 검증
     let globalCanvas = app.descendants(matching: .any).matching(identifier: "panel.global_canvas").firstMatch
     let scrubStart = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.50))
     let scrubEnd = globalCanvas.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.50))
     scrubStart.press(forDuration: 0.05, thenDragTo: scrubEnd)
     assertCurrentRunDiagnosticsSuppressScrubTransfer(step: "portrait-scrub-suppression")

     // 다른 타임라인 자막 타일 탭
     let targetTile = nonEditingVisibleTimelineSegmentTile(app, excludingIndex: initialEditingIndex, timeout: 4)
     let targetIndex = Int(targetTile.identifier.split(separator: ".").last ?? "") ?? -1
     targetTile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
     ```
   - **Focus & Keyboard Assert**:
     ```swift
     // 1. 스크럽 보존을 해제하고 직접 탭한 타임라인 인덱스로 포커스가 즉시 전이되었는지 검증
     XCTAssertEqual(activeTimelineTextInputIndex(app, timeout: 5), targetIndex, "Direct timeline tap did not override scrub preservation")
     // 2. 키보드 노출 유지 확인
     XCTAssertTrue(app.keyboards.firstMatch.exists, "Keyboard did not persist after direct timeline tap")
     // 3. 키보드 깜빡임 방지 검증
     XCTAssertEqual(keyboardHideCount(app), initialHideCount, "Keyboard should remain static during direct timeline tap focus transfer")
     ```

defer:
- 세로 모드(Portrait)에서는 키보드가 떴을 때 하단 타임라인의 `nonEditingVisibleTimelineSegmentTile`들이 화면 아래로 밀려나거나 키보드에 가려져 XCTest 상에서 `tap()` 호출 시 `Element Not Interactable` 에러가 발생할 가능성이 높습니다.
- 이 경우 `portraitKeyboardPosition` Picker 설정을 `.aboveTrackpad` 또는 `.bottom`으로 토글하는 전처리를 테스트 로직에 포함하거나, Layout metrics scale을 고려해 화면 가시영역 내부의 세그먼트 타일 좌표만을 safe-offset으로 산출하는 헬퍼의 보완이 병행되어야 합니다.

덱스 확인 포인트:
- `EditorCanvasView+TimelineContextFactory.swift`에서 `portraitKeyboardPosition`에 따라 dynamic bottom extension height(`portraitSpecialControlColumnBottomExtension`)가 타임라인 터치위젯의 레이아웃에 직접적인 간섭을 주므로, 시뮬레이터에서 UI 테스트 실행 시 실제 타임라인 클릭 영역의 Y축 좌표가 키보드 오버레이 영역 외부로 정상 노출되는지 덱스(Dex)의 확인이 필요합니다.
