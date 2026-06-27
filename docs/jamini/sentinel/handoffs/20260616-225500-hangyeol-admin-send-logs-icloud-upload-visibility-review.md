DEX_REVIEW_READY
역할: 한결 (Architecture & State Ownership)
범위: Admin settings Send Logs iCloud setUbiquitous upload visibility design review
읽은 파일:
- [TaptionDiagnosticsLogPackage.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/TaptionDiagnosticsLogPackage.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [EditorCanvasView+Popups.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Popups.swift)
- [DiagnosticsLogShareSheet.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/DiagnosticsLogShareSheet.swift)

결론:
- `setUbiquitous` 호출 및 `NSMetadataQuery` 기반 상태 모니터링은 메인 스레드 블로킹 방지와 백그라운드 리소스 누수 관리를 철저히 해야 안정적인 UX를 담보할 수 있다.
- 상태 진행 표시 기능(UI Visibility)이 추가되더라도, 네트워크 단절 및 iCloud 공간 부족 등의 실패 시나리오를 고려한 명시적인 상태 구분 피드백 설계가 필수적이다.

findings:
1. **setUbiquitous API 호출 리스크**:
   - `FileManager.setUbiquitous(_:itemAt:destinationURL:)`는 동기식 파일 이동(Move) API이다. 만약 iCloud 데몬과의 연동 과정에서 지연이 생기면 메인 스레드가 블로킹되어 UI가 굳을 위험이 있다. 반드시 background Task나 DispatchQueue에서 비동기로 실행해야 한다.
   - 이 API는 복사(Copy)가 아닌 **이동(Move)**으로 동작하므로, 임시 공간에 패키징된 원본 로그 파일이 제거되는 부작용을 유의해야 한다.
2. **NSMetadataQuery 모니터링 누수 리스크**:
   - `uploading`, `uploaded`, `failed` 상태를 실시간 감지하려면 `NSMetadataQuery`를 기동하고 `NSMetadataQueryDidUpdateNotification` 등을 감시해야 한다.
   - `NSMetadataQuery`는 무거운 시스템 자원 쿼리이므로, 업로드가 최종 상태에 도달했거나 사용자가 Settings View를 나가는(`onDisappear`) 시점에는 반드시 `query.stop()`을 명시적으로 호출해 메모리 및 CPU 자원 낭비를 막아야 한다.
3. **UX & State 피드백 오인 가능성**:
   - 네트워크 연결이 끊어졌거나 iCloud 용량이 꽉 찬 경우, 업로드는 무한 대기 상태(`waiting`)에 머무르게 된다.
   - UI에 단순히 "Uploading..."으로만 표기하면 오작동으로 오인될 수 있으므로, `NSMetadataItemIsUploadingKey`와 `percentUploaded`를 모니터링하되 30초 내에 진척이 없다면 "iCloud Waiting / Failed" 상태로 전환하고, Airdrop/Share Sheet 수동 저장 Fallback 버튼을 노출해 주어야 한다.

defer:
- iCloud capability provisioning이 로컬 기기 빌드 프로필에 올바르게 연동되어 있어야만 `setUbiquitous` 동작의 정상 테스트 및 QA 검증이 가능하다.

DEX 확인 포인트:
- **ViewModel 단일 쿼리 관리**: Settings Row View가 스크롤되거나 재생성될 때 중복 쿼리가 돌지 않도록, `NSMetadataQuery`는 `ContentViewModel` 내부에서 단일 인스턴스로 생명주기를 관리하고 UI는 `@Published var icloudUploadStatus: UploadStatus` 형태를 단방향 바인딩하도록 설계할 것을 제안한다.
