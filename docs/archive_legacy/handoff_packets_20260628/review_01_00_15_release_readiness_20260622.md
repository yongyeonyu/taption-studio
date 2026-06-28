DEX_REVIEW_READY
역할: 서린 (QA / False-Confidence / Test Coverage)
범위: 01.00.15 release dirty-worktree review
읽은 파일:
- [AppVersion.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/AppVersion.swift)
- [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
- [RELEASE_v01.00.15.md](file:///Users/u_mo_c/Documents/taption/docs/release_notes/RELEASE_v01.00.15.md)

결론:
01.00.15 (50) 릴리즈 빌드 패키징 및 TestFlight 제출 직전 단계에서 **AppVersion.swift 버전 값이 여전히 "01.00.13"으로 방치되어 있는 치명적인 불일치(P0 - Version Mismatch) 리스크**가 식별되었습니다. 이 상태에서 빌드를 진행하면 버전 검증 스크립트(`validate_version.sh`) 통과가 불가능하므로 릴리즈 준비 전에 버전 갱신 커밋이 강제되어야 합니다. 그 외 PBXProj 파일 링킹 및 11인치 시뮬레이터 번들 로드(exit code 65) 해결 방안을 덱스 확인 포인트로 제시하며, 수정 전까지는 보류(Hold) 의견을 제안합니다.

findings:
### 1. 01.00.15 버전 및 메타데이터 정합성(Consistency) 불일치 (P0)
- **AppVersion.swift 미갱신:**
  - `docs/release_notes/RELEASE_v01.00.15.md` 및 `docs/quality_validation/test_result.md` 에는 릴리즈 버전이 `01.00.15`, 빌드 번호가 `50`으로 정상 작성되어 있으나, 정작 [AppVersion.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/AppVersion.swift) 소스 코드 파일 내 `current` 값은 `"01.00.13"`, `initialBuildNumber`는 `"48"` 그대로 유지되어 있습니다.
  - 이대로 커밋/빌드 시 `validate_version.sh`에서 유효성 검증 실패(fail)를 리턴하여 자동 빌드 파이프라인이 차단됩니다. 릴리즈 커밋 직전에 반드시 소스 코드 버전 상향이 필요합니다.
- **project.pbxproj 버전 불일치 가능성:**
  - Xcode 프로젝트 파일 내부의 `MARKETING_VERSION` 및 `CURRENT_PROJECT_VERSION` 정보가 소스 코드 및 문서 버전 정보와 정확하게 싱크(01.00.15 build 50)를 이루고 있는지 최종 확인이 필요합니다.

### 2. TestFlight Closeout Wording & False-Confidence Risk
- **TestFlight VALID와 UX 검증의 착시 차단:**
  - `docs/release_notes/RELEASE_v01.00.15.md` 에 기록된 TestFlight VALID 상태 및 delivery UUID는 패키지 무결성 증적일 뿐이며, 이번 배치에 대폭 수정된 뷰 폴더 이동(NormalMode, EditMode, Mode)으로 인한 Xcode 참조 링킹 실패나 런타임 크래시를 완전히 대변하지 못합니다.
  - **테스트 런처 로드 실패 리스크:** 11-inch/13-inch 시뮬레이터 focused unit test 구동 시 발생한 `TaptionTests.xctest` 로드 오류(exit code 65)가 project.pbxproj의 target membership 누락에 기인한 것인지, 혹은 단순 시뮬레이터 캐시 불일치인지 검사해야 합니다. 링킹 참조 오류가 커밋에 포함된 상태로 푸시될 위험을 방어해야 합니다.

### 3. Hold/Accept 판단
- **판정:** **HOLD (version bump 및 PBXProj 참조 점검 완료 전까지)**
- 버전 불일치 수정 커밋이 누락되어 있으므로, `AppVersion.swift`가 `01.00.15 (50)`으로 정밀 패치된 것을 확인한 이후 릴리즈 승인이 가능합니다.

defer:
- (없음)

덱스 확인 포인트:
1. `validate_version.sh` 실행 시 실패가 없도록 `AppVersion.swift`를 `current = "01.00.15"`, `initialBuildNumber = "50"`으로 수정할 것.
2. `project.pbxproj` 내에 새로 분리된 `ContentViewModelTests+Boundary.swift` 및 `SubtitleTimelineRowsSingleEdgeTests.swift` 파일 참조가 깨지지 않고 정상 마운트되었는지 Xcode compile 통과 여부 교차 검증.
