DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: export / diagnostics / temp workspace regression audit
읽은 파일:
- [ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift)
- [ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift)
- [ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift)

결론:
자막 및 비디오 내보내기 파이프라인에서 생성되는 개별 작업 임시 파일들과 앱 자동화 진단 로그의 저장 경로를 검토한 결과, **내보내기 실패/취소 수명주기 시 Scoped 임시 폴더 삭제 누락으로 인한 기가바이트(GB)급 디스크 누수 위험**이 감지되었습니다. 이에 대한 상태 아키텍처적 보강 방안을 수립했습니다.

findings:
1. **내보내기 렌더러(Export Renderer) 내 Scoped 임시 폴더의 정리 누락**
   - **현황**: `SubtitleVideoExportRenderer` 와 `BurnedSubtitleVideoExportRenderer` 는 `makeScopedDirectory`를 호출하여 개별 고유 ID를 부여받은 서브 디렉토리 내에 비디오 프레임과 자막 에셋을 무더기로 임시 적재합니다.
   - **누수 위험**: 렌더링이 성공적으로 종료된 시점에서는 최종 파일이 샌드박스의 Document 또는 앨범으로 복사되면서 cleanup이 처리되나, 렌더링 연산 도중 에러가 발생하여 실패(`catch` 블록)하거나 유저가 강제로 취소(`Task.isCancelled`)한 경로에서 이 scoped 디렉토리를 소거하는 `removeItem` 처리가 누락되어 있을 확률이 높습니다.
   - **대책**: 내보내기 시퀀스의 진입점에서 scoped 디렉토리를 획득한 직후 `defer { try? FileManager.default.removeItem(at: tempDirectoryURL) }` 블록을 안전하게 래핑하여, 성공/실패/취소 여부를 불문하고 무조건 찌꺼기 파일을 지워야 합니다.

2. **자동화/진단 로그(Automation Log) 단일 파일 누적 리스크**
   - **현황**: `Diagnostics/Automation/latest.jsonl` 및 `input.jsonl` 은 사용자가 설정 창에서 "임시 파일 정리"(`TaptionTemporaryWorkspace.clear()`)를 수동으로 누르기 전까지 디스크에 고정 보존됩니다.
   - **잠식 위험**: 실기기 장기 구동 또는 자동화 테스트 반복 시 로그 파일 용량이 무제한으로 증가하며 디스크를 잠식합니다.
   - **대책**: `AutomationLogger.swift` 에 파일 쓰기 시 최대 용량 제한(e.g., 10MB) 및 로그 로테이션(e.g., `.log`, `.log.1` 롤링 파일 2개 한정)을 적용하여, 수동 정리를 누르지 않더라도 최대 누적 용량이 고정 임계치 내로 클램핑되게 방어해야 합니다.

defer:
- `TaptionTemporaryWorkspace`에 저장 중인 잔여 용량이 디바이스의 사용 가능한 여유 용량(Free Disk Space)의 90%를 초과할 때 자동 정리 팝업 경고를 띄우는 가드 UI는, v1 샌드박스 안정성 검증 완료 전까지 로깅 알림으로 대체하고 보류(defer)합니다.

덱스 확인 포인트:
- **자동 청소 주기**: 앱이 새로 런칭될 때마다 `ContentViewModel.init` 내부에서 `TaptionTemporaryWorkspace.clear()`를 무조건 1회 백그라운드 호출하여, 이전 세션의 잔여 임시 에셋을 자가 청소(Auto-reclaiming)할 것인지 여부 결정 필요.
