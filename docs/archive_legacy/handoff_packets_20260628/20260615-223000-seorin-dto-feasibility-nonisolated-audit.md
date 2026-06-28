DEX_REVIEW_READY
역할: 서린
범위: report/result DTO actor-isolation cleanup (VoiceScriptAuthoringState, AVAssetExportSessionFeasibility, AVAssetWriterFeasibility)
읽은 파일:
- [VoiceScriptAuthoringState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/VoiceScriptAuthoringState.swift)
- [AVAssetExportSessionFeasibility.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/AVAssetExportSessionFeasibility.swift)
- [AVAssetWriterFeasibility.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/AVAssetWriterFeasibility.swift)

결론:
`VoiceScriptAuthoringState` 및 Feasibility 검증기(`AVAssetWriterFeasibility`) 주변에서 안전하게 `nonisolated` 표시가 가능한 순수 DTO/값 타입들과, 데이터 레이스 위험을 유발하는 과잉 적용(mutating state 우회) 경계를 감사하였습니다. 데이터 DTO와 무상태 static 비동기 헬퍼들은 `nonisolated` 적용이 스레드 안전하지만, 가변 상태를 가지는 핵심 UX State struct에 `nonisolated`를 과잉 적용하는 것은 격리 붕괴의 위험한 진입점이 됩니다.

findings:
1. **안전한 nonisolated 적용 지점 (순수 데이터 DTO)**:
   - `AVAssetWriterSubtitleCue` (12, 18라인)의 `nonisolated init` 및 `nonisolated func contains`는 순수 값 계산 기능만 수행하는 데이터 DTO입니다. 멤버 변수가 모두 불변(`let`) 및 `Sendable`이므로 어떠한 스레드/액터 경계에서도 nonisolated 호출이 100% 안전(Safe)합니다.
   - `AVAssetWriterFeasibilityReport` 등의 Report DTO 또한 단순 캡슐화 데이터 전달 구조체이므로 thread-safety 리스크가 없습니다.
2. **위험한 과잉 적용 지점 (VoiceScriptAuthoringState 등 mutating struct)**:
   - `VoiceScriptAuthoringState`는 `isActive`, `recordingSegmentID` 등 다수의 가변 속성(`var`)과 mutating 함수들로 가득 찬 **가변 상태 기계(Mutable State Machine)**입니다.
   - **리스크**: 만약 이 상태 관리 구조체의 mutating 메서드들을 컴파일 경고 우회용으로 `nonisolated` 우회 처리를 하거나, 백그라운드 오디오 버퍼 스레드에서 직접 mutating 호출(`markRecordingCompleted` 등)하게 두는 것은 심각한 가변 메모리 경합(Data Race)을 초래합니다.
   - **대책**: `VoiceScriptAuthoringState`를 뷰모델에 가변 변수로 들고 관리할 때는 반드시 상위 액터 격리(`@MainActor`) 하에서만 mutating 하도록 엄격하게 격리 보호해야 합니다.
3. **무상태 Static Feasibility 헬퍼의 nonisolated 적합성**:
   - `AVAssetWriterFeasibility.exportProof(...)` 등 static 비동기 함수들은 내부 가변 상태를 소유하지 않고 로컬 `AVAssetReader`/`AVAssetWriter` 생명주기만 제어합니다.
   - 이러한 static 비동기 헬퍼 메서드들을 `nonisolated`로 선언해 두는 것은 메인 스레드 차단(Blocking)을 예방하면서 비액터 격리 스레드에서 안전하게 디스크 I/O 및 인코딩 연산을 분산 수행시킬 수 있는 올바르고 권장되는 설계 방향입니다.

defer:
- `AVAssetWriter`의 파일 쓰기 및 `FileManager` Sandbox 접근 예외 처리를 비동기 FileCoordinator 래퍼로 안전하게 감싸 격리하는 개선 작업은 release 01.00.08 이후의 Sandbox 정비 마일스톤으로 이관(defer).

덱스 확인 포인트:
- `ContentViewModel+VoiceInput.swift`에서 백그라운드 오디오 캡처 콜백이 완료되어 `VoiceScriptAuthoringState`를 업데이트하는 시점에, 반드시 `@MainActor` 컨텍스트로 복귀(await/dispatch)한 뒤 가변 상태를 갱신하고 있는지 오너 관점의 감사가 요구됩니다.
