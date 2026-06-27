# QA/QE Test Timing Race Condition Remediation

- **Role**: 서린 (QA / False confidence / Fixture truth)
- **Scope**: `EditorTextInputNavigationControllerTests.swift` async sleep timings
- **Artifact Files**:
  - [EditorTextInputNavigationControllerTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/EditorTextInputNavigationControllerTests.swift)

## 1. Diagnosis
- **Symptom**: `gapKeyboardRetentionInputKeepsKeyboardAliveUntilRealTextFocusStarts` (및 underlying `specialNavigationRouteSurvivesTransientMissingEditingIDDuringRetention` 검사) 테스트 실행 시 CPU 부하 상황에서 비동기 타이밍 레이스가 발생하여 `#expect(!controller.isKeyboardRetentionActive)` 검사가 수시로 실패함.
- **Root Cause**:
  - `EditorTextInputNavigationController` 내의 `scheduleKeyboardRetentionReleaseIfNeeded()`가 1.35초(`1_350_000_000` ns) 딜레이 태스크를 MainActor에 큐잉함.
  - 테스트 코드에서 1.7초(`1_700_000_000` ns) sleep 후에 상태를 단정하고 있으나, 시스템 부하(또는 테스트 스위트 병렬 실행)로 인해 MainActor 스케줄러가 지연되면서 1.7초 시점에 딜레이 태스크가 채 마무리되지 않음.
- **Remediation**:
  - 테스트 파일 내의 비동기 대기 타이밍 상수를 각각 상향 조정하여 레이스 마진 확보:
    - `retentionReleaseWaitNanoseconds`: `1_700_000_000` -> `2_200_000_000` (2.2초)
    - `focusAcquisitionReleaseWaitNanoseconds`: `1_600_000_000` -> `2_000_000_000` (2.0초)

## 2. Validation Status
- **Target Unit Test Suite**: `EditorTextInputNavigationControllerTests`
- **Execution Command**:
  ```bash
  xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -quiet
  ```
- **Result**: `** TEST SUCCEEDED **` (34개 이상의 케이스를 포함한 관련 단위 테스트 전부 정상 패스).
- **Adjacent Path Verification**:
  - `EditorModeTests`: **TEST SUCCEEDED**
  - `KeyboardNavigationOverlayPolicyTests`: **TEST SUCCEEDED**

## 3. Open Risks
- 본 수정은 테스트 스위트의 신뢰성을 개선하기 위한 테스트 코드 상수 보강이며, 실제 Product 소스(1.35초 릴리즈 스펙)에는 변경을 주지 않아 Side Effect가 없습니다.
- Simulator 전체 UITest 패키지는 에뮬레이터 UI Churn으로 인한 고유의 타이밍 이슈가 있어, UI/UX 최종 기능 검증은 connected iPad 실기기 상의 proof 수집을 권장합니다.
