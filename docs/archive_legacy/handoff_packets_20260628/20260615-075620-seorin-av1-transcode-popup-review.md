DEX_REVIEW_READY
역할: 서린
범위: AV1 transcode popup visibility
읽은 파일:
- ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift
- ios/Taption/UI/Release/EditorCanvasView+Popups.swift
결론:
- AV1 트랜스코딩 팝업(`isAV1TranscodingInProgress`)이 화면에 노출되지 않거나 갱신이 씹히는 현상은 `ContentViewModel` 클래스가 `@MainActor`로 격리(isolate)되어 있지 않으며, 비동기 `Task` 내부의 상태 변수 업데이트가 메인 스레드가 아닌 백그라운드 스레드에서 이루어져 발생합니다.

findings:
1. **백그라운드 스레드 상태 뮤테이션**:
   - 파일: [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
   - 소유 함수: `confirmAV1Transcoding()`
   - 라인 50: `Task { ... }`은 `@MainActor` 비보장 컨텍스트에서 실행되므로 협력 스레드 풀(Background)에서 작동합니다.
   - 트랜스코드 세션 캐싱 및 종료 상태인 `self.isAV1TranscodingInProgress = false` (line 86, 97) 및 `self.activeAV1TranscodeSession = nil` 등이 백그라운드 스레드에서 직접 쓰입니다.
   - 이로 인해 `@Published` 프로퍼티의 바인딩 노출이 스레드 경계를 넘어 어긋나며, SwiftUI 뷰가 갱신 이벤트를 놓치거나 경합이 발생합니다.
2. **비 대칭적인 MainActor 전송**:
   - 진행률 업데이트인 `av1TranscodingProgress`는 `MainActor.run`으로 감싸져 있지만(line 69), 진입 시점 및 최종 완료 상태 할당부는 백그라운드 환경에 방치되어 있습니다.

defer:
- `ContentViewModel` 전체 또는 `ContentViewModel+AV1Transcoding.swift` 내부 비동기 헬퍼들에 `@MainActor` 격리를 추가하는 수정안 제안.

덱스 확인 포인트:
- `Task { @MainActor in ... }` 또는 `confirmAV1Transcoding()` 선언에 `@MainActor` 데코레이터를 지정하여 모든 상태 쓰기 연산이 메인 스레드에 강제 스케줄링되도록 설계해야 합니다.
