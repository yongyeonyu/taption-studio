DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: export / diagnostics / temp workspace regression audit
읽은 파일:
- [ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift)
- [ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift)
- [ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift)

결론:
자막 및 비디오 내보내기 렌더링 파이프라인과 디바이스 Diagnostics 로그 저장소의 임시 파일 정리(cleanup) 누락에 따른 **디스크 누수 회귀 위험 (Disk Leak Regression Risk)**을 진단하고, 이에 대한 소거 보완책(Draft code 수준)을 정립했습니다.

findings:
1. **자막 및 비디오 렌더링 임시 디렉토리 누수 (Export Folder Orphan Leak)**
   - **위험**: `SubtitleVideoExportRenderer.swift` (L230) 및 `BurnedSubtitleVideoExportRenderer.swift` 에서 `makeScopedDirectory`를 호출하여 세션별 임시 폴더를 생성하지만, (1) 렌더링 도중 유저가 취소(`Task.isCancelled`)하거나, (2) Exception 발생으로 `catch` 블록으로 탈출할 때 해당 폴더를 삭제하지 않아 디바이스 sandbox에 대용량 고아 폴더(orphan folders)가 계속 누적됩니다.
   - **대책 (Draft Code)**:
     ```swift
     // SubtitleVideoExportRenderer.swift L228 부근 수정안
     nonisolated static func renderSync(...) async throws -> URL {
         let tempDirectoryURL = try TaptionTemporaryWorkspace.makeScopedDirectory(...)
         var success = false
         defer {
             if !success {
                 try? FileManager.default.removeItem(at: tempDirectoryURL)
             }
         }
         
         // ... (렌더링 연산 처리) ...
         
         success = true // 정상 완료 시에만 cleanup skip (상위 caller에 URL 반환 목적)
         return outputURL
     }
     ```

2. **Diagnostics 로그 무제한 팽창에 의한 디스크 잠식 (Diagnostics Log Inflation)**
   - **위험**: `InteractionDiagnosticsLogger`에 의해 수집되는 `input.jsonl` 및 `latest.jsonl` 은 터치 위젯 드래그 제스처 궤적을 전부 로깅하므로, 기기가 켜져 조작이 장기화될수록 수십 MB 이상으로 급격히 비대해져 저용량 기기의 디스크 용량을 고갈시킵니다.
   - **대책**: App Store 릴리즈 빌드(`AppEnvironment.channel == .appStore`)에서는 `InteractionDiagnosticsLogger` 기동 자체를 원천 차단(Compile-out 또는 `TaptionApp` 초기화 가드 분기)하고, 베타 디버그 빌드에서도 10MB 초과 시 낡은 로그 라인을 순차 Truncate하는 롤링 라이터를 도입해야 합니다.

3. **테스트 내 임시 공간 삭제 Assert 누락 (Workspace Tests Gap)**
   - **위험**: `TaptionTemporaryWorkspaceTests.swift` 에서 `clear()` 동작 시 removedUsage가 반환되는 것만 검사하고, 실제 FileManager 상에서 루트 폴더 아래 잔재가 소거되었는지를 Assertion하지 않아 실질적인 클린업 기작 훼손(Regression)을 사전에 잡아내지 못합니다.
   - **대책**: `try TaptionTemporaryWorkspace.clear()` 호출 직후 `FileManager.default.fileExists(atPath:)` 가 `false` 임을 입증하는 Assert 단계를 단위 테스트 스위트에 강제 삽입해야 합니다.

defer:
- 렌더링 성공 완료 후 상위 caller가 반환받은 URL을 앨범이나 파일 스토리지로 복사/이동을 완전히 마친 다음, temp workspace를 background에서 periodic sweep(정기 자동 소거)하는 garbage collection 데몬 스레드 연동은 post-v1으로 보류(defer)합니다.

덱스 확인 포인트:
- **자동 청소 트리거 시점**: `ContentViewModel.swift` 가 씬 백그라운드 전이(`scenePhase == .background`) 또는 신규 프로젝트 로드 시점에 `TaptionTemporaryWorkspace.clear()` 를 정기적으로 강제 트리거하도록 앱 라이프사이클에 동기화할지 여부 결정 필요.
