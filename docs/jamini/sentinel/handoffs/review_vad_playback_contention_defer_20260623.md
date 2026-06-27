DEX_REVIEW_READY
역할: 유진, 한결
범위: Deferring VAD extraction task during video playback to resolve CPU contention and ProMotion rendering hitches
읽은 파일: [ContentViewModel+Waveform.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Waveform.swift), [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
결론: ADOPT

findings:
- **재생 중인 상태에서 VAD 연산 즉시 시작**:
  - `ContentViewModel+Waveform.swift`의 `startWaveformSpeechRegionLoad`는 미디어 오픈 및 설정 갱신 시점에 호출되나, 현재 미디어가 재생 중(`isPlaying == true`)인지 여부를 확인하지 않고 CPU 집중적인 `AudioSpeechRegionExtractor` 백그라운드 작업을 즉시 실행합니다.
- **CPU 경합으로 인한 ProMotion 프레임 드랍(Hitch)**:
  - VAD 추출은 오디오 트랙 디코딩 및 신호 처리가 실시간으로 이루어져 CPU 코어 점유율이 일시적으로 매우 높아지는 무거운 작업입니다.
  - 재생 렌더링 루프와 백그라운드 디코딩 스레드가 코어를 경쟁하면서, ProMotion(120Hz) 화면 갱신 프레임 레이트가 순간적으로 폭락하거나 비디오/오디오 스트리밍이 틱 단위로 튀는 렌더링 렉(playback hitch)이 발생합니다.

defer:
- **최소 패치 후보 설계**:
  1. **실행 제어 대기열 도입**: `startWaveformSpeechRegionLoad`가 불렸을 때 만약 `isPlaying == true` 상태라면, 작업을 물리적으로 진행하지 않고 펜딩 상태(`pendingWaveformSpeechRegionRequest`)로 플래그 또는 요청 객체를 구조적으로 백업해 둡니다.
  2. **일시정지(Pause) 시점에 자동 재로드**: `ContentViewModel+Playback.swift` 혹은 `isPlaying` 프로퍼티의 observer 등을 통해 비디오 재생이 멈추는 시점(`isPlaying == false`)을 트리거 삼아, 대기 중이던 VAD extraction 작업을 `TaskPriority.utility` 이하의 안전한 백그라운드 스레드에서 백컴파일하도록 제어 로직을 보강합니다.

덱스 확인 포인트:
- 비디오가 재생되는 동안 VAD 추출이 트리거되는 상황(예: 재생 도중 설정에서 VAD 활성화로 토글)에서, 재생이 멈추기 전까지 디버그 로그 상 `waveform_speech_region_load_started`가 즉시 시작되지 않고 펜딩되는지 점검해야 합니다.
