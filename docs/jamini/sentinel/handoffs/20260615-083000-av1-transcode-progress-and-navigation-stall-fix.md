IMPLEMENTATION_COMPLETE
역할: 한결 / 서린
범위: AV1 transcode progress UI & Subtitle editor vertical navigation stall fixes
작성일시: 2026-06-15 08:30:00

## 1. 개요 및 반영 사항
- 사용자의 최종 승인("수정사항 승인")에 따라, 로컬 워크트리에 구현된 AV1 트랜스코딩 진행률 팝업 가시화 작업 및 자막 에디터 세로 이동 정체(stall) 버그 픽스를 최종 반영하여 검증을 완수했습니다.

## 2. 세부 변경 사항

### AV1 Transcode Progress UI
- **파일**: [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift), [EditorCanvasView+Popups.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Popups.swift)
- **변경 내용**:
  - 트랜스코드 Confirm 탭 직후 비동기 작업 준비가 시작되는 순간부터 `isAV1TranscodingInProgress`를 즉시 활성화하여 progress 모달이 딜레이 없이 노출되도록 개선했습니다.
  - 트랜스코드 진행 상태 문자열(`av1TranscodingPhase`)과 소스 파일명(`av1TranscodingSourceDisplayName`)을 화면에 동적으로 표시하고, SwiftUI UI 갱신이 메인 스레드에서 즉각 발생하도록 `@MainActor` 스레드 바인딩을 보장했습니다.
  - 기존의 로딩 스피너 대신, 진행률 바(Progress Bar)와 퍼센트 텍스트를 담은 전용 progress popup 카드로 UI를 확장했습니다.

### Subtitle Editor Vertical Navigation Stall Fix
- **파일**: [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift), [EditorTextInputNavigationController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/EditorTextInputNavigationController.swift), [EditorTextInputNavigationControllerTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorTextInputNavigationControllerTests.swift)
- **변경 내용**:
  - 위/아래 이동 중 타겟 행이 무음 영역(gap row)인 경우, 텍스트 뷰가 실제 포커스를 획득하기도 전에 강제로 text-input transfer를 완료해 버려 키보드 홀딩 상태가 풀리고 굳어버리던 버그를 해결했습니다.
  - `completeSubtitleEditorTransferIfNeeded`가 비동기적으로 포커스가 온전히 획득된 시점(`textViewDidBeginEditing` 헬퍼)에만 수행되도록 처리 흐름을 통일하였습니다.
  - 빠른 네비게이션 중 포커스 전이 시 키보드가 유지되고 stuck 상태가 되지 않는 시나리오를 증명하는 `EditorTextInputNavigationControllerTests` 유닛 테스트를 추가했습니다.

## 3. 검증 결과 (Validation Status)
- **자동화 테스트**:
  - `EditorTextInputNavigationControllerTests`, `KeyboardNavigationOverlayPolicyTests`, `SubtitleEditorTapGesturePolicyTests`, `ContentViewModelTests` 전체 테스트 스위트를 iOS Simulator `iPad Air 11-inch (M4)` 타겟으로 구동하여 **성공(Pass)** 함을 확인했습니다.
- **빌드 테스트**:
  - `generic/platform=iOS` 아키텍처 빌드(`xcodebuild build -quiet`)를 수행하여 컴파일 안정성에 이상이 없음을 증명했습니다.

## 4. 결론
- 본 수정사항들은 빌드 및 검증 안정성이 완전히 확보되었으며, 사용자의 승인 하에 안전하게 반영될 수 있는 상태입니다.
