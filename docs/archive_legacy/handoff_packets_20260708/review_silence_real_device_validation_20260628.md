DEX_REVIEW_READY
역할: 서린
범위: silence segment add/edit/delete real-device validation coverage
읽은 파일:
- `/Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift`

결론:
silence segment 추가/편집/삭제의 실기기 검증 시나리오에 필요한 기존 메소드 식별 및 검증 로직, 최소 로깅 필드와 false-confidence 리스크 요인을 진단 완료했습니다.

findings:
1) **Normal Silence -> Add -> Edit Text Methods**:
   - Silence Gap 탐색: `timelineSubtitles.first { $0.isGap && ... }`
   - 자막 추가: `addSubtitleFromSilenceSegment(gapSegment)` (추가 시 `selectedSubtitleID`가 생성된 ID로 변경됨)
   - 텍스트 수정: `updateSubtitleText(for: createdID, to: "test입니다")`
   - 세그먼트 조회: `subtitle(for: ID)`
   - 프레임 범위 획득: `FrameClockSync.segmentFrameRange(for: segment, fps: fps)`

2) **Edit-Mode Silence Row Add Verification**:
   - 동작 흐름:
     1. `selectSubtitle(editorRowAddGap.id)`를 호출하여 Gap 세그먼트를 선택 상태로 설정.
     2. `addSubtitleFromSilenceSegment(editorRowAddGap)`을 호출하여 자막 추가.
   - 검증 포인트:
     - `selectedSubtitleID`가 생성된 ID와 일치하며 `isGap == false` 인지 확인.
     - 추가된 자막의 기본 텍스트가 `AppUIStrings.newSubtitleText`인지 확인.
     - 전체 자막 수(`subtitles.count`)가 1 증가했는지 확인.
     - 생성된 자막의 시작/종료 프레임 범위가 기존 Gap 범위와 정확히 일치하는지 확인.

3) **Edit-Mode Silence Row Delete Verification**:
   - 동작 흐름:
     1. `selectSubtitle(editorRowDeleteGap.id)` 호출 후 `deleteSilenceSegment(editorRowDeleteGap)` 실행.
   - 검증 포인트:
     - 타임라인 내 Gap 세그먼트가 완전히 소멸했는지 확인 (`timelineSubtitles.filter(\.isGap).isEmpty`).
     - 인접한 좌우 자막 세그먼트가 중간 지점(ex: 2.0초)으로 완벽하게 연장되어 닿았는지 확인 (`leftRange.upperBound == targetFrame && rightRange.lowerBound == targetFrame`).
     - 삭제 완료 후 `selectedSubtitleID`가 `nil`로 초기화(해제)되었는지 확인.

4) **Minimal Logging Fields for UI Debugging**:
   - `surface`: 발생 영역 (`normal_timeline_silence_plus_to_subtitle_editor` 또는 `subtitle_editor_silence_row`)
   - `action`: 행위 (`add_then_edit_text`, `add`, `delete`)
   - `created_segment_id` / `deleted_segment_id`: 대상 ID
   - `count_before_add` / `count_after_add` / `remaining_gap_count`: 자막 개수 변화량
   - `text_matches_expected` / `created_text_length`: 텍스트 정상 변경 여부
   - `start_frame` / `end_frame` / `left_end_frame` / `right_start_frame`: 경계 프레임 메트릭
   - `selected_subtitle_cleared`: 선택 및 포커스 해제 플래그

5) **False-Confidence Risks & Tests to Run**:
   - **Undo/Redo 시점의 Text Focus & Keyboard Dismiss 꼬임**:
     - Silence 행 추가/삭제 후 연속으로 `undoSubtitleEdit()`, `redoSubtitleEdit()`를 수행했을 때, 텍스트 포커스 바인딩이 엉뚱한 세그먼트로 이동하거나 UI 키보드 리프트 상태가 깨지는 오동작이 없는지 실기기 터치로 검증해야 합니다.
   - **Diarization/Speaker ID Fallback Layout**:
     - Silence에서 새로 생성된 자막은 `source == nil` 및 `speaker == nil` 상태가 됩니다. 이때 아바타 아이콘이나 화자 영역이 깨지지 않고 fallback layout으로 렌더링되는지 확인 필요.
   - **경계 프레임 겹침 오차(1-Frame Overlap)**:
     - 삭제(`deleteSilenceSegment`) 시 좌우 연장에 따른 프레임 변환 연산에서 반올림 오차로 인해 좌측 자막의 `upperBound`가 우측 자막의 `lowerBound`를 침범하여 1프레임 겹침이나 미세한 렌더러 지터가 발생하는지 Unit Test 수준에서 0.1초 미만 간격으로 바운더리 체크 필요.

defer:
- 없음

덱스 확인 포인트:
- `deleteSilenceSegment` 시 인접 세그먼트가 없을 때(영상 최전방/최후방의 갭 등)의 안전 가드 작동 여부.
