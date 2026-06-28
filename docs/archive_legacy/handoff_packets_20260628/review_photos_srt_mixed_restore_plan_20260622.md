DEX_REVIEW_READY
역할: 한결
범위: recent project mixed Files SRT plus Photos video restore
읽은 파일:
- RecentProjectStore.swift (file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/RecentProjectStore.swift)
- ContentViewModel+Autosave.swift (file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Autosave.swift)
- ContentViewModel+ProjectImports.swift (file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift)
- AISSProjectReader.swift (file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/AISSProjectReader.swift)
- AISSProjectFieldMapping.swift (file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/AISSProjectFieldMapping.swift)
- SubtitleAutosaveBackupStore.swift (file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/SubtitleAutosaveBackupStore.swift)

결론:
파일 자막(SRT)과 사진첩(Photos) 영상을 혼합해 수정한 세션이 오토세이브 복원 시 엉뚱한 이전 영상으로 대체 복원되는 버그의 근본 원인을 확인했습니다. 기존 디스크립터 포맷을 온전히 재사용하면서, 복원 선후 관계를 재조정하여 자막의 짝 파일 자동 매핑 간섭을 차단하는 고신뢰성 수정 계획을 수립했습니다.

findings:

1. **원인 분석 (Photos Video Lost & Stale Restoration Root Cause)**:
   - `restoreAutosaveLinkedSourceIfPossible` 함수가 실행될 때, 자막 파일 복원인 `loadSrt(from:...)`를 비디오 복원 이전에 먼저 실행함.
   - `loadSrt` 내부 파이프라인(`PairedFileResolver` 등)은 자막 파일이 보관된 디렉토리에 있는 미디어 파일을 짝꿍 비디오로 자동 감지하여 `selectedVideoURL` 로드를 완료해 버림.
   - 자막 로드 완료 후 비디오 복원 가드절인 `if selectedVideoURL == nil && selectedPhotoLibraryVideoIdentifier == nil` 에 도달했을 때, 이미 `selectedVideoURL`이 이전 영상 경로로 채워져 있어 거짓이 됨. 이로 인해 메타데이터에 엄연히 기록되어 있던 Photos `photoLibraryVideoIdentifier` 복원 비동기 분기가 통째로 무시되고 유실됨.

2. **기존 Autosave Descriptor 재사용 가능성**:
   - **재사용 가능 (YES)**: `SubtitleAutosaveBackupMetadata` 구조체에 이미 `photoLibraryVideoIdentifier` 정보가 정상적으로 보존 및 로드되고 있음. 디스크립터 구조의 변경이나 마이그레이션 오버헤드 없이, 복원 동작의 정렬 시퀀스 제어만으로 근본 해결이 가능함.

3. **안전한 최소 Patch Seam**:
   - **`ContentViewModel+Autosave.swift` (비디오 선점 복원 Seam)**:
     - 자막 로더에 의한 엉뚱한 로컬 비디오 자동 페어링이 개입해 상태를 오염시키기 전에, 비디오 복원(Photos 식별자 검출 및 로드) 단계를 자막 복원보다 최우선 순위로 끌어올림.
     - Seam 예제:
       ```swift
       func restoreAutosaveLinkedSourceIfPossible(from metadata: SubtitleAutosaveBackupMetadata) -> Bool {
           var restoredEditableSource = false

           // 1. 비디오 복원 우선 처리로 짝꿍 자막 로더의 자동 매핑 간섭 선점 방어
           if selectedVideoURL == nil && selectedPhotoLibraryVideoIdentifier == nil {
               if let photoLibraryVideoIdentifier = metadata.photoLibraryVideoIdentifier {
                   selectedPhotoLibraryVideoIdentifier = photoLibraryVideoIdentifier
                   Task {
                       await handlePhotoLibraryVideoSelection(localIdentifier: photoLibraryVideoIdentifier)
                   }
               } else if let videoPath = metadata.videoPath {
                   let videoURL = URL(fileURLWithPath: videoPath)
                   if FileManager.default.fileExists(atPath: videoURL.path) {
                       loadVideo(from: videoURL)
                   }
               }
           }

           // 2. 이후 프로젝트 및 자막 로딩 순차 복원
           if let projectPath = metadata.projectPath {
               restoredEditableSource = restoreAutosaveProjectIfPossible(projectPath)
           }
           if !restoredEditableSource, let subtitlePath = metadata.subtitlePath {
               let subtitleURL = URL(fileURLWithPath: subtitlePath)
               if FileManager.default.fileExists(atPath: subtitleURL.path) {
                   restoredEditableSource = loadSrt(from: subtitleURL, allowCompanionFolderFallback: false)
               }
           }
           return restoredEditableSource
       }
       ```

4. **검증 리스크 & 테스트 포인트**:
   - **비동기 프레임 정규화 지연 리스크**: Photos 비디오 복원(`handlePhotoLibraryVideoSelection`)이 백그라운드 태스크로 도는 동안 자막 로드가 먼저 끝날 경우, 일시적으로 비디오 프레임 수가 `0`이 되어 자막 싱크 정규화가 생략될 수 있으나, 비디오 비동기 로딩 완료 콜백 시점에 자막 튜닝 정규화가 트리거되므로 안전함.
   - **테스트 포인트**: 동일 폴더에 과거 비디오가 존재하는 상태에서 Photos 비디오 식별자가 담긴 백업 JSON 메타데이터로 복원을 실행하여, 로컬 파일 대신 Photos 에셋이 선점 복구되는지 검증 테스트 수립.

defer:
- Photos 비디오의 localIdentifier 복원 과정 중 사용자가 사진첩 권한 동의를 거부하는 예외 상태 처리 검토.

덱스 확인 포인트:
- `loadSrt` 내부의 `allowCompanionFolderFallback` 속성을 제어하여 복원 흐름 이외의 일반 SRT 로드 동작 시에는 자동 짝매핑이 의도대로 유지되는지 교차 확인 요망.
