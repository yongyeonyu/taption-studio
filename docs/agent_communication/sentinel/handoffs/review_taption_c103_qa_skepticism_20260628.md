DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: C103 NLE/touch validation proof and handoff QA
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [VALIDATION.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/VALIDATION.md)
- [cooperation.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/cooperation.md)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [audit_nle_goal_completion.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/audit_nle_goal_completion.py)

결론:
C103 visible-range filtering 구현 및 검증 과정에서 발생할 수 있는 주요 QA 맹점(False Confidence)과 분석기 스크립트 정합성을 검토한 결과, 실제 분석기 스크립트 상에서 C103 diagnostics 필드에 대한 검증 로직이 누락되어 있고, 디바이스 설치 완료를 재생/NLE 최적화 완료로 오해하는 리스크가 존재함을 확인했습니다.

findings:
1. **C103 visible-range filtering의 False Confidence Risk**
   - **Pop-in 및 Flickering 현상**: visibleRange 계산 및 padding buffer 적용이 비동기 렌더링 스레드 지연으로 인해 스크롤/Seek 속도를 따라가지 못할 경우, 자막 노드가 화면에 깜빡이며 늦게 렌더링되는 시각적 결함이 발생할 수 있으나, 단순 model-state 테스트만으로는 이를 검출하지 못할 위험이 큽니다.
   - **UI-State 불일치**: active subtitle index가 데이터 모델 레벨에서는 정상 seek되었으나, layout metrics 측정 오차 또는 viewport 필터링 오작동으로 실제 View가 미생성되어 자막 렌더 노드가 0으로 측정되는 상황이 발생할 수 있습니다.

2. **분석기(Analyzer)의 C103 필드 요구사항 누락**
   - **상태**: `ios/Scripts/analyze_device_timeline_log.py` 및 `audit_nle_goal_completion.py` 내에는 `is_c103_visible_range_filtering_active`, `visible_subtitle_render_node_count` 등의 C103 diagnostics 필드를 파싱하거나 검사하는 구문이 **존재하지 않습니다.**
   - **개선책**: 단순 로깅에 그치지 않고, `analyze_device_timeline_log.py`에 C103 필드 파싱 및 Assertion 로직(예: visible_subtitle_render_node_count <= visible_segment_count + padding_node_count)을 명시적으로 추가 적용해야 실질적인 가드로 동작합니다.

3. **iPad Proof 검증 혼선 (Build/Install vs Behavior)**
   - TestFlight `VALID` 및 iPad `install/launch` 성공은 최소 컴파일 정합성 증명일 뿐, 재생 120Hz 유지 및 CPU p95 부하 경감(NLE 최적화)을 입증하는 **Behavior Proof**가 아닙니다.
   - 성능 회귀 분석을 위해서는 반드시 기기에서 재생/제스처 구동 중 생성된 logs(`Reports/Logs/` 또는 iCloud logs)의 CPU, frame-drop, render packet 샘플 수집 결과를 analyzer를 통해 분석 완료한 후 gate 판정을 내려야 합니다.

4. **STT/Full-Test 생략 조건 구체화**
   - **생략 가능**: 문서 단독 수정, 혹은 STT/NLE 핵심 데이터 파이프라인과 관련이 전혀 없는 개별 UI 파일(예: AdMobBannerView, HelpContent)의 레이아웃 변경 시에는 무거운 Whisper/STT 전체 시뮬레이션 및 디바이스 검증을 생략할 수 있습니다.
   - **생략 불가**: `ContentView`, `ContentViewModel`, `SharedEditorBottomMenuViews` 등 NLE 재생 상태와 STT progressive 진행 상태가 상호 교차하는 Core Seam 영역이 단 1줄이라도 변경되는 경우, STT blank/prewarm lifecycle 검사 등의 basic device validation(STT-test)은 생략해선 안 되며 영향 반경에 반드시 포함해야 합니다.

defer: (none)
덱스 확인 포인트:
- C103 렌더 노드 필터링 구현을 적용할 때, 로그 파싱 및 검증을 강화하기 위해 `analyze_device_timeline_log.py`에 C103 신규 진단 필드를 assertion으로 추가하는 분석기 패치 일정을 ACTION_ITEMS.md에 명문화해야 합니다.
