# DEX_REVIEW_READY

## 역할
서린 (QA / False confidence / Fixture truth)

## 범위
Whisper_STT.md item 1 Small-model feasibility

## 읽은 파일
- [docs/speech_stt/Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)

## 결론
Taption 앱 내 온디바이스(on-device) 음성 자막 인식 기능을 위해 **WhisperKit Small Multilingual Runtime**을 연동하기 전, SPM 패키지 충돌 위험성 및 실기기(Real-device) 자원 부족, 타임스탬프 왜곡 등 **거짓 확신(False confidence) 리스크**를 QA 관점에서 다각도로 도출했습니다. 이를 방어하기 위한 가장 싸고 명확한 **검증 게이트(Cheapest verification gates)**를 제시합니다.

---

## findings

### 1. Xcode SwiftPM/Package Constraints & Conflict Risk (패키지 제약 충족 위험)
* **transformers & swift-argument-parser 의존성 충돌**:
  * WhisperKit(Argmax)은 내부적으로 `huggingface/swift-transformers` 및 Apple의 오픈소스 유틸리티(`swift-argument-parser`, `swift-collections`)에 강하게 의존하고 있습니다.
  * Taption 내의 타 패키지(예: `GoogleMobileAds`, `SwiftVLC`)가 요구하는 collections/argument-parser의 메이저 버전 조건과 상호 충돌(Version resolution conflict)하여 Xcode SPM Resolve가 깨지거나, 빌드 시 중복 기호(Duplicate symbols) 컴파일 에러를 낼 위험이 있습니다.
* **최소 iOS Deployment Target 불일치**:
  * WhisperKit 최신 릴리즈가 Core ML 최적화 명령어를 활용하기 위해 `iOS 18.0`을 요구할 수 있으며, HuggingFace transformers 빌드 시 특정 C++ 컴파일 옵션이 Xcode 16.x 툴체인 버전과 불일치할 가능성이 큽니다.

### 2. WhisperKit Small Model 도입 시의 거짓 확신(False-confidence) 리스크
* **Neural Engine 컴파일 에러 및 CPU Fallback**:
  * 시뮬레이터 환경에서는 테스트가 100% 통과(Pass)하여도, 실제 구형 기기(A14/A15 칩셋 이하)에 모델 로드 시 Core ML 컴파일러 에러가 발생하여 조용히 CPU로 연산 가속이 폴백(CPU fallback)될 수 있습니다.
  * CPU 폴백 시 Real-Time Factor(RTF)가 1.5를 초과하여, 30초 길이의 영상을 인식하는 데 45초 이상 소요되는 성능 대참사가 발생합니다.
* **한국어(Multilingual) 타임스탬프 정밀도 저하 (Timing Drift)**:
  * Small multilingual 등급의 모델은 한국어 등 다국어 음성 데이터에서 단어 단위 타임스탬프(Word-level timestamps)의 정합성이 뭉개지는 한계가 뚜렷합니다.
  * 단어의 끝 지점이 뒤로 밀리거나, 묵음 구간인데도 이전 자막이 계속 켜져 있어 자막 패키징 스펙(`maxCPS: 12`, `wordGapBreakSec: 0.65`)을 강제로 무너뜨리는 가짜 자막이 생성될 리스크가 높습니다.
* **Jetsam Crash (OOM) 위험**:
  * ASR(Automatic Speech Recognition) 런타임 구동을 위해 Small 모델 가중치를 RAM에 올릴 때 약 300~500MB 이상의 메모리 스파이크가 발생합니다.
  * 메인 에디터 화면의 AVPlayer 비디오 캐시와 UI 렌더링 윈도우 메모리가 한계에 달한 상황에서 모델 로드가 중첩되면, OS가 앱을 가차 없이 강제 종료시킵니다.

### 3. focused Proof Gaps (검증 격차)
* **Progressive UI / User edit 충돌**:
  * 백그라운드 스레드에서 인식된 결과가 `applySpeechAutoCaptionSegments`를 통해 순차 덮어쓰기될 때, 사용자가 수동 편집 중인 자막 행(`user_edited` 상태)이 보호되지 않고 ASR 업데이트로 인해 유실되는 정합성 테스트 격차가 존재합니다.
* **네트워크 끊김 및 Checksum 실패 복구**:
  * 모델 다운로드 중 와이파이 단절 시 부분 아티팩트가 로컬 디스크에 깨진 채 남는 경우, Checksum 검증 실패 후 이를 자동 롤백 및 삭제하고 재다운로드하는 예외 예방 경로 검증이 부재합니다.

---

## Accept/Defer Risks

* **Accept (수용 가능한 리스크)**:
  * **초기 다운로드 대기 시간**: 사용자가 최초 ASR 기능 실행 시 수백 MB 크기의 모델을 받아야 하므로 첫 구동 지연은 수용합니다.
* **Defer (보류해야 할 리스크)**:
  * **Ensemble mode (Optional High-Tier Mode)**: 2개 이상의 모델을 병렬/순차 구동하는 앙상블 모드(`STT1 + STT2 + VAD`)는 메모리/발열 제어가 극도로 어려우므로, 싱글 모델(Small) 런타임의 실기기 RTF 및 메모리 누수 증명이 끝날 때까지 도입을 연기해야 합니다.

---

## Cheapest Verification Gates (저비용 검증 게이트)

### [ ] SPM Resolve & Empty target build (0원)
* **검증 내용**: Taption Workspace에 WhisperKit 의존성을 추가하고 SPM Resolve 및 Dummy Target 컴파일을 통해 타 패키지 버전과의 의존성 충돌 여부를 1차 필터링합니다.

### [ ] AVAudioEngine / AVAssetReader PCM Mono extraction focused test
* **검증 내용**: `AVAssetReader`를 이용해 다양한 오디오 포맷에서 Whisper 입력을 위한 `16kHz PCM mono WAV`를 누수 없이 안전하게 추출하는 단독 헬퍼 유닛 테스트를 구성합니다.

### [ ] Real-device Model Load & RTF Benchmark Test
* **검증 내용**: 실기기(iPad/iPhone)에서 test harness를 통해 Small Multilingual 모델을 Neural Engine에 로드할 때 소요되는 밀리초(ms) 및 CPU/Memory Peak를 로깅하고, 10초 분량 샘플 오디오의 ASR 실행 후 RTF가 0.4 이하(10초 음성 변환에 4초 이하 소요)로 유지되는지 확인합니다.
