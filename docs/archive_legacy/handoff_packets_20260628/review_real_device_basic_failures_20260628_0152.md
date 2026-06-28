DEX_REVIEW_READY
역할: 서린
범위: P0 real-device basic failures: playback progress sampling + video info popup dismissal/edit focus
읽은 파일:
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift#L908-L1019)
- [debug.md](file:///Users/u_mo_c/Documents/taption/docs/real_device_testing/debug.md)
- [real-device-basic-validation.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/real-device-basic-validation.jsonl)
결론:
실기기 P0 실패 요인인 (1) 재생 진행 스톨, (2) 정보 팝업 미닫힘에 따른 편집 모드 포커스 누락의 근본 원인을 식별하였으며, 실기기 성능/애니메이션 레이턴시와 테스트 제어의 타이밍 불일치(Test Timing)가 주원인임을 진단했습니다.

findings:
1. **Playback Progress Stall (Step 06) 원인 진단**
   - **앱 코드 vs 테스트 타이밍**: **테스트 타이밍(Test Timing) 이슈**가 확실합니다.
   - **근거**: `BetaDeviceTestRunner.swift` L914에서 `togglePlayback()` 호출 직후, 0.3초 대기 루프 6번(총 1.8초) 동안 프레임과 시간이 `540@18.000`으로 고정되었습니다. 그러나 테스트 실패 판정(`16:46:43.260Z`) 직후 촬영된 스냅샷과 다음 단계(Step 07) 로그에서는 프레임이 `590` ~ `605`로 이미 전진해 있었습니다.
   - **분석**: AVPlayer의 초기 버퍼링/웜업 또는 SwiftUI 상태 바인딩의 미세 지연으로 인해 재생이 실제로 기동되는 순간(State Transition)과 샘플링 시작 지점이 어긋났습니다.

2. **Video Info Popup Dismissal & Edit Focus (Step 08 & Step 09) 원인 진단**
   - **문제 세션**: `real_device_video_info_popup_cancel`
   - **틈새(Seam)**: `BetaDeviceTestRunner.swift` L969~L987에서 비디오 정보 팝업의 표시(`popup_presented`)만 확인했을 뿐, 팝업을 **명시적으로 닫는 취소(Dismissal) 동작이나 API 트리거가 전혀 구현되어 있지 않습니다.**
   - **영향**: 팝업이 닫히지 않고 열려 있는 상태에서 바로 L990의 `09_edit_mode_subtitle_editor_focus` 단계로 전이하여, 자막 에디터가 정보 모달 창에 가려져 포커스 검증이 실패했습니다.

3. **반드시 실행해야 할 Basic/Full Validation Gates**
   - **Basic Gate**: 미디어 페어 로드 -> 줌 기능 -> 2D 캔버스/플레이헤드 제어 -> 비디오 정보 팝업 닫기(Dismissal 수정 필요) -> 자막 하이라이트 및 에디터 포커스 획득 -> 단축 버튼/비주얼 스냅샷 검증.
   - **Full Gate**: Basic 통과 후 자막 스냅, 텍스트 덮어쓰기(overwrite), 자막 병합/분할/삭제(split/delete), 정밀 스크러빙, Undo/Redo 무결성 입증.

4. **False-Confidence (거짓 신뢰) 리스크**
   - **어설션 이름 불일치**: `video_info_popup_cancel`이라는 검증 이름과 달리 실제로는 취소/닫기 성공 여부를 전혀 assert하지 않으면서도 성공(`ok`) 판정을 내리는 구조가 설계 결함과 거짓 성공을 유발합니다.
   - **시뮬레이터-실기기 괴리**: 시뮬레이터는 애니메이션 랙이 거의 없어 즉시 갱신되지만, 실기기(iPad M4 등)는 UI 애니메이션 레이턴시나 AVPlayer 프리로드 지연이 존재하므로 명시적인 스핀 락/재생 상태 웨이트 조건(예: `timeControlStatus == .playing` 및 `currentFrame` 1 이상 전진 확인)이 보장되지 않으면 오탐 실패가 지속됩니다.

defer: (none)
덱스 확인 포인트:
- `BetaDeviceTestRunner.swift` L915 이전에 비디오 플레이어가 실제 재생 상태에 안착했는지 확인하는 최소 웜업/스핀 락 대기 코드 도입
- L987 이전에 비디오 정보 팝업 닫기 API 트리거 및 닫힘 상태(`probe_surface == ""`) assert 코드 도입
- AVC to HEVC 트랜스코딩 경로 정책 결정 (`monetization decision`과 연동)
