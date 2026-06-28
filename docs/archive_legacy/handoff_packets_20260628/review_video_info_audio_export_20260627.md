DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: video info popup + subtitle export audio action item
읽은 파일:
- [docs/planning_queue/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ios/Taption/Core/Beta/Export/AVAssetExportSessionFeasibility.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Beta/Export/AVAssetExportSessionFeasibility.swift)
- [ios/Taption/Core/Release/Media/VideoFileMetadata.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/VideoFileMetadata.swift)
- [ios/Taption/Core/Release/Media/VideoPresentationState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/VideoPresentationState.swift)

결론:
자막 영상 내보내기 시 원본 음성 병합 액션 아이템(`subtitle video export includes source audio`)의 이행 상태를 검토한 결과, **무오디오 소스(Muted/Silent Video) 유입 시 composition 빌드 실패 위험**이 식별되었습니다. 또한 비비오 정보 팝업(Video Info Popup)의 비동기 메타데이터 로드 파이프라인에서 발생할 수 있는 **지연 렌더링 유출(False-Confidence Risk)**을 분석하여 Handoff로 보고합니다.

findings:
1. **자막 영상 내보내기 시 원본 음성 병합(Source Audio Integration) 검증**
   - **현황**: `AVAssetExportSessionFeasibility.swift` 내에서 오리지널 비디오의 `audioTrack`을 찾아 `compositionAudioTrack.insertTimeRange`를 구성하는 음성 병합 파이프라인이 코드로 수립되어 있습니다.
   - **QA Skeptical Risk (무음/무오디오 소스 결함)**:
     - 원본 비디오에 오디오 트랙이 아예 존재하지 않는 경우(예: 화면 캡처 영상 등), `composition.addMutableTrack(withMediaType: .audio)` 또는 트랙 삽입 단에서 에러가 발생해 렌더링 연산 자체가 비정상 취소되거나 크래시가 유발될 소지가 있습니다.
     - **대비 설계**: `audioTrackCount == 0` 인 조건에 대해 예외 에러 없이 오디오 병합 시퀀스를 완전히 스킵하고 비디오 트랙 단독으로만 composition을 빌드해 통과시키는 **무오디오 무결성(Silent Video Fallback) 테스트 케이스**가 수립되어야 합니다.

2. **비디오 정보 팝업(Video Info Popup) owner 경로의 False-Confidence Risk**
   - **경로**: `ContentViewModel.openVideoInfo()` 탭 -> `VideoPresentationState`에서 메타데이터 파싱 -> UI 렌더링.
   - **비동기 렌더 유출 위험**:
     - `VideoFileMetadata.swift`가 iOS 18의 비동기 API(`load(.value)`)를 기반으로 백그라운드 스레드에서 메타데이터를 수집하는 동안, 비디오 임포트 완료 직후 유저가 비디오 정보 팝업을 연 즉시에는 파싱이 지연되어 모든 필드가 `loading...` 혹은 `Information not available`로 일시적(또는 영구적)으로 비어 노출될 수 있습니다.
     - 뷰 레이어에서 이 비동기 상태 변화를 Combine 또는 SwiftUI Binding으로 관찰하여 메타데이터 도달 시 UI를 반응형으로 갱신하는 게이팅이 누락되었다면, 팝업이 로드된 상태의 정적 스냅샷으로 고착되는 버그가 초래됩니다.
     - **대비 설계**: 팝업이 열릴 때 메타데이터 로드 완료 플래그(`isVideoLoaded`)를 확인하여, 로딩 중일 때는 명시적으로 `ProgressView` 스피너를 노출해 빈 테이블이 유출되는 것을 차단해야 합니다.

defer:
- 비디오 정보 팝업 내에서 GPS Location 데이터를 리버스 지오코딩하여 실제 지명(예: "서울, 대한민국")으로 파싱해 보여주는 주소 변환 기능은, v1 오프라인 지향 원칙에 따라 static GPS 좌표 표현으로 한정하고 보류(defer)합니다.

덱스 확인 포인트:
- **오디오 합성 코덱 고정**: 자막 버인(Burn-in) 비디오 출력 시 오리지널 오디오 트랙을 별도 인코딩(AAC 48kHz Stereo)할 것인지, 혹은 무손실 passthrough 복사(Passthrough Copy)로 유지할 것인지 트랙 합성 프로파일 결정 필요.
