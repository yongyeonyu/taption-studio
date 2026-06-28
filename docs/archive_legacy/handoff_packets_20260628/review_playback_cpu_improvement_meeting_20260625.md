DEX_REVIEW_READY
역할: 한결+서린 (Architecture & QA Auditor)
범위: build71 playback CPU 80-98 percent improvement meeting
읽은 파일:
- [TaptionLogs-20260625-182726.txt](file:///Users/u_mo_c/Library/Mobile%20Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260625-182726.txt)
- [implementation_plan.md](file:///Users/u_mo_c/Documents/taption/implementation_plan.md)

결론:
키보드/포커스 전환 시 발생하는 레이아웃 높이(control_column_height) 진동과 중복 포커스 이벤트 폭발(burst)이 main thread 및 로그 직렬화 병목을 일으켜 CPU p95가 94.4%까지 치솟는 주원인입니다.

findings:
- **UI/UX 간섭 없이 수정 가능한 안전한 항목**:
  1. **고빈도 로깅 스래싱 차단**: `input_text_focus` 및 `control_column_height` 이벤트의 중복 로깅을 디바운싱하고, JSON 인코딩/디스크 쓰기 작업을 background queue로 완전 이격.
  2. **레이아웃 높이 갱신 디바운싱**: 키보드 애니메이션 도중 238.11 -> 338.58 -> 247.42 -> 348.82로 미세 진동하는 레이아웃 갱신 빈도를 임계치 가드(예: 5pt 미만 무시)로 제한.
- **UI/UX 변경 리스크가 큰 항목**:
  - 광고 배너 레이아웃 고정(AdMob 높이 변경에 따른 뷰 리사이즈 차단), 키보드 애니메이션 도중 포커스 follow 스크롤링 비활성화.
- **버릴 아이디어**:
  - `scheduleDraw` 동기식 호출 강제(rebuild 및 main thread 경합을 심화시켜 기각됨), playhead vertex shader 전환(CPU memcpy 비용이 매우 낮아 무의미).

3단계 실행 순서:
1. **1단계**: `InteractionDiagnosticsLogger`에 고빈도 중복 이벤트 디바운싱 가드를 구축하고, 로깅 IO/직렬화를 main thread에서 격리.
2. **2단계**: `control_column_height` 및 관련 뷰포트 geometry 바인딩에 최소 변화 폭 가드(Hysteresis)를 설정하여 무분별한 갱신 차단.
3. **3단계**: 실기기(iPad) 환경에서 Instruments Time Profiler를 구동하여 로깅 외의 순수 SwiftUI 레이아웃/렌더링 CPU 점유율을 실측하고 Baseline 재확정.

덱스 확인 포인트:
- main thread를 점유하는 포커스/레이아웃 중복 이벤트 억제 패치 도입 타당성 검토.
