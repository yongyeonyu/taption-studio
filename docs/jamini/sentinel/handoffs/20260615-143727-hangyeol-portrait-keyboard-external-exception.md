# DEX_REVIEW_READY

- **역할**: 한결 (architecture / rollback / state ownership)
- **범위**: portrait keyboard toggle and external keyboard orientation exception
- **읽은 파일**:
  - [TaptionOrientationPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift)
  - [EditorInterfaceSettings.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorInterfaceSettings.swift)
  - [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)

---

## 결론 및 Findings
iPad 세로모드 키보드 항상 활성 락 토글 및 외부 키보드 연결 시 가로모드 고정 제약에 관한 아키텍처 Seams 및 위험 상태 누수 검토 리포트입니다. (구현 없음)

1. **상태 동기화 누수 (키보드 락)**: `portraitKeyboardLocked`가 켜져 있어도 편집 세션 자체가 종료되면(`editingSubtitleID == nil`) 키보드를 강제 리사인(`resignFirstResponder()`)하도록 `EditorCanvasView`에 방어 밸브를 두지 않으면 편집창 없이 키보드만 둥둥 뜨는 상태 누수가 발생합니다.
2. **외부 키보드 감지 및 락 해제 Seam**: 하드웨어 키보드가 감지되면 `portraitKeyboardLocked`를 즉시 `false`로 클리어해야 하며, 물리 장치 해제 시 이전 락 상태가 되살아나 키보드가 원치 않게 강제 팝업되는 상태 비정합성 리스크가 있습니다.
3. **가로모드 강제 고정 (Orientation Seam)**: `TaptionOrientationPolicy.supportedMask`에 하드웨어 키보드 연결 상태(`isHardwareKeyboardConnected`)를 전달해 `true`일 경우 무조건 가로 마스크만 리턴하고, 세로에서 연결 감지 즉시 `UIViewController.attemptRotationToDeviceOrientation()`을 통해 화면을 즉각 가로로 회전/고정해야 합니다.
4. **가장 작은 Test 포인트**: `TaptionOrientationPolicyTests`에 하드웨어 키보드 모킹 상태(감지 ON)를 주입하고, 반환되는 `supportedMask`가 세로 지원 없이 무조건 `releaseMask` (가로)만 제한 반환하는지 단언(Assert)하여 아키텍처 제약을 유닛 테스트로 검증합니다.
