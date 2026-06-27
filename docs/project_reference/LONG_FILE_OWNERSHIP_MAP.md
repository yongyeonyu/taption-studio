# LONG_FILE_OWNERSHIP_MAP.md

큰 파일을 새 채팅 초반에 빠르게 경계하기 위한 문서다.

## Current Long Owners

측정일: `2026-06-16`

| File | Lines | Note |
| --- | ---: | --- |
| `Taption/Core/Release/Media/AV1HEVCTranscodingService.swift` | 964 | AV1 -> HEVC compatibility transcode facade. 2026-06-16 active export/output state scope, fallback cancellation propagation, fallback failure context, retry cleanup centralization, `videoOnlyOutputURL` cleanup, iOS 18 AVFoundation async export/image generation migration 정리. Profile/config DTO, ReaderWriter engine, ImageGenerator fallback, VLC frame-stream/C callback owner, and AVFoundation export support moved out |
| `Taption/Core/Beta/Export/LumaProjectExport.swift` | 1,333 | 루마 프로젝트 XML 익스포터. 2026-06-16 `.lfpackage` 생성 시 비디오 원본/ZIP 전체를 중복 `Data`로 보관하던 경로를 스트리밍 store ZIP writer로 교체하고 `LumaStoreZipWriter.swift`로 분리 |
| `Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift` | 1,355 | 자막 비디오 렌더러 로직. 2026-06-16 stdout `print`를 OSLog로 치환하고 pure render DTO/accessor actor-isolation 경고를 정리. CVPixelBuffer/bitmap context helper는 `SubtitleVideoExportRenderBuffers.swift`로 분리 |
| `Taption/UI/Release/ContentViewModel.swift` | 1,091 | release ViewModel facade. 기존 5,062줄에서 분할됐지만 상태 ownership seam 계속 점검 |
| `Taption/Core/Common/Utilities/AppUIStrings.swift` | 832 | 다국어화 문자열 리소스. 2026-06-16 help/internal settings/luma/timeline trackpad/video info를 확장 파일로 분리해 common strings owner를 줄였고, 남은 본체는 editor/public strings 중심으로 유지 |
| `Taption/UI/Release/VideoTimelinePanels.swift` | 935 | 기존 5,603줄에서 모듈화 분할 이관. touch/keyboard responsiveness owner 계속 점검 |
| `Taption/UI/Release/ContentViewModel+VoiceInput.swift` | 908 | voice input VM extension |
| `Taption/UI/Release/ContentViewModel+Import.swift` | 901 | 자막 파일 임포트 VM |
| `Taption/Core/Release/Media/VideoFileMetadata.swift` | 890 | video metadata / capability owner. 2026-06-16 async AVFoundation metadata load path로 deprecated sync metadata 접근 제거 |
| `Taption/UI/Beta/ContentViewModel+ExportThirdParty.swift` | 886 | beta third-party export owner |
| `Taption/UI/Release/VideoPlayerPanelView.swift` | 879 | video playback surface and volume bridge |
| `Taption/UI/Release/SubtitleFrameTrackView.swift` | 868 | 자막 세그먼트 트랙 View. 2026-06-16 비활성 body-drag/long-press move callback 조립 제거, boundary-arrow hold move owner 보존 |
| `Taption/UI/Release/EditorCanvasView.swift` | 838 | 팝업/키보드/위젯 확장 분리 후에도 interaction container owner라 추가 seam 점검 필요 |
| `Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift` | 277 | (277줄 current truth) release settings owner. 세부 섹션은 같은 Release 폴더 하위 확장으로 분리 |
| `TaptionTests/UI/ContentViewModelTests.swift` | 44 | (44줄 current truth) 본체는 smoke만 남고 Import/Edit/Monetization/VoiceInput/Mocks는 분리 파일로 이관 |

## Immediate Guardrails
- 새 기능 추가 전 owner를 먼저 점검한다
- UI 파일 안으로 pure rule을 더 밀어넣지 않는다
- 분리할 때 behavior 변경을 같이 하지 않는다
- 분리 후에는 적어도 focused tests와 snapshot proof를 다시 만든다

## Immediate Split Direction
- `AppUIStrings.swift`
  - 에디터 UI Strings
  - 광고 및 상품 안내 Strings
  - 남은 공용 copy 중 beta/internal copy가 다시 섞이지 않게 유지
- `EditorMode.swift`
  - `EditorEditingSession`이 선택/타겟/focus/keyboard retention source of truth를 계속 소유
  - 편집 surface 추가 시 scattered boolean 대신 session value 확장 우선
- `ProductSurfaceGatingPolicy.swift`
  - release/beta 노출 분기 추가는 여기로 모은다
  - internal settings와 beta tools visibility를 분리 유지
- `AV1HEVCTranscodingService.swift`
  - fallback orchestration / retry policy만 service에 남기는 방향 유지
  - active export session / failure context / temp output lifecycle은 service-owned contract로 유지
  - temp workspace / sibling copy lifecycle final release proof
  - AVFoundation direct export modern API regression proof 확대
- `LumaProjectExport.swift`
  - `.lfpackage` streaming writer proof 유지
  - Beta/Export 전용 ZIP writer가 release/common dependency로 올라가야 하는지 final gating 때 재평가
  - release1 excluded/gated boundary 재확인
- `EditorCanvasView.swift`
  - 팝업/시트 모달 컨테이너 분리
  - 상단 툴바 및 네비게이션 헤더 분리
- `SubtitleBoundaryDragging.swift`
  - 스냅 후보 계산 유틸리티 분리
  - overwrite / overwrite trim 헬퍼 분리
