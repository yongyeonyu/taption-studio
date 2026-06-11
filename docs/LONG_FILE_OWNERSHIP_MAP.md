# LONG_FILE_OWNERSHIP_MAP.md

큰 파일을 새 채팅 초반에 빠르게 경계하기 위한 문서다.

## Current Long Owners

측정일: `2026-06-06`

| File | Lines | Note |
| --- | ---: | --- |
| `Taption/Core/Common/Utilities/AppUIStrings.swift` | 1,926 | 다국어화 문자열 리소스 단일 집중. 도메인별 분할 권장 |
| `Taption/Core/Beta/Export/LumaProjectExport.swift` | 1,447 | 루마 프로젝트 XML 익스포터 |
| `Taption/Core/Beta/Export/SubtitleVideoExportRenderer.swift` | 1,369 | 자막 비디오 렌더러 로직 |
| `Taption/UX/Release/SubtitleBoundaryDragging.swift` | 1,343 | 자막 경계 스냅 및 드래그 제어 로직 |
| `Taption/UI/Release/SubtitleEditorPanelView.swift` | 1,328 | 자막 편집 그리드 패널 UI |
| `Taption/UI/Release/SegmentTimelineBlockView.swift` | 1,309 | 세그먼트 타임라인 렌더링 블록 |
| `Taption/UI/Release/ContentViewModel+Import.swift` | 1,272 | 자막 파일 임포트 VM |
| `Taption/UI/Common/SharedEditorViews.swift` | 1,247 | 에디터 화면 공용 서브뷰들 |
| `Taption/UI/Release/VideoTimelinePanels.swift` | 1,034 | (1,034줄로 축소 완료) 기존 5,603줄에서 모듈화 분할 이관 |
| `Taption/UI/Release/ContentViewModel.swift` | 986 | (986줄로 축소 완료) 기존 5,062줄에서 재생/광고/임포트/익스포트 등 모듈화 분할 이관 |
| `Taption/UI/Release/EditorCanvasView.swift` | 1,182 | (1,182줄 현재 truth) 팝업/키보드/위젯 확장 분리 후에도 여전히 owner가 큰 편이라 추가 seam 점검 필요 |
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
  - 일반 설정 및 도움말 Strings
- `EditorCanvasView.swift`
  - 팝업/시트 모달 컨테이너 분리
  - 상단 툴바 및 네비게이션 헤더 분리
- `SubtitleBoundaryDragging.swift`
  - 스냅 후보 계산 유틸리티 분리
  - overwrite / overwrite trim 헬퍼 분리
