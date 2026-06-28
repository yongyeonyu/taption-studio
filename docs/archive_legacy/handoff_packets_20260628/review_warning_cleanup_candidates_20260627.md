DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: test gap / warning cleanup candidate review
읽은 파일:
- [docs/planning_queue/lesson_n_learned.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/lesson_n_learned.md)
- [ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift)
- [ios/Taption/Core/Release/Media/VideoFileMetadata.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/VideoFileMetadata.swift)

결론:
현재 빌드 경고(Warning) 로그 분석 및 XCTest 커버리지 격차(Test Gap)를 바탕으로, Taption의 릴리즈 빌드 퀄리티를 최상으로 올릴 수 있는 **3대 follow-up 개선 숙제**를 우선순위 순서대로 도출했습니다.

findings:
1. **[우선순위 1 - P0] Swift 6 Concurrency (Sendability) 컴파일 경고 정비**
   - **현황**: `NativeAV1PlayerState` 제어 상태 및 `AVAssetWriterFeasibility` 의 비동기 샘플 버퍼 캡처 클로저 상에서 `@Sendable` 정합성이 맞지 않아 Swift 6 concurrency warning이 다수 누적되어 있습니다.
   - **해결 방안**: non-sendable 임시 데이터 구조체들을 `@unchecked Sendable` 격리 context 클래스로 패키징하고, `NSLock` 상호 배제 잠금을 명시하여 컴파일러 Concurrency 경고를 원천 소거합니다.

2. **[우선순위 2 - P1] AVFoundation Deprecated 동기 API 경고 소거**
   - **현황**: `VideoFileMetadata.swift` 내 일부 레거시 분기에서 `AVMetadataItem` 의 동기 프로퍼티(`value`, `stringValue`, `dateValue`)에 직접 접근하여 deprecated warning이 유발됩니다.
   - **해결 방안**: 메타데이터 추출부를 iOS 18 권장형태인 `load(.value)` 및 `load(.commonKey)` 비동기 프로퍼티 파이프라인으로 전면 개편하여 Xcode 빌드 로그를 클린업합니다.

3. **[우선순위 3 - P2] `TaptionTemporaryWorkspaceTests` 의 Cascading 삭제 테스트 격차 해소**
   - **현황**: `TaptionTemporaryWorkspaceTests` 단위 테스트는 디렉토리 생성(`ensureDirectory`) 여부만 단순 Assert하고 있어, 실제 파일 삭제(`clear()`)가 물리 디스크 레벨에서 정상 소거를 일으키는지 검증하지 못하는 Test Gap이 있습니다.
   - **해결 방안**: Mock 비디오/음성 임시파일 5개를 임의 생성한 뒤 `TaptionTemporaryWorkspace.clear()`를 명시적 기동하여, 반환된 `TaptionTemporaryWorkspaceUsage` 및 clear 후의 `usage()` 결과값이 정확히 `byteCount == 0`, `fileCount == 0` 임을 확인하는 검증 Assert 문구를 테스트 케이스에 보강합니다.

adopt_hold_suggestions:
- **Adopt (즉시 채택)**:
  - 우선순위 1, 2인 Concurrency 및 Deprecated API 경고 소거 작업을 immediate cleanup hotfix 배치에 등록하여 컴파일러 Warning을 제로화하는 것을 추천합니다.
- **Hold (보류)**:
  - SwiftVLC libVLC의 dynamic C-pointer casting 관련 low-level 컴파일러 warning을 `@preconcurrency`로 감싸 강제 억제하는 작업은, VLC 라이브러리 바이너리 업데이트 시점까지 hold 처리합니다.

덱스 확인 포인트:
- **Concurrency 경고 허용 기준**: Swift 6 Strict Concurrency Check 모드를 빌드 타겟 설정에서 `Minimal`로 낮춰 경고를 우회할 것인지, 혹은 `Complete` 모드를 엄격히 켜두고 경고를 100% 대응 소거할 것인지 컴파일러 수준 정책 결정 필요.
