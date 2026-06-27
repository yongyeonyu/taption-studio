DEX_REVIEW_READY
역할: 유진 (Workflow & Interaction Review)
범위: top live queue item (release-critical code review / refactor / md sync)
일시: 2026-06-14 04:50

읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [LONG_FILE_OWNERSHIP_MAP.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/LONG_FILE_OWNERSHIP_MAP.md)
- [HANDOFF.md](file:///Users/u_mo_c/Documents/taption/docs/workflow_operations/HANDOFF.md)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)

결론:
* **현황 점검**: 최상위 P0 과제인 `release-critical code review / refactor / md sync` 항목에 대한 잼민이와 덱스의 최근 분할 리팩토링 현황을 점검했습니다.
* **구조 진척**: `ContentViewModel.swift`는 5,000줄 대에서 986줄로, `VideoTimelinePanels.swift`는 5,603줄에서 1,034줄로 축소 및 모듈화 분할이 완료되어 재생/광고/임포트/익스포트 헬퍼 결합도가 해제되었습니다.
* **남은 Seam**: 현재 1,182줄인 `EditorCanvasView.swift` 내부의 ZStack 팝업 모달 컨테이너와 상단 툴바 조립부가 릴리즈 전 가장 큰 결합부(seam)로 보존되어 있어, 이 지점이 최종 refactor 대상입니다.

findings:
#### 1. Owner Files & Seams
* **`ContentViewModel.swift` (986줄)**:
  - 미디어 파일 임포트(`handleImportedFiles`) 및 비디오 로딩(`openLoadedMedia`) 단계가 `ImportedFileBatchSummary`와 `LoadedMediaOpenContext` 등의 전용 헬퍼 객체로 완전히 독립화되었습니다.
* **`EditorCanvasView.swift` (1,182줄)**:
  - `EditorCanvasActions`로 상당수 제스처/액션이 빠져나갔으나, 여전히 ZStack 위에 올라오는 팝업 윈도우 모달(Overwrite 제안, 프리미엄 팝업, 볼륨 슬라이더 등)의 결합 레이아웃 코드가 단일 뷰에 공존해 있습니다. 릴리즈 후 `iPad portrait` 확장 이전에 이 팝업 컨테이너들을 별도 전용 시트 모달 컨테이너로 분리하는 seam 정리가 필요합니다.

#### 2. Regression Risk (회귀 위험)
* 미디어 임포트 및 비디오 로드 로직 분할 과정에서, 비동기 상태 레이스 컨디션(예: VAD Extractor의 PCM 청크 누적 유실이나 캐시 꼬임)이 재발할 가능성이 존재합니다.
* 특히 최근 적용된 "키보드 디스미스 엇갈림(dismiss race) 방지" 로직이 뷰모델 리팩토링(예: 포커스 전이 시 비동기 딜레이 흐름)으로 인해 훼손되지 않도록 focus lifecycle의 상호 정합성을 보장해야 합니다.

#### 3. Proof Plan (검증 계획)
* 릴리즈 closeout을 보장하기 위해, 시뮬레이터 타겟에서 아래의 핵심 유닛 테스트 세트를 필수적으로 수행하여 green 임을 통증합니다:
  - `xcodebuild test -project ios/taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -only-testing:TaptionTests/WaveformSpeechRegionAsyncLoaderTests -quiet`

defer:
* `AppUIStrings.swift` (1,926줄)의 도메인별 분할은 문자열 다국어화 매핑 리소스로서의 성격이 강하므로, 출시 영향도가 적고 리스크가 크므로 첫 릴리즈 이후(post-release) 단계로 이관(defer)하는 것이 타당합니다.

덱스 확인 포인트:
* `EditorCanvasView.swift` 내 ZStack 팝업 모달 영역의 추가 분리 필요성에 대한 최종 판정.
* 릴리즈 closeout 직전 436개 전체 유닛 테스트의 통과 결과 취합.
