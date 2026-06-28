DEX_REVIEW_READY
역할: 서린
범위: Export/logging Swift 6 warning cleanup review only
읽은 파일:
- [AutomationLogger.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/AutomationLogger.swift)
- [ExportStateModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/ExportStateModel.swift)
- [VideoFileMetadata.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/VideoFileMetadata.swift)
- [VideoPresentationState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/VideoPresentationState.swift)

결론:
`AutomationLogValue`, `ExportSessionRequest`, `VideoSourceTimecode` 세 타입은 모두 이미 `Sendable`을 완벽히 준수하는 값 타입(enum 및 struct)입니다. 타입 정의나 struct 자체 이니셜라이저/메서드 레벨에 `nonisolated` 키워드를 부여하는 것은 데이터 레이스 예방에 무의미하며 오히려 컴파일러의 격리 경고를 우회하기 위한 꼼수로 오동작 리스크를 감출 우려가 있습니다. 진정한 레이스 방지를 위해 상위 가변 레퍼런스(`var`) 호출 및 상태 격리를 재진단해야 합니다.

findings:
1. **값 타입(struct/enum) mutating 메서드의 nonisolated 모순 리스크**:
   - `ExportStateModel` 등에서 `nonisolated mutating func prepare(...)`와 같이 값 타입의 mutating 메서드에 `nonisolated`를 도배하는 구조가 발견되었습니다.
   - **리스크**: struct 자체는 액터 격리 개념이 없으나, 이를 소유하는 상위 클래스(예: `@MainActor`로 격리된 `ContentViewModel`)의 가변 필드(`varState`)로 존재할 때 문제가 됩니다. 이 mutating 메서드를 `@MainActor` 밖(예: background Task/Callback)에서 `nonisolated` 컨텍스트를 우회하여 강제 호출할 경우, 컴파일러가 감지하기 어려운 메모리 동시 접근 및 데이터 레이스가 발생합니다.
   - **안전한 Seam 제안**: struct의 mutating method에 `nonisolated`를 남발하지 말고, 상위 클래스의 actor-isolation(`@MainActor`)을 따르도록 유지하거나, 불변(Immutable) 복사본을 전달한 뒤 새 복사본을 반환받는 **Functional State Transition (Immutable Copy & Return)** 패턴으로 격리를 준수해야 안전합니다.
2. **AutomationLogValue & Logger의 Thread-Safety**:
   - `AutomationLogValue`는 단순 값 타입 `Sendable enum`으로 완벽히 스레드 세이프하며 `nonisolated` 관련 리스크가 전무합니다.
   - `AutomationLogger` 클래스는 `@unchecked Sendable`이지만 내부적으로 `NSLock`을 활용해 동기화를 명시적 보장하므로, `@MainActor` 컨텍스트 내에서 `nonisolated` 혹은 background 스레드를 통해 logging/appending을 호출하여도 완벽히 안전합니다.
3. **VideoSourceTimecode & VideoPresentationState Sendable 누락**:
   - `VideoSourceTimecode`는 `Sendable struct`로 안전하지만, 이를 인스턴스로 소유하고 있는 `VideoPresentationState` struct가 `Sendable` 프로토콜을 명시적으로 마크하고 있지 않습니다.
   - **리스크**: 백그라운드 I/O 스레드(Metadata Parsing)에서 파싱된 `VideoSourceTimecode`를 메인 스레드의 `VideoPresentationState`로 스레드 경계를 지나 복사해 전달할 때, 소유 구조체 자체의 `Sendable` 누락으로 인한 컴파일 경고가 유발될 수 있습니다.
   - **해결 Seam**: `VideoPresentationState`에 명시적으로 `Sendable`을 적어주어 컴파일러에 복사 안전성을 보증하는 것이 올바른 해결법입니다.

defer:
- `ContentViewModel` 및 외부 스레드 진입점에서 mutable struct들을 동시 수정하는 mutating 호출 흐름 전반에 대한 동기화 구조조정(Immutable transition 전환)은 release 01.00.08 이후의 concurrency cleanup 마일스톤으로 이관(defer).

덱스 확인 포인트:
- 컴파일러 경고를 피하고자 struct 이니셜라이저/메서드에 무작정 `nonisolated`를 주입하는 꼼수 대신, struct 자체의 mutating 격리성을 온전히 지키면서 상위 `@MainActor` 컨텍스트를 태우거나 `Sendable struct` 전파 모델로 경고를 잡는 가이드라인 정립이 필요해 보입니다. 이에 대한 의견을 검토 바랍니다.
