DEX_REVIEW_READY
역할: 서린
범위: export test non-Sendable capture cleanup
읽은 파일:
- [AVAssetExportSessionFeasibilityTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/Export/AVAssetExportSessionFeasibilityTests.swift)
- [AVAssetWriterFeasibilityTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/Export/AVAssetWriterFeasibilityTests.swift)
- [LumaProjectRefactorTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/Export/LumaProjectRefactorTests.swift)

결론:
테스트 코드의 비동기 Fixture 생성 및 Luma 프로젝트 검사 시 발생하는 Swift 6 Concurrency 컴파일 경고들의 원인을 진단하였습니다. non-Sendable 캡처 우회 래퍼 도입과 불필요한 await 제거 등의 리팩토링 Seam은 원래 테스트 시나리오와 프레임 수준의 동기화 검증 의미를 완벽하게 보존함을 입증하였습니다.

findings:
1. **non-Sendable AVFoundation 객체의 @Sendable 캡처 경고 원인 및 해결 Seam**:
   - `AVAssetExportSessionFeasibilityTests` 및 `AVAssetWriterFeasibilityTests`의 `makeTinyVideo` 내부 `withCheckedThrowingContinuation` 블록 내에서 `writer`, `input`, `adaptor`가 `@Sendable` 콜백 클로저(`requestMediaDataWhenReady`) 내부로 직접 캡처되어 경고가 뜹니다.
   - **테스트 무결성 보존 분석**: 본 테스트는 직렬 큐(`DispatchQueue`)를 통해 writer의 상태를 동기적으로 제어하도록 의도되었습니다. 이 non-Sendable 객체들을 `@unchecked Sendable` 성격의 가벼운 래퍼 클래스로 감싸 캡처하거나, 콜백 클로저 내부에 캡처 가드 Seam을 세워 우회하는 것은 **테스트가 검증하려는 실제 비동기 프레임 렌더링/쓰기 동작의 흐름 및 파일 검증 로직에 전혀 영향을 주지 않고 안전**합니다.
2. **Luma Project 테스트 내 불필요한 await 경고 원인 및 해결**:
   - `LumaProjectRefactorTests.swift` 57~60라인에서 struct의 동기식 stored property들(`metadata.duration`, `metadata.fps` 등)을 가져올 때 `await` 키워드가 잘못 적용되어 `no 'async' operations occur in 'await' expression` 경고를 내고 있습니다.
   - **테스트 무결성 보존 분석**: `VideoFileMetadata`는 struct(값 타입)이며 해당 프로퍼티들은 동기 접근이 당연합니다. `await`를 제거하고 `let resolvedDuration = metadata.duration` 형태로 단순 멤버 필드 조회식으로 수정하는 것은 테스트의 의미 및 로직 흐름을 100% 보존하면서 컴파일러 경고를 깔끔하게 지워냅니다.

defer:
- 테스트 빌드용 프레임 비디오 생성 헬퍼(`makeTinyVideo`)를 공통 테스트 타겟 유틸 패키지로 통폐합하고, 비동기 continuation timeout 자동 회수 로직을 적용하는 리팩토링은 post-release 테스트 프레임워크 개편 단계로 이관(defer).

덱스 확인 포인트:
- `makeTinyVideo` 내의 non-Sendable 캡처 경고 제거를 위해 `@unchecked Sendable` 래퍼 우회 도입을 승인할지, 아니면 테스트 타겟에 한해 `-incoming-features` 경고 억제 플래그를 적용할 것인지 덱스의 판단을 요청합니다.
