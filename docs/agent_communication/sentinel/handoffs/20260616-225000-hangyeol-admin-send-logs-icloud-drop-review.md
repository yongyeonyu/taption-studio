DEX_REVIEW_READY
역할: 한결 (Architecture & State Ownership)
범위: Admin Mode Send Logs iCloud automatic drop design review
읽은 파일:
- [TaptionDiagnosticsLogPackage.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/TaptionDiagnosticsLogPackage.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [EditorCanvasView+Popups.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Popups.swift)
- [DiagnosticsLogShareSheet.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/DiagnosticsLogShareSheet.swift)
- [AppUIStrings.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/AppUIStrings.swift)
- [project.pbxproj](file:///Users/u_mo_c/Documents/taption/ios/taption.xcodeproj/project.pbxproj)

결론:
- 현재 프로젝트에는 iCloud Drive(Ubiquity Container) 연동을 위한 어떠한 Entitlements도 설정되어 있지 않으므로, Xcode 및 Apple Developer Portal의 수동 작업이 필수적이다.
- 네트워크 단절, iCloud 계정 미연동, 혹은 권한 오류로 인해 iCloud 컨테이너를 사용할 수 없는 경우를 대비한 공유 시트(Share Sheet) 기반의 Fallback UX 파이프라인 설계가 반드시 수반되어야 오동작을 막을 수 있다.

findings:
1. **Entitlement & Provisioning Profile 리스크**:
   - `taption.xcodeproj/project.pbxproj` 에 `com.apple.developer.icloud-container-identifiers` 및 `com.apple.developer.icloud-services` capability가 존재하지 않는다.
   - 이를 활성화하려면 Apple Developer Console에서 App ID(`com.taption.app`)에 `iCloud Documents` 권한을 켜고, 해당 capability가 반영된 Provisioning Profile을 새로 다운로드하여 Xcode 프로젝트 설정에 연결(`.entitlements` 생성 및 빌드 세팅 반영)해야만 빌드가 가능하다. 이 과정은 덱스 및 잼민이가 빌드 환경에서 수동으로 제어할 수 없는 핵심 리스크 요인이다.
2. **Info.plist Ubiquity Container 설정 리스크**:
   - iOS의 '파일(Files)' 앱에 Taption 앱의 전용 iCloud 폴더가 노출되도록 하려면, `Info.plist`에 `NSUbiquitousContainers` 사전을 정의하여 Container Name("Taption") 및 지원 문서 포맷(`public.item`)을 명시해야 한다.
3. **런타임 Ubiquity API nil 반환 오동작**:
   - `FileManager.default.url(forUbiquityContainerIdentifier: nil)` 호출 시, 사용자가 iCloud Drive를 비활성화했거나 네트워크 연결이 없다면 `nil`이 반환된다. 이 시나리오에 대비한 예외 처리가 필수적이다.

defer:
- Apple Developer Account의 Capability(iCloud Documents) 활성화 및 Provisioning Profile 업데이트 작업은 local build 성공의 선결 과제이므로, 구현 이전에 덱스(또는 계정 소유자)가 먼저 계정 포털에서 선행 조치해야 한다.

덱스 확인 포인트:
- **iCloud 불가 시 Fallback UX 시나리오**: Ubiquity Container URL을 획득하지 못하는 경우, Alert 표시 후 즉시 기존의 `UIActivityViewController`(공유 시트)를 띄워 사용자가 AirDrop이나 메일 등으로 전송할 수 있는 대체 경로를 노출시킨다.
- **저장 위치 및 용량**: 로그 데이터가 누적되는 경우를 대비해 `TaptionLogs` 폴더 하위에 로그를 순환 생성(예: 3개 초과 시 오래된 로그 삭제)하는 메커니즘을 적용할 것인지 사전 합의가 필요하다.
