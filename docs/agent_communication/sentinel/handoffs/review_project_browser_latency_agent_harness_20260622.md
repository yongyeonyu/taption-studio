DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: Project button internal browser + touch input latency review & Agent Harness adaptation review
읽은 파일:
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ContentViewModel+Export.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Export.swift)
- [LocalAISSProjectStore.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift)
- [AGENTS.md](file:///Users/u_mo_c/Documents/taption/AGENTS.md)
- [VALIDATION.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/VALIDATION.md)
- [HANDOFF.md](file:///Users/u_mo_c/Documents/taption/docs/workflow_operations/HANDOFF.md)

결론:
메인 Project 버튼을 외부 탐색기 대신 Documents 폴더 내부 목록 브라우저로 전환할 때 1) 보안 스코프 가드 무력화 오작동 위험 및 2) 프로젝트 저장 파일명 중복 회귀를 방지하는 설계 세분화가 요구됩니다. 동시에 터치 지연 개선을 위해 SwiftUI `@Published` 변경 전파 스로틀링 및 백그라운드 로깅 비동기 위임이 필요합니다. 또한 LazyCodex 스타일 에이전트 하네스 적용 시 과도한 아카이브 절차의 방지와 호환성 피스처 검증 게이트 추가를 제안하며, 본 분석 결과에 대해 Accept 판정을 내립니다.

findings:
### 파트 1: 내부 Project 브라우저 설계 및 터치 입력 지연 검토
#### 1. 내부 Documents Project Browser 전환 시 위험 요소 (P0)
- **보안 스코프(Security-scoped URL) 가드 오작동:**
  - 기존 `RecentProjectStore` 및 `ContentViewModel`은 UIDocumentPickerViewController(외부 탐색기)의 반환 URL을 가정하여 보안 스코프 시작/해제(`stopAccessingSecurityScopedResource()`) 로직이 강하게 결합되어 있습니다.
  - 앱 내부 `Documents/project/` 폴더 내 파일은 보안 권한 요청이 불필요하지만, 로더 단에서 무조건 `startAccessingSecurityScopedResource` 결과에 의존하거나 bookmarkData 해소 실패 시 에러를 유도하는 구조가 있으면 예외가 터질 수 있으므로 로컬/외부 URL 분기 예외처리를 강화해야 합니다.
- **파일 저장명 중복 생성 및 샌드박스 오염:**
  - `LocalAISSProjectStore`에서 파일명 중복 시 `projectName_01.aissproj` 형태로 무한히 신규 생성됩니다.
  - 내부 브라우저 목록에서 직접 선택해 수정 중인 상황에서 덮어쓰기(`existingProjectURL` 전달)가 제대로 타지 않으면 동일 파일이 복제되어 샌드박스를 낭비하므로, 수정 상태의 `loadedAISSProjectURL` 상태 파이프라인 유지가 매우 중요합니다.

#### 2. 터치 입력 지연 (Touch Input Latency) 최적화 후보
- **드래그 도중 SwiftUI State Update 전파 스로틀링 (P0):**
  - 드래그 제스처(`TimelineTrackpadView`) 중 매 픽셀 스크롤마다 `ContentViewModel`의 `@Published` 속성이 갱신되어 메인 스레드의 SwiftUI 전체 뷰 계통을 다시 렌더링하고 있습니다.
  - 드래그 도중의 보간 좌표/프레임 값은 UIKit Layer(`TimelineViewportState`)에 로컬 가변 상태로 유지하고, 드래그가 최종 끝나는(`.ended`, `.cancelled`) 시점에만 `@Published`를 갱신하여 렌더 루프 부하를 차단해야 합니다.
- **자동화 로깅 및 파일 I/O 백그라운드 비동기 위임:**
  - 드래그 실시간 진행 시 호출되는 `logAutomation` 로깅 동작이 메인 스레드에서 처리되거나 파일 동기 I/O를 물고 있으면 프레임 드랍이 생깁니다. 직렬 백그라운드 큐(`DispatchQueue`)를 도입해 로깅 연산을 비동기 위임해야 합니다.
- **재생 vs 드래그 상태의 캔버스 그리기 뮤텍스:**
  - 드래그 중에는 AVPlayer가 멈춘 상태이므로, 타이머나 재생 클록에 의한 `TimelineViewportCanvas.setNeedsDisplay()` 중복 호출을 막는 렌더 스로틀 가드가 필요합니다.

---

### 파트 2: Agent Harness Adaptation Review
#### 1. Clean-room 방식 Harness 구조 설계
- **기획 및 이력 관리 자동화 (Memory & Planning):**
  - 외부 에이전트 스크립트 도구를 무단 반입하지 않고, 현 [AGENTS.md](file:///Users/u_mo_c/Documents/taption/AGENTS.md)의 상태 스냅샷을 갱신하는 쉘 스크립트 `Scripts/jammini_delegate.sh` 및 `Scripts/jammini_watchdog.sh`를 핵심 기동 훅으로 통합 유지합니다.
- **진단 훅 (Diagnostics Hook) 강화:**
  - Xcode 빌드 직전 단계(`Run Script` 빌드 페이즈)에 `Scripts/validate_version.sh`를 pre-build hook으로 강제 연동하여, CFBundleShortVersionString 버전 값과 최신 릴리즈 문서(`docs/release_notes/RELEASE_v*.md`) 누락 시 빌드가 자동 차단되게 구성합니다.
- **검증 완료 게이트 (Verified Completion) 자동화:**
  - 테스트 및 빌드가 완전히 성공했을 때 검증 로그와 시뮬레이터 스냅샷을 `Reports/Logs/` 디렉토리 하위에 타임스탬프로 마운트하고, [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)에 Current Verification Snapshot을 prepend 갱신하는 쉘 명령어를 스크립트화합니다.

#### 2. P0 리스크 및 중복/과절차 검토
- **Tiered Gating을 통한 과절차 방지:**
  - 모든 핫픽스 커밋에 전체 아카이브 빌드나 UI 스냅샷 생성을 강제하면 개발 병목이 커집니다.
  - *Tier 1 (로컬 커밋)*: static check & focused unit tests.
  - *Tier 2 (Merge/Handoff)*: 전체 unit test 및 simulator build.
  - *Tier 3 (Release)*: TestFlight archive & connected iPad install.
- **누락된 검증 게이트 (역호환성 피스처 테스트):**
  - `.aissproj` 저장 스펙의 schema가 변경되었을 때, 기존 저장된 데스크탑 프로젝트나 구버전 파일과의 정합성 검증을 해주는 fixture 역호환성 게이트가 현재 `check_local_fixtures.sh`에 누락되어 있습니다.
  - 구버전 테스트용 mock `.aissproj` 파일을 `TaptionTests/Fixtures/`에 두고 스키마 파싱 정합성 유닛 테스트를 추가해야 합니다.

### 파트 3: Hold/Accept 판단
- **판정:** **ACCEPT**
- 외부 코드 반입을 차단하면서도, 로컬 스키마 유효성 유닛 테스트 및 pre-build 진단 훅을 연동하는 방향은 Taption의 빌드 안정성을 대폭 개선합니다.

defer:
- (없음)

덱스 확인 포인트:
1. `Documents/project/` 폴더 전용 UI 리스트 브라우저를 모달 시트 혹은 별도 Navigation View로 구성할 때, iPad Portrait/Landscape 통합 뷰 포트 대응 여부.
2. 드래그 제스처 최적화 시, UIKit PanGesture의 프레임 연산 로직을 `TimelineViewportState` 내부로 완전히 캡슐화할 시점 조율.
3. pre-build hook에 `validate_version.sh`를 강제 적용하여 빌드 실패를 유도하는 방안에 대한 덱스 합의 여부.
