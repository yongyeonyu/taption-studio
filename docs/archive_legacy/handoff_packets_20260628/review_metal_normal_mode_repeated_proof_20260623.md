DEX_REVIEW_READY
역할: 서린
범위: Metal normal-mode repeated input/render proof
읽은 파일: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md), [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
결론: ADOPT (채택 권고)

findings:
- **normal-mode에서 keyboard assertion 제외 여부**:
  - **제외 타당**: `normal-mode`는 텍스트 포커스를 획득하지 않고 키보드가 올라오지 않는 것이 정의된 동작 원칙이므로, 기존 `edit-mode` 전용의 `keyboard_hide` 혹은 `isKeyboardVisible`과 같은 키보드 잔존(retention) 관련 Assertion은 제거해야 합니다.
  - **대체 검증**: 대신 "키보드가 예기치 않게 올라오지 않음(Keyboard remains hidden)"에 대한 부정 Assertion을 추가하거나, 일반 탐색 중 플레이헤드의 `currentFrame` 일치 및 스크롤 뷰포트 오프셋 동기화 정합성을 Assert하는 것으로 대체 설계해야 합니다.
- **가장 false confidence가 적은 최적의 제스처 조합**:
  - **[Waveform Scrub + Zoom] 조합 추천**:
    1. `global canvas` 단독은 기하 연산만 가볍게 무효화되므로 실제 기기 병목을 찾지 못하는 거짓 안전(False Confidence)의 위험이 가장 높습니다.
    2. 반면 `waveform scrub`은 피크 렌더링에 따른 GPU 텍스처 전송 오버헤드와 VAD 스피치 오버레이 블렌딩 비용을 발생시킵니다.
    3. 여기에 `zoom`이 병행 결합되면 가시 영역 내 파형 컬럼 수가 요동치며 `DetailedWaveformColumnMemo` 캐시 무효화 및 메모리 맵(MTLBuffer) 재배치가 극대화됩니다. 따라서 이 조합이 시뮬레이터에서도 실기기에 준하는 렌더 압박을 유도하여 False Safety 노이즈를 가장 효과적으로 차단합니다.
- **시뮬레이터 검증의 실기기 대체 불가 기준**:
  - 일반 모드(`normal-mode`)는 재생 및 고속 파형 스크러빙이 핵심 인터랙션입니다. 시뮬레이터의 60Hz 마우스 입력으로는 120Hz 실기기 디스플레이 갱신 주기 내의 Pencil micro-jitter와 GPU Dynamic Clocking 스로틀링 렉을 탐지할 수 없으므로, `docs/quality_validation/test_result.md` 내에 `[Simulator Normal-mode 20-rep Composite: PASS]`가 충족되더라도 `[Real iPad 120Hz 20-rep Waveform Scrub/Hitch Proof]`는 수동 독립 게이트로 격리 유지되어야 합니다.

defer:
- **Assertion 설계 및 확인 포인트 제안**:
  1. **Keyboard Suppressed Assert**: 20회 반복 수행 완료 시점까지 시스템 키보드가 노출되지 않았음을 `isKeyboardVisible == false`로 확인합니다.
  2. **Playhead Clamping and Sync Assert**: 스크럽 릴리즈 시 플레이헤드가 타임라인의 가로 경계 밖으로 이탈하지 않고 `clampedFrame` 범위 내에 안착했는지 최종 좌표 데이터 정합성을 검증합니다.
  3. **Instruments allocations (Zero Leak) UUID 기재**: 실기기 20회 일반 모드 반복 조작 완료 후 MTKView/VAD overlay의 GPU 버퍼 누수가 없음을 보여주는 캡처 증거 링크를 필수 기재하도록 수립합니다.

덱스 확인 포인트:
- 일반 모드 테스트 구동 시 `suppressesTextFocusAcquisition` 환경 변수가 누락되어 타임라인 탭 동작 시 의도하지 않은 inline 텍스트 인풋 필드가 포커스를 가져오는 회귀가 없는지 Trace 로그로 감시해야 합니다.
