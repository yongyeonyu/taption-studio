DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: export / diagnostics / temp workspace regression audit
읽은 파일:
- [AGENTS.md](file:///Users/u_mo_c/Documents/taption/AGENTS.md)
- [ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift)
- [ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift)
- [ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift)
- [ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift)
- [ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)

결론:
Taption의 임시 작업 공간(`TaptionTemporaryWorkspace`)은 다양한 내보내기, 미디어 변환 및 진단 로그의 저장소 역할을 성실히 수행하고 있으나, **일부 수명 주기(Lifecycle) 분기에서 명백한 Cleanup 누락 및 디스크 용량 누적 리스크가 발견**되었습니다.

특히 렌더링 내보내기 완료 시, 생성했던 파일만 삭제할 뿐 UUID로 난수화하여 만들어둔 개별 스코프 디렉토리가 앱 샌드박스 내부 Exports 하위에 고스란히 남아 누수되는 리스크가 있습니다. 또한, AV1 트랜스코딩 결과 파일 및 실시간 로깅 텍스트의 경우 자동 정리 또는 순환(Rotation) 정책이 부족하여 사용 기간에 비례해 용량이 무한 누적될 잠재적 결함이 존재합니다.

findings:
1. **내보내기용 UUID 스코프 임시 디렉토리 누수 (Cleanup 누락)**
   - `SubtitleVideoExportRenderer` 및 `BurnedSubtitleVideoExportRenderer`는 안전한 병렬 인코딩 경로 확보를 위해 `TaptionTemporaryWorkspace.makeScopedDirectory`를 이용해 하위 폴더(예: `Exports/subtitle-video-export-{UUID}/`)를 생성합니다.
   - 내보내기 성공 후 `ContentViewModel+ExportVideo.swift` 내의 `finalizeRenderedVideoExport`는 다음과 같이 클린업을 수행합니다:
     ```swift
     try? FileManager.default.removeItem(at: outputURL) // <-- 파일만 개별 삭제
     ```
     그리고 Cocoa Document Picker 내보내기 완료/취소 시 호출되는 `handleSubtitleVideoExportPickerCompletion` 및 `clearPreparedSubtitleVideoExport`에서도 `tempURL`(`subtitleVideoExportPreparedURL`) 파일 자체만 개별 삭제합니다.
   - 이로 인해 파일은 정상적으로 삭제되지만, 비어있는 상위 UUID 디렉토리는 삭제되지 않고 `Exports/` 하위에 고스란히 영구 보존되는 자원 누수가 생깁니다.
   - **해결 방안**: 파일 개별 경로(`outputURL`) 대신, 해당 파일이 위치한 UUID 부모 디렉토리 전체(`outputURL.deletingLastPathComponent()`)를 통째로 `removeItem` 하도록 지우는 방식을 고도화해야 합니다.

2. **AV1 HEVC 트랜스코딩 임시 비디오 생명주기 격리 미흡 (Regression Risk)**
   - AV1 동영상을 디바이스에서 재생하기 위해 트랜스코딩을 완료한 후, `ContentViewModel+AV1Transcoding.swift`는 임시 저장된 파일(`TaptionTemporaryWorkspace/VideoCompatibility/{Name}_HEVC.mp4`)을 플레이어 세션의 활성 소스로 물려서 즉시 재생을 시도합니다.
   - 재생 중에 이 임시 파일이 소멸하면 재생이 깨지므로 변환 완료 즉시 지울 수 없는 제약이 있습니다.
   - 그러나 유저가 재생을 완료하고 다른 정상 비디오를 다시 로딩하거나, 앱을 백그라운드로 전환/종료한 뒤 재진입할 때, 과거에 변환해둔 임시 HEVC 파일들이 `VideoCompatibility/` 아래에서 폐기되지 않고 기기에 계속 방치되는 설계적 결함이 있습니다.
   - **해결 방안**: 새 프로젝트 로드 시점이나 미디어 재생 해제(Unload) 이벤트 발생 시, `VideoCompatibility` 하위 경로를 자동 청소해주는 명시적인 하우스키핑 세션 가드가 마련되어야 합니다.

3. **자동화 및 인터랙션 로그 누적 방지(Rotation) 설계 부재**
   - `AutomationLogger` 및 `InteractionDiagnosticsLogger`는 로그를 `Diagnostics/Automation` 하위에 실시간으로 append합니다.
   - 설정의 "Clear Temporary Files" 메뉴를 통해 `TaptionTemporaryWorkspace.clear()`가 동작하면 청소는 되지만, 평상시 앱 구동 중에 파일 크기 제한이나 기간 만료를 점검하고 오래된 로그를 Evict하는 기작이 없어, 사용량이 누적될수록 수백 MB 단위로 파일이 커지는 결함이 유발될 수 있습니다.
   - **해결 방안**: 최근 N일 또는 특정 용량 임계값(예: 10MB)을 넘기면 오래된 로그를 자동으로 Drop/Evict하는 회전(Rotation) 버퍼를 구현할 필요가 있습니다.

defer:
- `TaptionTemporaryWorkspace/Voice/` 하위에 적재되는 오디오 추출 PCM 조각 파일들의 경우, `VoiceInputLiveVADCapture` 및 `VoiceSegmentSpeechInput` 등 각 인식 액터(Worker)가 비정상 예외 또는 정상 분석 완료 후 직접 클린업하도록 개별 분산 제어되고 있습니다. 우선은 이 분산 정리 방식을 신뢰하고, 예외 상황 방어망을 Workspace 수준으로 전방위 통합하는 것은 1단계 파일/폴더 격리 개선 이후로 보류합니다.

덱스 확인 포인트:
- **부모 폴더 삭제 변경**: `ContentViewModel` 내의 클린업 대상 경로를 `outputURL`에서 `outputURL.deletingLastPathComponent()`로 수정하여 임시 디렉토리 누수를 원천 차단할지 여부.
- **자동 정리 트리거**: 미디어 Unload 또는 App Start 시점에 `VideoCompatibility` 및 오래된 `Diagnostics` 파일들을 스캔하여 자동으로 드롭하는 하우스키핑 주기 및 용량 임계 정책 결정 필요.
