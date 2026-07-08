DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: restore-v01-00-15-playhead-time-widget-contract
읽은 파일:
- [TimelinePlayheadView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelinePlayheadView.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
`v01.00.15` 플레이헤드 및 시간 위젯 계약 복원 시 발생할 수 있는 시각적 프레임 지터(Jitter / Desync) 및 가로폭 축소에 따른 텍스트 잘림 리스크를 진단하고, 안전 복원을 위한 레이아웃 수립 조건을 정의 완료했습니다.

findings:
1. **단일 트랜잭션 동시 이동 보장 (Handle/Line/Widget Decoupling Jitter)**
   - **리스크**: 플레이헤드 핸들, 지시선, 오버레이 위젯이 서로 다른 SwiftUI 갱신 스레드나 퍼블리셔에 의해 비동기적으로 X 좌표를 계산하게 되면, 재생 및 드래그 중 위젯이 지시선을 따라오지 못하고 미세하게 덜덜 떨리며 뒤처지는 시각적 동기 위상 어긋남(Jitter)이 발생합니다.
   - **해결**: 단일 `playheadX` 상태 변화 시점의 한 패스(One Transaction) 내에서 `timeX`, `subtitleX`, 핸들 좌표가 기하학적으로 일괄 바인딩되어 강제 배치되는 동기 트랜잭션 설계가 필수적입니다.

2. **단선 텍스트의 잘림 및 개행 금지 (One-Line Safety Guard)**
   - 타임코드 등 단선 텍스트 위젯은 텍스트의 콘텐츠 가로폭이 런타임에 찌그러져 말줄임표(...)로 잘리거나 강제 줄바꿈되지 않아야 합니다. 이를 위해 `.frame(width:)`를 정적으로 잠그기보다 `.fixedSize(horizontal: true, vertical: false)` 정책을 명시적으로 부여하여 가로 너비를 자율 확보하게 가드해야 합니다.

3. **복선 텍스트의 정교한 래핑 (Two-Line Layout Cleanness)**
   - 시간 텍스트와 프레임 텍스트의 수직 배치(`VStack`) 시, 각 줄의 텍스트가 찌그러짐 없이 래핑되고, 시스템 텍스트 크기 변동(`displayedTextSizeStep`)에 맞춰 패딩과 정렬이 연동하여 상호 겹침을 방지하도록 구조화가 필요합니다.

proof gaps:
- 플레이백 작동 중 플레이헤드 핸들의 물리적 렌더 X좌표와 지시선 X좌표 사이의 격차를 실측 추적하는 `playhead_handle_line_desync_max_px` diagnostics 수치가 설계에 빠져 있어, 무결한 단일 트랜잭션 동시 이동이 정량 입증되었는지를 검증할 가드가 부재합니다.

open risk:
- 시간 위젯의 복원 배치 시, 타임라인의 좌우 패딩 한계점(`sideInset` = 4px) 근처에서 위젯이 화면 바깥으로 밀리는 현상을 막기 위한 clampedOrigin 연산이, 120Hz 고속 재생 스크롤 중 뷰포트 너비의 동적 변동과 충돌하여 일시적인 기하학적 정렬 오류(Widget flying)를 재유발할 위험이 있습니다.

DEX_REVIEW_DECISION_CONTEXT:
- **채택**: 한 줄 텍스트의 fixedSize 고정 및 동기 트랜잭션 처리는 적극 지지합니다.
- **수정채택**: `playhead_handle_line_desync_max_px = 0` 검증 가이드라인을 테스트 및 로그 분석 스키마에 추가하여 정합성 증명을 의무화하는 방향으로 계획을 수정 채택합니다.
