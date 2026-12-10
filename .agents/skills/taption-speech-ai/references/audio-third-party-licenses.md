# VAD and audio third-party license boundary

이 문서는 현재 출시 코드에 실제로 링크된 VAD·오디오 third-party 경계와, 그 경계를
유지하기 위해 지켜야 할 notice 규칙을 서술한다. 후보 비교와 backend 선택은 종결됐고
(standalone WebRTC-family BSD VAD 고정) 그 이력은 Git에 있다.

## 현재 링크된 경계 (코드 대조)

- **standalone VAD:** `ios/Packages/TaptionVADRuntime/`으로 vendored 된
  WebRTC-family BSD VAD subset. 패키지의 narrow C bridge/Swift detector facade와
  앱의 `VoiceInputWebRTCVAD.swift` adapter가 연결하며 full WebRTC stack은 가져오지
  않는다.
  - upstream `dpirch/libfvad` commit
    `532ab666c20d3cfda38bca63abbb0f152706c369` (`v1.0-14-g532ab66`)와 vendored
    payload SHA-256은 `libfvad/SOURCE.md`에 pin한다.
  - detector label `WebRTC VAD (BSD)`, 기본 aggressiveness mode `2`, 기본 frame window
    `20ms`, 지원 sample rate `8000/16000/32000/48000`
    (`VoiceInputWebRTCVADBackend`). 값의 진실은 코드이며 여기 수치는 참고다.
  - live microphone path(`VoiceInputLiveVADCapture.swift`)와 미디어 파일 path
    (`ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift`,
    `AudioWaveformExtractor.swift`)가 같은 `VoiceInputWebRTCVADStream`과
    `WaveformVADSensitivitySettings` 프레이밍을 공유한다.
- **WebRTC Audio Processing Module:** `ios/ThirdParty/WebRTCAPM/`
  (`TaptionWebRTCAPM.xcframework`, upstream `webrtc-audio-processing` `v2.1`,
  commit `846fe90a289f58b7c9303a635142aa2c7caa93e5`, 바이너리 SHA-256은
  `ios/ThirdParty/WebRTCAPM/SOURCE.md`에 pin). Swift 래퍼는
  `ios/Taption/Core/Release/Speech/WebRTCAPMNoiseSuppressor.swift`이고 VAD 분석 입력
  전처리(노이즈 감소)에만 opt-in으로 쓰인다(원본 오디오 미변경). 사용자 표면은
  `Noise Reduction (WebRTC APM)`(`AppUIStrings`, `WaveformVADRunPopupView`, Help).
  - 라이선스 범위: WebRTC BSD + PATENTS, Abseil Apache-2.0, APM 내부에 포함된 upstream
    RNNoise RNN VAD 코드/가중치의 BSD notice. 즉 packaged 오디오 third-party 경계는
    VAD 하나가 아니라 둘이며, 유료·클로즈드소스 배포 판정은 동일(BSD/Apache-2.0,
    copyleft 없음)하다.
- **선택형 화자 인식:** `FluidAudio` 0.18.6
  (commit `c95fd7a2b744a70d6c58631093d5b6f8eabc81cd`, Apache-2.0)와
  `FluidInference/speaker-diarization-coreml` revision
  `1ed7a662fdc7109e36d822db793ee6eebdaf8594`(CC BY 4.0)을 사용한다.
  내장 음향 엔진은 first-party이고 다운로드가 없으며, 선택형 모델 가중치는 사용자가
  해당 엔진을 선택한 뒤에만 다운로드된다. 앱은 파일별 크기·SHA-256 manifest를 검증한
  뒤에만 FluidAudio에 로컬 경로를 넘긴다.
- **선택형 음성 인식 엔진 Cohere Transcribe (베타, `CTR1208A03`):** 같은
  `FluidAudio` 0.18.6의 `CoherePipeline`(Apache-2.0)으로 실행한다. 가중치는
  `FluidInference/cohere-transcribe-2.0-nano-coreml` revision
  `e662d2c9cf781c4a6303f023d99999e8acfcbe87`의 `q8`(529,794,507 bytes)와
  `FluidInference/cohere-transcribe-2.0-coreml` revision
  `3e9a4f2e3a86282173b26554533434beae79d29e`의 `f16`(4,255,175,806 bytes)이며,
  두 변환본과 원본 `CohereLabs/cohere-transcribe-2.0(-nano)` 모두 모델 카드
  표기 Apache-2.0, 접근 제한(gated) 없음(2026-12-08 메타데이터 확인). 앱에
  번들하지 않고 사용자가 모델을 고른 뒤에만 내려받으며, 파일별 크기·SHA-256
  manifest 검증 뒤에만 SDK에 로컬 경로를 넘긴다. FluidAudio는 `Diarizer`
  trait만 켠다: 기본 trait의 `TTS`는 espeak-ng 유래 GPL-3.0 데이터
  (`LuxTtsG2pResources`)를 번들하므로 켜면 안 된다.

## 유지해야 할 notice 규칙

- vendored 소스 트리에는 `LICENSE` + `PATENTS` + `AUTHORS`를 함께 보존한다
  (libfvad 트리에 3개 모두 존재).
- 앱 번들 동봉 notice: `ios/Taption/Resources/ThirdPartyNotices/`의
  `libfvad-BSD-3-Clause.txt`, `libfvad-PATENTS.txt`(libfvad) 및
  `WebRTCAPM-LICENSE.txt`, `WebRTCAPM-PATENTS.txt`, `WebRTCAPM-Abseil-LICENSE.txt`,
  `WebRTCAPM-RNNoise-LICENSE.txt`(APM 4종). `AUTHORS`는 소스 트리 보존만.
- 선택형 화자 인식 notice:
  `FluidAudio-Apache-2.0.txt`, `FluidAudio-fastcluster-BSD-2-Clause.txt`,
  `FluidAudio-VBx-Apache-2.0.txt`와
  `FluidInference-Speaker-Diarization-CC-BY-4.0.txt`. 후자는 모델 출처,
  고정 revision, 변환 주체와 CC BY 4.0 원문을 함께 보존한다.
- 선택형 Cohere Transcribe notice: `Cohere-Transcribe-Apache-2.0.txt`
  (모델 출처, 고정 revision 두 개, 원본·변환 주체, Apache-2.0 원문).
- 릴리즈 게이트 `ios/Scripts/audit_software_codec_release_gate.py`가 notice 파일 존재를
  검사한다. 새 오디오 third-party를 추가하면 notice 파일과 이 게이트를 함께 갱신한다.
- 새 backend를 검토할 때는 코드 라이선스와 모델 가중치 라이선스를 **각각** 확인하고 출처
  URL을 기록한다. GPL/AGPL은 불가, LGPL은 오너 승인 없이는 불가.

## 책임 경계

- VAD는 `speech / non-speech` frame decision만 낸다. hangover/smoothing, 최소 segment
  길이, merge/split, `SubtitleSegment` 생성, Apple Speech session handoff는 Swift owner
  (`ios/Taption/Core/Release/Speech/`)가 처리한다.
- UI는 raw VAD frame loop를 소유하지 않고, `ContentViewModel`은 최종 boundary 결과와
  transcription 결과만 받는다.

## 패키지 경계

- vendored source, native handle과 frame decision은 `TaptionVADRuntime`이
  소유합니다. AVAudio 변환, frame buffering, hangover/smoothing, segment 조립,
  project/STT/UI 연결은 앱 adapter가 계속 소유합니다.

## 참고 소스

- WebRTC software license: [webrtc.github.io/webrtc-org/license/software](https://webrtc.github.io/webrtc-org/license/software/)
- WebRTC patents grant: [webrtc.github.io/webrtc-org/license/additional-ip-grant](https://webrtc.github.io/webrtc-org/license/additional-ip-grant/)
- `libfvad` repository: [github.com/dpirch/libfvad](https://github.com/dpirch/libfvad)
- `libfvad` public header: [github.com/dpirch/libfvad/blob/master/include/fvad.h](https://github.com/dpirch/libfvad/blob/master/include/fvad.h)
- `FluidAudio` v0.18.6 license:
  [github.com/FluidInference/FluidAudio/blob/v0.18.6/LICENSE](https://github.com/FluidInference/FluidAudio/blob/v0.18.6/LICENSE)
- FluidInference speaker-diarization Core ML model card:
  [huggingface.co/FluidInference/speaker-diarization-coreml](https://huggingface.co/FluidInference/speaker-diarization-coreml)
- CC BY 4.0 legal code:
  [creativecommons.org/licenses/by/4.0/legalcode.en](https://creativecommons.org/licenses/by/4.0/legalcode.en)
