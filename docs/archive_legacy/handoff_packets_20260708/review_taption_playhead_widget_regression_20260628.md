DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: playhead widget 01.00.15 regression action-item review
읽은 파일:
- [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
사용자 제공 영상(`ScreenRecording_06-28-2026 23-48-13_1.MP4`)에서 발생한 "플레이헤드 시간/프레임 위젯이 날아다니고 가로폭이 줄어 텍스트가 세로로 깨지는 현상"의 런타임 레이아웃 정책 수준의 근본 원인을 식별하였으며, `ACTION_ITEMS.md`에 등재할 구체적인 보완 조치 및 분석기/테스트 검증 게이트 방안을 도출했습니다.

findings:
1. **위젯 텍스트 세로 깨짐의 근본 원인 (Root Cause)**
   - **조급한 측정 차단 정책**: `PlayheadSubtitleMeasurementPolicy.acceptsWidthMeasurement`가 재생 중(`isPlaying == true`)에는 새로운 가로폭 갱신을 완전히 무력화시킵니다.
   - **8px 최소화 둠 루프**: 재생 시작 직전에 최초 layout cycle 상의 지연으로 위젯 폭이 미처 측정되지 못했거나 0 이하인 상태에서 재생 상태가 시작되면, `sanitizedWidth`에 의해 가로폭이 최소 생존 가드값인 **`8` (minimumWidgetWidth)**에 고정됩니다. 
   - 재생 중에는 갱신을 받지 않으므로, 위젯 내부 텍스트(예: "00:00:00:00")가 8px 좁은 너비 안에서 강제로 세로 줄바꿈되어 글자가 세로로 길게 깨지는 치명적인 UI 회귀가 발생합니다.

2. **위젯이 날아다니는 현상 (Widget Flying Location)**
   - `clampedOrigin` 연산 시, 스크롤 변위와 `playheadX`의 갱신이 비동기적으로 엇갈릴 때 `viewportWidth` 대비 극단적인 x 위치가 입력되면서 위젯의 렌더 좌표 계산이 뷰포트 경계를 넘어가 정렬 한계를 잃고 날아다니게(fly) 됩니다.

3. **ACTION_ITEMS.md 추가 대상 조치 사항**
   - **안전 Fallback 폭 보강**: `measuredWidth`가 유효하지 않을 때 최소 8px이 아니라 실질적인 텍스트 렌더링에 필요한 안전 너비(예: Time/Frame 위젯은 최소 64px, Subtitle 위젯은 최소 80px)를 static default로 강제하도록 `sanitizedWidth` 로직을 하드닝해야 합니다.
   - **재생 중의 최소 복구 허용**: 재생 중(`isPlaying == true`)이라도 현재 적용 중인 너비가 8px처럼 비정상적으로 좁은 상태라면, 예외적으로 1회 이상 온전한 가로폭 업데이트를 받아들여 복구할 수 있는 복원 경로를 열어주어야 합니다.

4. **검증 게이트 보강 (Validation Gate)**
   - **분석기 assertion 추가**: `analyze_device_timeline_log.py`에서 재생 중 위젯의 폭이 특정 한계값(예: 40px) 미만으로 떨어진 채 샘플링된 이력이 있다면 `playhead_time_widget_width_too_narrow` 실패 경고를 즉시 뱉도록 진단 게이트 보강.
   - **테스트 케이스 가드**: 재생 상태에서 위젯의 frame width를 강제로 검사하는 unit/layout test를 추가하여 회귀 방지.

defer: (none)
덱스 확인 포인트:
- 성능 최적화를 위해 재생 중 UI 업데이트를 제한하는 흐름은 맞으나, 0 또는 8px 같은 극단적 레이아웃 파괴 상태에서 UI가 굳어버리는 엣지 케이스 복구 통로가 반드시 있어야 합니다.
- **업데이트 파일**: [review_taption_playhead_widget_regression_20260628.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_playhead_widget_regression_20260628.md) (인덱스 반영 완료)
