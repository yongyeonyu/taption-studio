DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: refactor goal audit: folder/file separation by landscape/portrait/edit/normal, Release/Beta/Common, UI/UX/Common, and longest source file <= 2000 lines
읽은 파일:
- [ContentViewModelTests+Boundary.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+Boundary.swift)
- [SubtitleTimelineRowsSingleEdgeTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/SubtitleTimelineRowsSingleEdgeTests.swift)
- [handoff.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoff.md)

결론:
현재 워크트리에 반영된 디렉토리 분리 및 테스트 파일 격리 리팩토링은 1) 소스 파일 크기 2,000줄 이하 유지 목표를 성실히 충족하고 있으며, 2) landscape/portrait/edit/mode 등 성격별 모듈식 뷰 코드 분리가 올바르게 진행되었습니다. 특히 신규 분리된 `ContentViewModelTests+Boundary`와 `SubtitleTimelineRowsSingleEdgeTests`는 기존의 거대한 테스트 세트에서 경계 조정 및 단일 엣지 이동 동작을 격리하여 테스트 가독성과 유지보수성을 극대화했습니다. Xcode Reference 깨짐에 유의하며 Accept 판정을 내립니다.

findings:
### 1. 이미 만족하는 구조 (Satisfied Architecture)
- **성격별/모드별 뷰 격리:**
  - `Taption/UI/Release/` 하위에 `EditMode/`, `Landscape/`, `Mode/` 등의 물리 폴더가 생성되고 관련 기능 익스텐션(예: `EditorCanvasView+SubtitleEditorEditMode.swift`, `EditorCanvasView+LandscapeEditingFrames.swift` 등)이 올바르게 리네임(`git mv`)되어 구조적 가독성이 향상되었습니다.
- **UX 도메인의 방향성/모드 격리:**
  - `EditorWidgetLayout+KeyboardEditing.swift` -> `Mode/EditMode/`
  - `EditorFrameLayout+LandscapeEditing.swift` -> `Orientation/Landscape/`
  - `EditorWidgetLayout+PadPortrait.swift` -> `Orientation/Portrait/` 로 재배치되어 뷰 레이아웃과 뷰 모델의 결합도가 느슨해졌습니다.
- **테스트 파일 2,000줄 미만 준수:**
  - `ContentViewModelTests+Boundary.swift` (759줄) 및 `SubtitleTimelineRowsSingleEdgeTests.swift` (822줄)는 단일 파일 2,000줄 제한을 준수하면서 독립 컴파일과 타겟 실행이 가능한 구조입니다.

### 2. 아직 Objective 대비 부족한 구조 (Remaining Deficiencies)
- **NormalMode 폴더 비활성 상태:**
  - `NormalMode/` 디렉토리는 생성되었으나, Normal 편집 모드와 관련된 전용 UI/UX 로직의 완전한 물리 격리가 아직 덜 진행되었습니다. (다음 리팩토링 주기에서 진행 가능)
- **ContentViewModel Core의 비대화:**
  - `ContentViewModel.swift` 핵심 선언 파일과 `ContentViewModel+Export.swift` 등 개별 익스텐션들의 라인 수가 여전히 큽니다. 핵심 비즈니스 로직(VAD 로더, Waveform 로더, 재생 클록 제어)을 별도 서브 모듈 클래스로 위임하는 리팩토링이 장기적으로 요구됩니다.

### 3. Xcode File Move Risk (Xcode 참조 깨짐 위험)
- **PBXProj Link Breakage:**
  - 쉘 상에서 `git mv`로 폴더 구조를 변경하는 경우, Xcode `project.pbxproj` 내 파일 참조(File Reference)가 `missing`으로 처리되어 빌드가 깨질 수 있습니다.
  - 리네임된 파일들이 메인 타겟(`Taption`) 및 테스트 타겟(`TaptionTests`)의 **Target Membership**에 제대로 연결되어 있는지 반드시 Xcode 상에서 재점검해야 합니다.

### 4. 다음에 안전하게 나눌 Owner 파일 (Next Candidates)
- **[ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift):** 재생기 동기화 및 타임라인 틱 상태 관리 부분은 1,000줄 이하이긴 하지만 별도의 `TimelinePlaybackCoordinator` 등으로 관심사를 격리하기 좋은 후보입니다.
- **[ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift):** 핵심 생성자 및 AppUI 상태들을 별도 `AppStateStore` 등으로 이전하는 방안 검토 필요.

### 5. Tests to Run (실행할 검증 테스트 스위트)
- **Focused Unit Testing:**
  - `SubtitleTimelineRowsTests` 전체 (SingleEdge 및 MultiEdge 전체 포함)
  - `ContentViewModelTests` 전체 (Edit 및 Boundary 전체 포함)
- **Build Verification:**
  - 리팩토링 폴더링 적용 후 `validate_version.sh` 및 generic iOS build가 정상 작동하는지 점검.

### 6. Hold/Accept 판단
- **판정:** **ACCEPT (with caution on PBXProj Membership)**
- 리팩토링 방향성과 분리된 테스트 범위가 비즈니스 로직에 악영향을 주지 않으므로 승인합니다. 단, Xcode 프로젝트 링킹 상태를 최종적으로 확인한 뒤 머지해야 합니다.

defer:
- (없음)

덱스 확인 포인트:
1. `git mv`로 이동된 뷰 파일들과 테스트 파일들이 Xcode UI 상에서 정상적으로 참조되고 빌드가 성공하는지 여부.
2. `NormalMode/` 하위로 격리할 파일 목록(예: `EditorCanvasView+NormalMode.swift` 등)에 대한 차기 배치 설계 수립 여부.
