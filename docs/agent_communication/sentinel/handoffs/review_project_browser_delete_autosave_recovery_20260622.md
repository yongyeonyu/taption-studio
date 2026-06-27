DEX_REVIEW_READY
역할: 한결
범위: Project browser delete + autosave recovery monetization plan
읽은 파일:
- ios/Taption/Core/Common/Project/SubtitleAutosaveBackupStore.swift
- ios/Taption/UI/Release/ContentViewModel+Autosave.swift
- ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift
- ios/Taption/Core/Common/Project/RecentProjectStore.swift
결론: 프로젝트 삭제 액션, 정밀 임시저장 복구 팝업, 광고 무관 10초 자동저장, 복구 단계 Ad Gate 계획의 코드 소스 경계를 진단하고, 기존 엑스포트 광고 및 최근 프로젝트 복원(Security Scope) 파이프라인과의 심각한 충돌 회귀 리스크를 분석함.
findings:
- **1) 프로젝트 브라우저 메뉴 삭제 액션 (Project Browser Delete)**
  - *Seam*: `ContentViewModel+ProjectImports.swift` 내 최근 리스트 삭제 및 `LocalAISSProjectStore.swift` 내 물리 디렉토리 삭제 연동.
  - *호환성 리스크*:
    - `.aissproj` 물리 파일 삭제 시, 최근 프로젝트 기록(`RecentProjectStore`)의 캐시 데이터가 동기화되지 않으면 브라우저에서 '찾을 수 없는 프로젝트'로 유령 항목이 남을 위험이 있음.
    - Photos 라이브러리 연동 비디오(`ph://`)가 바인딩된 프로젝트 삭제 시, PHAsset 원본 에셋이 지워지지 않도록 앱 내부 메타데이터와 `.assets` 디렉토리만 제한적으로 삭제하는 보호 로직이 확립되어야 함.
- **2) 시작 시 실질적 임시저장 존재 여부 검사 (Autosave Recovery Launch Guard)**
  - *Seam*: `ContentViewModel+Autosave.swift` 내 `checkSubtitleAutosaveRecoveryIfNeeded()` 함수.
  - *개선안*: 현재 단순히 `latestBackup()`이 non-nil인지만 보던 조건에서 탈피하여, `snapshot.metadata.subtitleCount > 0` 또는 `snapshot.metadata.changedSegmentCount > 0` 인지 실질 데이터 검사를 추가해 빈 크래시 유실본에 대한 유령 팝업 방지.
  - *리스크*: 비정상 크래시로 생성된 빈 데이터의 백업본이 팝업 가드를 회피하여 사용자 진입을 무의미하게 가로막는 UX 충돌 리스크.
- **3) 광고 차단 여부와 무관한 10초 자동저장 (10-second Autosave Isolation)**
  - *Seam*: `ContentViewModel+Autosave.swift`의 `scheduleAutosaveBackupIfNeeded()` 디바운스.
  - *리스크*: 10초 단위의 빈번한 디스크 I/O가 백그라운드 쓰기 스레드로 격리되지 않고 메인 스레드에서 즉시 평가될 경우, ProMotion 120Hz 재생 및 프레임 드롭 최적화 성능을 전면 무력화시키고 재생 Hitch를 주기적으로 재유발하는 심각한 회귀 리스크.
  - *대응책*: 자동저장 디스크 쓰기(`writeBackup`)를 `Task(priority: .background)` 또는 별도 Serial Backing Queue로 전가해야 함.
- **4) 임시저장 복구 광고 게이트 도입 (Monetized Recovery Ad Gate)**
  - *Seam*: `restoreSubtitleAutosaveRecovery()` 진입 시점에 프리미엄 유저 검증 후 광고 표시 머신 연동.
  - *기존 Ad Gate와의 충돌 리스크*:
    - **광고 상태 머신 충돌**: 기존 내보내기 광고 게이트(`srtExportAdGatePresentation`) 등과 뷰모델 내 광고 노출 플래그가 중복 제어될 경우, 광고 시청 후 복구 화면으로 돌아오지 못하고 화면이 프리징되는 상태 전이 꼬임 우려.
    - **보안 범위 토큰 유실 (Security Scope Loss)**: 광고 시청을 위해 외부 SDK 화면(AdMob)이 모달로 뜨면서 앱이 일시적으로 백그라운드 격리될 때, `ph://` 또는 sandbox 파일에 대한 보안 범위 획득 흐름(`restoreAutosaveProjectIfPossible`)이 지연되다가 토큰이 만료되어 프로젝트 미디어가 정상적으로 복구되지 않고 깨지는 심각한 연동 리스크.
defer:
- 임시저장 복구 광고 게이트와 기존 엑스포트 광고 머신 간의 상태 비동기 동기화 프레임워크 구축은 1차 삭제/복원 패치 완료 이후로 연기.
덱스 확인 포인트:
- **프로젝트 삭제 및 임시저장 Ad Gate**는 보안 토큰 유실과 광고 락업 위험이 극도로 높으므로, 반드시 광고 모달이 닫히는 완전한 완료 콜백 시점에 복원 `loadAISSProject`가 구동되도록 라이프사이클을 철저히 격리할 것(HOLD/Careful Accept).
