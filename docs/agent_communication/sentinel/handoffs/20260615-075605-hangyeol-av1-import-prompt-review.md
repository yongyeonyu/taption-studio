DEX_REVIEW_READY
역할: 한결
범위: AV1 import prompt and SW-path deletion
읽은 파일:
- ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift
- ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift
- ios/Taption/Core/Release/Media/VideoPlaybackCodecRegistration.swift
결론:
- AV1 비디오의 소프트웨어 재생(libVLC 경로)은 제거되었으며, 비디오 파일 임포트 단계에서 HEVC(H.265) 트랜스코딩 얼럿 팝업으로 분기하는 구조가 확실하게 설계되었습니다.
- 사용자가 트랜스코딩을 취소해도 기존에 열려 있는 미디어/자막 세션이 훼손되거나 닫히지 않고 그대로 유지됩니다.

findings:
1. **임포트 전 단계 분기**: `ContentViewModel+MediaOpen.swift` 내 `detectAV1Codec`를 통해 비디오 재생 에셋 적재 및 화면 렌더링 전 단계에서 사전에 코덱을 검사하여 AV1 트랜스코딩 알림 팝업 상태(`av1TranscodingPrompt`)로 분기 처리합니다.
2. **세션 파괴 방지**: 얼럿 팝업 노출 및 취소(`cancelAV1Transcoding()`) 시점에 비디오 에셋과 자막 모델을 파괴하는 `openLoadedMedia`의 `openDirectVideo()` 호출을 트리거하지 않으므로, 이미 로드되어 있는 비디오 에셋의 작업 상태가 안전하게 보호됩니다.
3. **원본 메타데이터 보존**: `BurnedSubtitleVideoEncodingPolicy.hevcPresetCandidates`와 `VideoComposition` 프로필 생성을 적용하여 원본 비디오 해상도(Width/Height), 회전 각도(Orientation) 및 프레임 레이트(Frame Rate)를 최대한 정밀하게 매핑 및 보존합니다.
4. **소프트웨어 재생 비활성화**: VLC 기반 재생 제어 파일(`AV1SoftwarePlaybackController.swift` 등)이 코드베이스에서 영구 삭제되었으므로, 오인입 및 소프트웨어 렌더러 오작동 우려가 완전히 배제되었습니다.

defer:
- 트랜스코딩 진행 중 앱 백그라운드 전환 시 세션 일시 정지 및 취소 라이프사이클 동작 검토

덱스 확인 포인트:
- `detectAV1Codec`이 `skipAV1Prompt` 조건이나 테스트 실행 모드에서 안전하게 바이패스되는지, 그리고 SwiftVLC 연관 패키지 종속성 제거 후 컴파일이 잘 유지되는지 검수 바랍니다.
