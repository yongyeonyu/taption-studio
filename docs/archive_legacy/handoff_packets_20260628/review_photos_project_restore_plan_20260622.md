DEX_REVIEW_READY
역할: 한결
범위: recent project restore with Files subtitle plus Photos video planning
읽은 파일:
- [AISSProjectReader.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/AISSProjectReader.swift)
- [AISSProjectFieldMapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift)
- [AISSProjectEditableTrackLoader.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/AISSProjectEditableTrackLoader.swift)
- [ContentViewModel+ProjectImports.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift)
- [ContentViewModel+Autosave.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Autosave.swift)

결론:
파일 앱에서 자막을 열고 사진첩(Photos) 영상을 사용할 때, 최근 프로젝트 복원 과정에서 비디오 복구가 누락되어 엉뚱한 이전 세션이 되살아나는 버그의 원인을 밝혀냈습니다. `ph://` 스키마를 안전하게 파싱하여 Photos 라이브러리 파이프라인으로 넘겨주는 최소 패치 Seam과 검증 계획을 마련했습니다.

findings:

1. **원인 후보 (Photos Restoration Failure Causes)**:
   - **원인 A (Photos URL 파괴적 Resolution)**: `AISSProjectDocument.resolvedURL(for:)`는 경로에 `/`가 없으면 무조건 프로젝트 로컬 디렉토리 하위의 파일 경로로 resolve함. 이 결과, 비디오의 `primaryPath`가 Photos 식별자인 `ph://C44AF739-...`일 때 `file:///Users/u_mo_c/.../ph://C44AF739-...`라는 유효하지 않은 로컬 파일 URL을 생성하여 정보가 파괴됨.
   - **원인 B (로컬 파일 존재 체크에 의한 Photos 로드 기각)**: `ContentViewModel.loadAISSProject(from:)`는 `mapped.mediaAsset?.url` 이 존재할 때 `FileManager.default.fileExists(atPath:)`를 통과하는 경우에만 비디오를 로드함. Photos 식별자 URL은 이 체크를 통과하지 못하므로, 프로젝트 로딩 시 비디오 열기 루틴 자체가 통째로 무시되어 검은 화면/자막 껍데기만 남게 됨.
   - **원인 C (Autosave Fallback에 의한 오인 복원)**: 비디오 렌더가 차단되어 총 프레임이 `0`인 상태로 자막 프로젝트가 꼬여 로드되면, `restoreAutosaveLinkedSourceIfPossible`가 작동할 때 이전 프로젝트 혹은 정상적으로 비디오가 들어갔던 과거 임시 오토세이브 백업본이 우선적으로 복구/제안되어 덮어쓰여지는 Stale 복원 증상이 발현됨.

2. **안전한 최소 Patch Seam**:
   - **`AISSProjectReader.swift` (또는 `AISSProjectFieldMapping.swift`)**:
     - `resolvedURL(for:)` 메서드 최상단에 `ph://` 로 시작하는 Photos 식별자를 검출하여 안전하게 보존된 URL로 반환하는 Seam 배치:
       ```swift
       if trimmed.hasPrefix("ph://") {
           return URL(string: trimmed)
       }
       ```
   - **`ContentViewModel+ProjectImports.swift`**:
     - `loadAISSProject(from:)` 에서 미디어 에셋 로딩 분기 시, `mediaURL`의 scheme이 `"ph"`일 때 `handlePhotoLibraryVideoSelection(localIdentifier:)`를 비동기 호출하도록 분기 추가:
       ```swift
       if let mediaURL = mapped.mediaAsset?.url {
           if mediaURL.scheme == "ph" {
               let localID = mediaURL.absoluteString.replacingOccurrences(of: "ph://", with: "")
               Task {
                   await handlePhotoLibraryVideoSelection(localIdentifier: localID)
               }
           } else if FileManager.default.fileExists(atPath: mediaURL.path) {
               loadVideo(from: mediaURL)
           } else {
               applyProjectTimelineMetadata(mapped)
           }
       } else {
           applyProjectTimelineMetadata(mapped)
       }
       ```

3. **테스트 포인트 (Test Verification)**:
   - **`AISSProjectReaderTests`**:
     - 비디오 `primaryPath`가 `"ph://C44AF739-127D-572D-AD83-417C7E879045"`인 모의 JSON 프로젝트 데이터를 로드하여 `mappedFields().mediaAsset?.url` 이 `ph://C44AF739-127D-572D-AD83-417C7E879045` 로 올바르게 디코딩되어 매핑되는지 단언(Assert)하는 테스트 케이스 생성.
   - **`ContentViewModelTests+Import`**:
     - `loadAISSProject` 실행 시 Photos 식별자를 가진 에셋일 때 `handlePhotoLibraryVideoSelection`이 최종 호출 큐에 정상 도달하는지 Mocking 검증 수행.

defer:
- 파일 앱에서 자막을 불러올 때 사용자의 Sandbox 보안 권한(`startAccessingSecurityScopedResource`)이 비디오 복원 작업의 백그라운드 태스크 실행 중 풀리는 타이밍 이슈 검토.

덱스 확인 포인트:
- `PhotoLibraryVideoPlaybackPipeline.load(localIdentifier:)`는 Photos 권한 획득 여부에 따라 예외를 발생시키므로, 자동 복구 태스크 중 권한 거부 예외 발생 시 에러 알림 팝업이 무한 루프에 빠지지 않도록 에러 처리 분기 확인 필요.
