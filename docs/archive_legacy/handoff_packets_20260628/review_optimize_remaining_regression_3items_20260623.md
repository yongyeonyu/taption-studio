# DEX_REVIEW_READY

역할: 서린 (QA/False Confidence/Fixture Truth)
범위: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md) Remaining Regression Checklist (3 Items)
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [TaptionTests/Core/WaveformAsyncLoaderTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/WaveformAsyncLoaderTests.swift)
- [TaptionTests/Core/WaveformSpeechRegionAsyncLoaderTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/WaveformSpeechRegionAsyncLoaderTests.swift)
- [TaptionTests/UI/ContentViewModelTests+VoiceInput.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests+VoiceInput.swift)
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)

결론:
`Regression Checklist`에 남은 최종 3대 비시각적/구조적 항목(VAD 전 Waveform 노출, VAD progress 가시성, 임시/프로젝트 폴더의 Files 앱 연동)은 단순 샌드박스 Mock 테스트만으로는 **동작 고립(False Confidence)의 오진 가능성이 매우 높습니다.**
따라서 각 항목에 인위적인 딜레이(Mock sleep)를 주입하는 과도기 상태 유닛 테스트와 plist 정적 유효성 검증을 **가장 저렴한 1단계 게이트**로 선제 수립하고, 최종 릴리즈 직전 시뮬레이터 snapshot 및 실기기 수동 파일 탐색을 **2단계 최종 게이트**로 설정해 closeout할 것을 권장합니다.

---

## Findings (분석 결과)

### 1. Large file waveform appears before VAD completion
* **개념**: 대형 미디어 로드 시 무거운 VAD 추출(VoiceSpeechRegion) 연산이 끝나기 전, 오디오 데시벨 파형(.peaks)이 타임라인에 선제 렌더링되어 대기 시간을 줄이는 사용자 반응성 명세.
* **False Confidence 위험**:
  - 유닛 테스트 fixture 미디어가 너무 작아(1초 미만) 파형 추출과 VAD가 사실상 동시 로딩되므로, 코드 상으로 두 연산이 병렬이 아닌 **직렬(await chain)**로 잘못 묶여 있어도 테스트가 모두 패스(False Confidence)되어 대형 비디오 로딩 시 화면이 장시간 블랙아웃되는 버그를 놓칠 수 있습니다.
* **가장 작은 증거 게이트 (Cheapest-first)**:
  - **[1단계] XCTest 후보**: `ContentViewModelTests+VoiceInput.swift` 에 VAD 로더의 실행을 강제 지연시키는 Mock Loader(Mock `Task.sleep` 2초 주입)를 활용한 비동기 전이 상태 테스트 신설.
    - *테스트 케이스 예시*: `testWaveformAppearsBeforeVoiceVADExtractionCompletes`
    - *검증 포인트*: 로드 시작 후 0.5초 시점에 `viewModel.isWaveformLoaded == true` && `viewModel.isVoiceVADLoaded == false` 상태 검증.
  - **[2단계] 시뮬레이터 실증**: 11인치 시뮬레이터에서 60초 mp4 fixture를 로드하여 파형이 먼저 차오르는 시점의 스크린샷 획득.

### 2. VAD progress remains visible
* **개념**: VAD 분석 중 `voiceVADProgress` 값이 `0.0`에서 `1.0`까지 증가하는 진행 상황이 사용자 화면에 클리핑 없이 노출되어 백그라운드 멈춤 오인 방지.
* **False Confidence 위험**:
  - 뷰모델 내부의 런타임 값 `voiceVADProgress`가 정상 갱신되어 유닛 테스트가 통과하더라도, SwiftUI 뷰 계층에서 ZStack 오버레이 우선순위 밀림, 혹은 재생 렌더 클록 격리 루프 무효화 간섭으로 인해 실제 디스플레이 프레임에 `ProgressView`가 누락되거나 숨겨지는 레이아웃 회귀를 감지하지 못합니다.
* **가장 작은 증거 게이트 (Cheapest-first)**:
  - **[1단계] XCTest 후보**: `ContentViewModelTests+VoiceInput.swift` 하위의 VAD extraction 진행 상황 이벤트를 로깅하는 `voice_vad_progress_updated` 자동화 로깅 검증.
  - **[2단계] 시뮬레이터 실증**: `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1` 상태에서 VAD progress가 `0.5`인 구간을 캡처한 시뮬레이터 snapshot 이미지 획득 및 visual clipping 감사.

### 3. Temporary/project folders remain Files-visible
* **개념**: iPad 파일(Files) 앱 상에서 Taption 에디터 내부의 임시 작업 SRT 및 `.aissproj` 패키지가 공유 폴더로 노출되어 원본 유실 방지.
* **False Confidence 위험**:
  - Info.plist 설정의 정적 텍스트 확인만으로 완료 처리할 경우, iOS 시스템 샌드박스의 파일 권한 예외, 혹은 `TaptionTemporaryWorkspace` 수명주기가 OS의 임시 정리 데몬에 의해 삭제되어 사용자가 Files 앱을 열었을 때 폴더 내부가 비어 있거나 '읽기 전용'으로 잠기는 기기 제약을 놓칠 수 있습니다.
* **가장 작은 증거 게이트 (Cheapest-first)**:
  - **[1단계] 정적 Plist 스크립트**: [validate_version.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/validate_version.sh)에 Plist 버디(`PlistBuddy`) 검증 추가.
    - *검증 명령어*: `/usr/libexec/PlistBuddy -c "Print :UIFileSharingEnabled" Info.plist` 및 `LSSupportsOpeningDocumentsInPlace` 가 `true` 인지 셸 스크립트 게이트 검사.
  - **[2단계] iPad 실기기 수동 검증**: connected iPad에서 Taption 기동 후 홈 화면으로 나가 iOS 파일(Files) 앱을 실행하여 `내 iPad > Taption` 디렉토리가 생성되는지, 그 안에 `.assets` 및 `project` 가 올바르게 탐색 및 복사되는지 눈으로 직접 확인하는 기기 실기기 proof.

---

## Defer (보류 및 향후 과제)
- **임시 폴더 Pruning 스크립트**: Documents 하위로 마이그레이션된 `TaptionTemporaryWorkspace`가 실기기 용량 부족 크래시를 유발하지 않도록 앱 기동 시 7일이 지난 임시 파일들을 일괄 자동 제거하는 `cleanupExpiredTempFiles()` 설계안 도입.

---

## 덱스 확인 포인트 (DEX_REVIEW_POINT)
1. **Mock VAD Loader 도입 여부**: 유닛 테스트 상에서 Mock VAD 스레드를 강제 대기(sleep)시킬 수 있도록 `ContentViewModel` 이니셜라이저에 VAD 로더 주입 경로를 확장할지 여부 결정.
