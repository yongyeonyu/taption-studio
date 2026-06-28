DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: Whisper_STT progressive recognition item, changed commits 71e1844e/c6768a38, proof gaps
읽은 파일:
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [WhisperKitRecognitionRuntime.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
- [ContentViewModel+SubtitleSegmentEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift)
- [ContentViewModelTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UI/ContentViewModelTests.swift)
- [WhisperRecognitionSkeletonTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/Speech/WhisperRecognitionSkeletonTests.swift)

결론:
Whisper Kit Progressive Recognition의 기능 구조 및 시뮬레이터 Proof 결과를 분석한 결과, 기능의 기본 뼈대는 잘 동작하지만 실기기 출시(First Release Ship) 관점에서 심각한 **사용자 편집 데이터 유실(Overwrite) 리스크** 및 **성능/반응성 검증 공백(Proof Gap)**을 확인했습니다. 시뮬레이터 0-drop/103초 완료 결과에 의존하여 완료 상태로 최종 판정하는 것은 매우 위험하며(False Confidence), 후속 보완 및 실기기 물리 검증 게이트를 충족해야 합니다.

findings:
### 1. 사용자 편집(User-Edited) Overwrite 보호 규칙 누락 리스크
- **타이밍 편집 보호 누락**: `ContentViewModel+SubtitleSegmentEdit.swift`에서 `markWhisperProgressiveSegmentEditedIfNeeded(segmentID:)` 함수는 **오직 텍스트 편집(`updateSubtitleText`) 시에만 호출**됩니다.
  - 사용자가 자막 경계를 드래그하여 조절하거나(`SubtitleBoundaryDragging`), 자막을 이동하거나, 자막을 나누는(Split/Slice) 등의 **타이밍 수정 작업을 수행하더라도 해당 자막은 보호 대상(`whisperProgressiveProtectedRanges`)에 등록되지 않습니다.**
  - 이로 인해, 후속 윈도우 인식이나 지연 도착(Late Arrival) 패킷이 업데이트될 때 사용자의 정밀 타이밍 수정 내역이 WhisperKit 머신 자막으로 **강제 Overwrite되어 유실**됩니다.
- **보호 범위의 고정(Static Range) 문제**: 텍스트 편집 시점에 `whisperProgressiveProtectedRanges`에 등록되는 범위는 `segment.start`와 `segment.end` 고정 범위입니다. 만약 사용자가 텍스트를 편집한 후 타이밍(Start/End)을 추가로 수정하면, 보호된 범위와 실제 자막 범위에 불일치가 발생합니다. 이 경우 새로운 스냅샷에서 수정된 실제 범위와 겹치지 않는 부분에 자막이 중복 생성되거나 오작동할 수 있습니다.

### 2. 시뮬레이터 검증의 한계 (Simulator Proof Limits)
- **자원 경합 및 메모리(Jetsam) 리스크**: macOS 시뮬레이터에서는 ANE(Apple Neural Engine)와 오디오 디코더/AssetReader, AVPlayer가 매우 넉넉한 CPU 및 메모리 대역폭을 공유합니다. 반면, 실기기(특히 저사양 iPad)에서는 WhisperKit 모델 로딩 및 ANE 연산이 매우 높은 전력/메모리를 사용하여 **앱 메모리 고갈 크래시(Jetsam)**나 극심한 쓰레드 블로킹을 유발할 수 있습니다.
- **백그라운드 서스펜션 미해결**: Progressive 인식 중 사용자가 화면을 전환하거나 잠금 상태로 가도 시뮬레이터는 태스크를 계속 수행합니다. 실기기에서는 iOS 수명 주기에 의해 CoreML 및 AVAssetReader 백그라운드 태스크가 **일시 중지/취소(Eviction)**되는데, 현재 구현에는 복구 및 재개(Resume) 메커니즘이 없습니다.

### 3. Playback / Scrubbing / Edit 반응성 Proof Gap
- **동작 성능 데이터 없음**: 시뮬레이터 증거 자료에는 백그라운드 인식 진행 중 사용자가 재생(`isPlaying=true`)을 유지하거나 스크럽(Scrubbing), 터치 위젯을 드래그 조작할 때 발생하는 **Hitch Rate(화면 끊김) 및 Touch Jitter 메트릭**이 전혀 수집되지 않았습니다. 실기기 ProMotion 120Hz 환경에서 드랍 프레임 검증이 필요합니다.

### 4. 실기기(Real iPad/iPhone) 로그 부재
- 현재 `WhisperProgressiveProof` 디렉토리 하위의 실기기 이력은 기기 잠금 상태(`device-lock-state`)로 인해 실제 Progressive 동작 로그가 비어 있습니다. Simulator proof의 한계가 명확하므로 반드시 **물리 실기기 설치 후 interactive test 및 iCloud log pass** 검증을 완료하고 final gate를 통과해야 완료라고 주장할 수 있습니다.

defer:
- 사용자 자막 경계 변경, 이동, 나누기 등 모든 자막 수정 동작 시 `markWhisperProgressiveSegmentEditedIfNeeded`를 연동하는 후속 패치.
- 백그라운드 런타임 suspend/resume 처리 및 Jetsam 방지를 위한 ANE 캐시 라이프사이클 튜닝.

덱스 확인 포인트:
- [ContentViewModel+SubtitleSegmentEdit.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift#L44) 외에 자막 타이밍 및 세그먼트 조작부 전체에 protection hook이 누락된 점.
- 실기기 테스트 시 lock state가 아닌 unlock 상태의 기기에서 progressive-proof jsonl을 생성하여 event completion을 확인해야 하는 점.
