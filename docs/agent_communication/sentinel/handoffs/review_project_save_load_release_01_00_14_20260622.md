DEX_REVIEW_READY
역할: 한결 & 서린 (Architecture / Rollback / QA / False-Confidence Gating)
범위: local project save/menu/recent project + release 01.00.14 prep
읽은 파일:
- [LocalAISSProjectStore.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift)
- [RecentProjectStore.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Project/RecentProjectStore.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ContentViewModel+Export.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Export.swift)
- [ContentViewModel+ProjectImports.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift)
- [ContentViewModel+Import.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Import.swift)
- [AppVersion.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/AppVersion.swift)
- [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
- [VERSIONING.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/VERSIONING.md)

결론:
현재 구현된 로컬 프로젝트 저장/불러오기(Save/Load) 및 최근 프로젝트 목록 병합(`mergeManagedProjects`) 기능은 기본적인 시나리오에서 컴파일 및 로직 흐름은 통과하지만, 실기기 배포 및 대량 실사용 단계에서 1) 중복 키로 인한 크래시, 2) 기존 SRT 내보내기 창을 강제로 생략하여 샌드박스 내부 저장으로 직행해버리는 심각한 동작 회귀(regression), 3) 샌드박스 UUID 변경 및 Photos 복원 시의 데이터 정합성 실패 위험을 내포하고 있습니다. 또한 01.00.14 릴리즈 관점의 버전 및 문서 갱신이 누락되어 있어 빌드 검증을 통과하지 못할 위험이 있습니다.

findings:
1. **RecentProjectStore.mergeManagedProjects 런타임 크래시 위험 (P0)**
   - `let currentByID = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })` 부분에서 UserDefaults 내부 최근 프로젝트 항목에 데이터 오염 등으로 중복 `id`가 존재하는 경우 런타임 크래시가 유발됨.
   - *수정 제안*: `Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })`로 안전한 병합을 지원해야 함.

2. **기존 SRT 내보내기 흐름의 전면 차단 (P1 - 사용성 및 광고 회귀)**
   - `ContentViewModel+Export.swift`의 `saveCurrentSRT()`에서 `saveCurrentLocalProjectForSaveAction()`가 먼저 호출되는데, 자막이 존재하거나 비디오가 선택되어 있으면 `canSaveLocalProjectSnapshot`이 항상 `true`를 반환함.
   - 이에 따라 사용자에게 외부 SRT 경로를 물어보는 `presentSRTExporter(...)` 창이 전면 무력화되고 샌드박스 내부에 `.aissproj` 저장 후 조기 리턴(return)됨.
   - *수정 제안*: 일반 SRT 내보내기와 로컬 프로젝트 저장을 명확히 분리(예: UI 상의 "Save Project" vs "Export SRT")하거나, 자동 프로젝트 저장은 백그라운드 스냅샷(Autosave 대체 성격)으로만 돌려야 함. 기존 SRT 저장 시 수행되는 interstitial 광고 서빙 및 상태 초기화 흐름과의 상호 복원 로직도 점검 필요.

3. **iOS 샌드박스 업데이트 시 UUID 변경 및 Bookmark 무력화 위험**
   - 최근 프로젝트 항목 `id`가 물리 파일 경로인 `normalizedPath(for: project.url)`로 설정됨.
   - iOS 앱 업데이트나 재설치 시 샌드박스 컨테이너 UUID가 변경되면, `current`에 저장되어 있던 기존 `entry.path`의 UUID는 무효화됨.
   - bookmark 데이터를 풀어내어(resolving) 복원하는 흐름은 있지만, `mergeManagedProjects`의 mapping 키 `id`가 구(old) UUID 경로로 고정되어 병합 시 중복 엔트리가 생성되거나, UUID 불일치로 bookmark를 꺼내지 못해 접근이 차단되는 현상 발생 가능.

4. **Photos 에셋 ph:// 복원 실패 및 권한 거부 예외처리 부재**
   - `.aissproj`에 비디오 식별을 위해 `ph://` URI 및 photo library identifier를 매핑하고 있음.
   - 프로젝트 복원 시, 사용자가 `Limited photo library access` 정책을 쓰고 있거나 시스템 권한이 없는 상황에서 비디오 로드 예외 흐름(예: 미디어 로드 실패 다이얼로그나 플레이어 대체 화면 노출)이 없어서 무한 대기 혹은 블랙아웃 발생 가능.

5. **릴리즈 01.00.14 문서 및 버전 누락 위험 (서린 역할)**
   - [AppVersion.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/AppVersion.swift) 내 버전 문자열이 여전히 `"01.00.13"` 및 빌드 번호 `"48"`로 고정되어 있음.
   - `docs/release_notes/RELEASE_v01.00.14.md`가 부재함. 이 상태에서 `validate_version.sh` 스크립트 실행 시 버전 검증 실패로 빌드가 차단됨.
   - `docs/quality_validation/test_result.md` 및 `docs/README.md` 내 최신 릴리즈 체크포인트 정보가 stale 상태로 갱신되지 않음.
   - **False-Confidence Risk**: TestFlight 업로드 성공(`VALID`)은 단순히 IPA 아카이브 패키징 무결성만 증명하는 것일 뿐, 앱 샌드박스 세션 복원 및 UI 세터 동작의 behavior proof가 되지 못함. 실기기(iPad) 설치 및 세션 세이브/로드 시나리오 검증 없이 TestFlight VALID 신호만으로 QA 완료를 선언해서는 안 됨.

defer:
- 120Hz ProMotion 렌더링 최적화 및 쉐이더 가속 관련 GPU 부하 검증은 01.00.14 프로젝트 저장 로직이 안정화된 이후 진행.

덱스 확인 포인트:
1. `saveCurrentLocalProjectForSaveAction()`의 조기 차단(Early exit) 때문에 기존 SRT 내보내기 창이 뜨지 않는 것이 의도된 명세인지 확인. (일반적으로 프로젝트 저장과 자막 Export는 개별 버튼으로 나뉘는 것이 맞음.)
2. `mergeManagedProjects` 내부 Dictionary 생성 시의 런타임 크래시 위험 코드를 안전한 생성자로 패치할 것인지 여부.
3. 샌드박스 UUID 변경 시 최근 프로젝트 목록의 Bookmark 복원 흐름의 안정성 확보 방안.
4. `validate_version.sh` 통과를 위한 `AppVersion.swift` 버전 업그레이드(01.00.14) 및 릴리즈 노트 파일 생성 타이밍 조율.
