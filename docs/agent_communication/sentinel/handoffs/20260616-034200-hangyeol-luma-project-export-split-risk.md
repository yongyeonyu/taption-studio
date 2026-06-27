# Handoff Report — LumaProjectExport split risk

DEX_REVIEW_READY

역할: 한결
범위: LumaProjectExport split risk
읽은 파일: [LumaProjectExport.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/LumaProjectExport.swift)
결론: `StoreZipCreator` 등의 스트리밍 지퍼 유틸리티와 Luma 프로젝트 JSON/XML 메타데이터 오케스트레이션 코드를 분리할 때 메모리 수명, 베타/릴리즈 코드 경계 혼선, 예외 발생 시 임시 파일 정리 누수 및 ZIP 포맷 바이트 무결성 테스트 커버리지 관점에서 위험이 존재합니다. 지퍼 유틸리티는 공용 Utilities 영역으로 완전히 이동하여 모듈 의존성을 정리해야 합니다.

findings:
- **Memory Lifecycle & Streaming Buffer Release**:
  - `StoreZipCreator`는 대용량 미디어를 통째로 메모리에 로드하지 않기 위해 1MB chunk 단위의 디스크 스트리밍을 채택하고 있으며, `FileHandle`의 lifecycle 관리에 의존합니다.
  - 지퍼가 오케스트레이터로부터 분리되는 과정에서, 지핑 중 예외 발생 시 `FileHandle`이 즉시 `close()`되지 않고 lock/open 상태로 방치되어 파일 디스크립터가 고갈되거나, JSON 직렬화에 사용된 대용량 임시 `Data` 인스턴스들의 ARC 참조 해제가 지연되는 메모리 라이프사이클 누수 위험이 있습니다.
- **Beta/Release Dependency Boundary**:
  - `LumaProjectExport.swift`는 현재 `Beta/Export/` 폴더에 있어 실험적인 기능으로 간주되고 있습니다.
  - 그러나 범용 ZIP 패키징 유틸리티인 `StoreZipCreator`는 향후 다른 릴리즈 빌드의 프로젝트 패키징 기능에서도 재사용 가능한 성격을 지닙니다.
  - 분리 시 모듈 아키텍처를 정리하지 않고 릴리즈 코드에서 베타 폴더 아래의 코드를 직접 참조하게 된다면 아키텍처 오염(dependency pollution)이 발생하므로, 지퍼 모듈은 `Core/Utilities`로 승격하고 `LumaProjectExport`와 경계를 구분해야 합니다.
- **Temp-File Cleanup Responsibility**:
  - ZIP 생성 도중 XML 빌딩, cues 파싱, 혹은 JSON 직렬화 실패 등 오케스트레이션 단계에서 중도 `throw`가 발생할 경우, `makeTemporaryExportDirectory()`로 생성한 UUID 기반 임시 폴더 자체를 GC/clean-up하는 책임이 양측 모듈 간에 누락되어 `/tmp` 스토리지 누수를 야기할 리스크가 큽니다.
- **Test Coverage & Byte Integrity**:
  - ZIP 포맷은 리틀엔디안 바이트 정렬, CRC32 검증, 센트럴 디렉토리 EOCD 포맷의 무결성을 요구합니다.
  - 분리 시 독립적인 `StoreZipCreator`의 단위 테스트(0바이트, 특수문자 경로, 대용량 스트리밍)가 추가되지 않으면, 추후 오케스트레이션 수정 과정에서 미세한 바이트 꼬임에 의한 ZIP 깨짐(corruption) 현상을 감지하기 어렵습니다.

defer:
- 소스코드 수정이나 아키텍처 파일 이동 없이 정적 감사 상태로 dirty worktree를 보존함.

덱스 확인 포인트:
- `StoreZipCreator`를 분리하여 `Core/Utilities` 같은 릴리즈 수준의 폴더로 보낼 때, 기존 LumaFusion 패키지 내보내기 테스트 코드가 지퍼 모듈에 대해 직접 단위 테스트를 수행하도록 검증 타겟을 강화해야 합니다.
- 지퍼 및 오케스트레이터의 `do-catch` 블록에서 발생할 수 있는 모든 에러 throw 경로 상에 UUID 임시 폴더 클린업 로직이 강제되도록 소유권 계약을 명확히 해야 합니다.
