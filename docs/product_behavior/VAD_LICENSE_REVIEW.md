# VAD 라이선스 검토

## 목적
- Phase 9 `VAD 후보 라이선스 검토: BSD 계열 WebRTC VAD 우선` action item의 결론과, 그 결론에 따라 현재 repo에 실제로 들어간 vendored backend 경계를 문서로 고정한다.
- 이 문서는 단순 구현 메모가 아니라, 현재 live VAD path와 이후 유지해야 할 라이선스/notice 범위를 함께 설명하는 기준 문서다.
- 목표는 iPad/iPhone 앱의 현재 detector 상태를 솔직하게 기록하면서, future cleanup이나 backend tuning이 있어도 packaged third-party VAD 경계가 넓어지지 않게 하는 것이다.

## 현재 repo 기준
- 현재 모바일 앱은 하단 `Voice` 메뉴로 임시 경계를 만들고, 선택된 `Voice input pending` placeholder에 live Apple Speech 입력을 채울 수 있다.
- 현재 모바일 repo 안에는 `ios/Taption/Core/Release/Speech/ThirdParty/libfvad/`로 vendored 된 standalone WebRTC-family BSD VAD subset이 있고, `VoiceInputWebRTCVADBridge.h/.c`와 `VoiceInputWebRTCVAD.swift`가 그 경계를 감싼다.
- 현재 live microphone path는 `VoiceInputLiveVADCapture.swift`가 microphone PCM을 mono `int16`로 변환한 뒤 `WebRTC VAD (BSD)` frame decisions를 speech segment로 조립하고, stop 시점의 Apple Speech on-device file transcription 결과를 기존 subtitle insertion seam으로 넘긴다.
- 데스크탑 기준 repo `/Users/u_mo_c/Downloads/ai_subtitle_studio`는 `core/audio/vad_backend_router.py` 기준으로 `ten_vad`와 `silero`를 사용한다.
- 모바일은 데스크탑의 backend choice를 그대로 복제할 필요는 없고, iOS packaging/runtime 단순성이 더 중요한 첫 도입 경로를 선택한다.

## 검토한 후보

### 1. Upstream WebRTC VAD
- 장점:
  - 공식 WebRTC software license는 BSD 3-clause 계열이며, 별도 `PATENTS` 추가 권리 문서가 있다.
  - 신경망 모델 없이 작은 DSP-style VAD라서 iOS 앱 안에 좁게 넣기 쉽다.
  - 음성 구간 검출만 담당시키고, 이후 segment smoothing/assembly는 Swift 쪽에서 계속 제어할 수 있다.
- 주의:
  - 전체 WebRTC stack을 가져오면 모바일 앱 범위에 비해 너무 무겁다.
  - 따라서 first pass는 full WebRTC integration이 아니라 최소 VAD subset vendoring 쪽이 맞다.

### 2. `libfvad`
- 장점:
  - WebRTC VAD engine을 standalone C library로 분리한 repo라 iOS/Xcode vendoring mental model과 잘 맞는다.
  - GitHub repo에 `LICENSE`와 `PATENTS`가 함께 있어 배포 시 챙겨야 할 문서 경계를 미리 확인하기 쉽다.
  - 공개 header 기준으로 sample rate, frame length, aggressiveness mode 제약이 명확하다.
- 주의:
  - 공개 release가 오래되었고 maintenance freshness가 높아 보이지는 않는다.
  - 그래서 앱에 바로 외부 패키지 dependency로 묶기보다, upstream WebRTC VAD와 호환되는 최소 C subset reference로 보는 편이 안전하다.

### 3. 데스크탑 `silero` / `ten_vad`
- 현재 데스크탑 앱 reference로는 중요하지만, 모바일 first pass 후보로는 우선순위를 낮춘다.
- 이유:
  - 이 iOS repo의 현재 speech path는 Apple Speech 중심이고, 작은 boundary detector만 먼저 넣는 편이 packaging/runtime 복잡도를 낮춘다.
  - 이번 action item도 처음부터 `BSD 계열 WebRTC VAD 우선`을 명시하고 있다.

## 결정
- 모바일 first VAD 후보는 standalone WebRTC-family BSD VAD로 고정한다.
- 현재 live detector 구현도 이 결정을 따르며, full WebRTC stack이 아니라 `libfvad` 계열의 최소 C subset vendoring으로 들어가 있다.
- 구현은 계속 full WebRTC stack을 끌어오지 않고, 지금처럼 최소 C subset 또는 같은 라이선스 조건의 upstream subset vendoring을 우선한다.
- 소스 포함 시에는 BSD 3-clause `LICENSE` notice와 `PATENTS` notice, 그리고 현재 repo처럼 `AUTHORS`까지 함께 보존하는 것을 기본 규칙으로 둔다.
- 데스크탑 `silero` / `ten_vad` parity보다 iOS integration simplicity와 reviewability를 우선한다.

## 구현 제약 메모
- `libfvad` header 기준 public API 제약은 다음 범위로 본다.
  - input: mono `int16` PCM
  - sample rate: `8000`, `16000`, `32000`, `48000`
  - frame window: `10ms`, `20ms`, `30ms`
  - aggressiveness mode: `0...3`
- 실제 subtitle segment 생성은 VAD가 직접 하지 않는다.
- VAD는 `speech / non-speech` frame decision만 내고, 아래는 Swift owner에서 처리한다.
  - hangover / smoothing
  - minimum segment duration
  - merge/split heuristics
  - `SubtitleSegment` 생성
  - Apple Speech session handoff

## 모바일 owner 경계
- 현재 owner는 `ios/Taption/Core/Release/Speech/` 하위 seam이다(구 추천: `Core/Speech` 또는 별도 `Core/Audio` 경계).
- UI는 raw VAD frame loop를 직접 소유하지 않는다.
- `ContentViewModel`은 최종 boundary result와 speech transcription 결과만 받는다.
- 첫 구현 목표는 `record -> VAD segment -> STT -> SubtitleSegment` 연결이지, 데스크탑처럼 다중 VAD backend를 추상화하는 것이 아니다.
- 현재 repo는 이 목표를 standalone BSD WebRTC-family 경로로 이미 충족했다. 이후 follow-up은 backend 교체가 아니라 tuning, cleanup, 또는 App Store release owner work 쪽이다.

## 아직 미확정인 것
- 정확히 어떤 upstream snapshot을 vendor할지
- vendored source를 계속 Xcode target source로 둘지, future cleanup 시 Swift package로 정리할지
- 기본 aggressiveness mode
- live microphone path와 existing media-file path를 같은 framing pipeline으로 합칠지

## 참고 소스
- Official WebRTC software license: [webrtc.github.io/webrtc-org/license/software](https://webrtc.github.io/webrtc-org/license/software/)
- Official WebRTC patents grant: [webrtc.github.io/webrtc-org/license/additional-ip-grant](https://webrtc.github.io/webrtc-org/license/additional-ip-grant/)
- `libfvad` repository: [github.com/dpirch/libfvad](https://github.com/dpirch/libfvad)
- `libfvad` public header: [github.com/dpirch/libfvad/blob/master/include/fvad.h](https://github.com/dpirch/libfvad/blob/master/include/fvad.h)
