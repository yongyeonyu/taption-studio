DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State Ownership)
범위: Whisper C04 backend alternatives micro-spike design review
읽은 파일:
- [docs/speech_stt/Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
결론: Whisper STT 백엔드 후보군(`WhisperKit`, `SFSpeechRecognizer`, `SpeechAnalyzer`, `whisper.cpp`, `sherpa`, `vosk`)의 iOS/mobile 이식 타당성을 아키텍처 관점에서 분석하고, 릴리즈/App Review 리스크 및 시뮬레이터-실기기 간의 CPU Fallback 및 타임스탬프 유실로 인한 거짓 확신(False Confidence) 방지책을 마련했습니다.

findings:
1. iOS/mobile micro-spike 실제 구현 가능한 후보
  - **WhisperKit**: 상 (가장 타당함). argmaxinc의 CoreML 모델 다운로드 배포망이 검증되었으며 Apple Silicon ANE(Neural Engine) 가속 효율이 가장 높음.
  - **Apple SFSpeechRecognizer On-Device**: 상. iOS 기본 내장 라이브러리로 바이너리 크기를 아낄 수 있으나, 단어/문장별 정밀 타임스탬프(`supportsTimestamps == false`)가 지원되지 않아 자막 편집기(Taption) 타임라인 정렬에 부적합함.
  - **whisper.cpp**: 중. C++ 기반 빌드/링킹이 복잡하고, CoreML 모델을 매끄럽게 dynamic load 하기 까다로워 모바일에서 CPU Fallback이 빈번하게 일어남.
  - **sherpa-onnx / vosk**: 하. 외부 ONNX Runtime/Vosk 바이너리 빌드 및 링킹 오버헤드가 크고 ANE 가속 적용이 제한적이어서 발열/배터리 리스크가 심각함.

2. Release / App Review / Privacy Risk
  - **App Store 심사**: 모델 파일의 동적 다운로드(`.mlmodelc` 리소스) 자체는 바이너리 실행 코드 다운로드(`downloadsExecutableCode: false`)가 아니므로 통과 가능하나, App Container 외부 임시 폴더에 저장할 시 샌드박스 청소 정책에 의해 파일이 날아갈 수 있어 심사 중 크래시 위험이 있음.
  - **Privacy**: `SFSpeechRecognizer`는 사용자 설정에 따라 음성 데이터가 Apple 서버로 전송될 수 있어 Privacy Policy 고지가 강제되는 반면, 타 오프라인 온디바이스 백엔드는 완전 독립 구동되므로 안전함.

3. False-Confidence Traps (거짓 확신 함정)
  - **CoreML CPU Fallback Trap**: 고성능 macOS 호스트 자원을 공유하는 시뮬레이터에서는 ANE가 동작하지 않고 CPU로 Fallback되어 돌더라도 RTF가 0.1~0.2 수준으로 잘 나와 "성공"으로 오판됨. 그러나 저스펙 iPad/iPhone 실기기에서 CPU Fallback이 나면 RTF가 1.5 이상으로 치솟아 프레임 드롭(Hitch)과 발열이 발생함. (해결책: 단순 RTF 속도뿐만 아니라 `acceleration` 방식이 `core_ml`인지 확인하는 로그를 assert해야 함.)
  - **SFSpeech Dummy Timestamp Trap**: SFSpeech 전사 결과가 텍스트는 완벽하여 성공 판정을 받으나, 내부 단어 단위 타임스탬프가 비어 있어 타임라인상에 30초짜리 거대 단일 자막 블록이 생성되어 뷰포트 레이아웃을 뭉개는 회귀 결함을 감지하기 어려움.

defer:
- Apple SpeechAnalyzer의 iOS 26 전용 native API 이음새 연동 검증은 OS 베타 버전 배포 안정화 이후 스파이크 태스크로 이관하여 보류합니다.

덱스 확인 포인트:
- 동일한 3분 `HeyDealer` 클립을 돌릴 때 비교 검증할 로그 필드 매트릭스:
  - `backend_id`, `model_id`, `real_time_factor` (RTF), `elapsed_sec`, `memory_bytes_peak`, `segment_count`, `acceleration` (CoreML 실가속 여부 검증용)
