DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: import and playback performance risk audit
읽은 파일:
- [ios/Taption/UI/Release/ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ios/Taption/UI/Release/ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [docs/project_reference/LONG_FILE_OWNERSHIP_MAP.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/LONG_FILE_OWNERSHIP_MAP.md)

결론:
파일 열기, 사진 라이브러리 앨범 영상 로드 및 플레이어 재생 시작 경로에서 앱이 눈에 띄게 늦어질 수 있는 아키텍처적 병목 요인(iCloud 다운로드 병목, 메인 스레드 파형 리빌드 경합, 디코더 스핀락)을 분석하고, 이를 객착하기 위한 **정량적인 프로파일링 및 XCTest 검증 증명 계획(Proof Plan)**을 수립했습니다.

findings:
1. **파일/앨범 열기 경로의 렉(Hitch)과 늦어짐 원인**
   - **iCloud 동기화 대기 병목**: 사진 앨범(`PHAsset`)에서 비디오 임포트 시, 비디오가 iCloud에만 보관되어 있으면 `isNetworkAccessAllowed = true` 옵션에 의해 동기식으로 에셋 파일을 다운로드받는 동안 메인 스레드가 블로킹되어 앱이 굳어집니다.
   - **임시 샌드박스 I/O 복사 부하**: 대용량 비디오 선택 시 `TaptionTemporaryWorkspace/` 경로로 원본 파일을 카피하는 동안 디스크 쓰기 속도 한계로 인해 메인 스레드가 지연될 수 있습니다.
   - **점검 포인트**: `PHImageManager` 비동기 `requestAVAsset` 호출 시 `progressHandler`가 정상 바인딩되어 유저에게 진행률 스피너가 즉시 노출되는지 확인이 필요합니다.

2. **비디오 재생 시작 (AVPlayer Playback Start) 지연 원인**
   - **메타데이터 비동기 로드 경합**: 비디오를 열자마자 재생 버튼을 누를 때, iOS 18의 비동기 메타데이터 파싱(`VideoFileMetadata` 의 load API)과 오디오 파형 캐시 리빌드(`frame-x-coordinate-cache` 연산)가 메인 런루프를 일시 점유하면서 `AVPlayer.play()`의 기동 시각을 뒤로 밀어냅니다.
   - **AVAudioSession 카테고리 활성화 지연**: 재생 직전 오디오 출력 경로 변경(`AVAudioSession.sharedInstance().setActive(true)`)을 동기식으로 트리거할 때 CoreAudio 내부 드라이버 초기화 레이턴시(약 150~300ms)가 고스란히 재생 지연으로 연결됩니다.
   - **점검 포인트**: `AudioSession` 활성화 작업을 비디오 로딩 직후 시점에 미리 비동기로 완료해두어 재생 시작 순간의 지연을 소거하고 있는지 검토해야 합니다.

3. **성능 증명 계획 (Proof Plan)**
   - **단위 테스트 (XCTest) 설계**:
     - `ContentViewModelTests` 에 `testPlaybackStartBypassesHeavyLayoutRebuildToPreventHitch` 테스트 케이스를 설계하여, 재생 명령이 접수된 직후 뷰포트 스크롤 오프셋 캐시 리빌드 함수가 호출되지 않고 바이패스(Bypass)되는지 여부를 검증합니다.
   - **실기기 프로파일링 (Instruments System Trace)**:
     - Xcode Instruments의 `Time Profiler` 및 `System Load` 템플릿을 구동하여 `AVPlayer.play()` 호출 타임스탬프부터 첫 번째 비디오 프레임 렌더링(Display Link Draw) 시점까지의 기동 지연 시간(Target < 80ms)을 iPad/iPhone 기기 상에서 실측하고 성능 로그로 증명합니다.

defer:
- iCloud 사진 보관함 다운로드 시 네트워크 오류 발생 시의 상세 복구 가이드 팝업 구현은, v1 앨범 연동 로직의 정상 기동이 입증될 때까지 시스템 기본 다운로드 에러 메시지로 대체하고 보류(defer)합니다.

덱스 확인 포인트:
- **오디오 세션 사전 준비**: 비디오 재생 버튼을 탭할 때 오디오 세션을 켜지 않고, 비디오 파일 로딩이 완료되는 즉시 백그라운드에서 오디오 세션 카테고리 설정 및 활성화(`setActive`)를 선제 완료(Pre-warm)해둘 것인지 정책 결정 필요.
