DEX_REVIEW_READY
역할: 서린 (QA & Compatibility Engineer)
범위: current dirty release batch (dirty 파일 범위 내 release risk 및 must-run gate 검토)
읽은 파일:
- [AGENTS.md](file:///Users/u_mo_c/Documents/taption/AGENTS.md)
- [docs/agent_communication/cooperation.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/cooperation.md)
- [docs/planning_queue/lesson_n_learned.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/lesson_n_learned.md)
- [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)

결론:
현재 로컬 워크트리의 dirty 상태(AGENTS 규칙 갱신)는 빌드에 영향이 없는 순수 문서 변경사항이지만, 향후 병합될 `implementation/editor nav/AV1 sibling output/lesson note` 배치의 최종 릴리즈 준비를 위해서는 **부모 폴더 쓰기 권한 제한에 대한 복사 예외 처리 보장** 및 **키보드 포커스 전이 중 stale blur 유입 방지**가 핵심 릴리즈 리스크로 남아 있습니다. 아래 3단계 Must-Run Gate를 통해 릴리즈 전에 이들을 검증해야 합니다.

findings:
1. **AV1 Sibling Output 복사 시의 권한 붕괴 리스크 (Write Exception Risk)**
   - 사용자 파일 앱 등에서 가져온 비디오는 보안 샌드박스로 인해 부모 디렉토리의 쓰기 권한이 없습니다. 트랜스코딩 완료 후 `copyItem` 단계에서 발생하는 쓰기 실패가 try-catch로 격리되지 않고 전체 세션을 중단하면 편집기가 먹통이 되는 릴리즈 블로커가 됩니다.
   - **조치 요구**: Sibling copy는 반드시 비동기/예외 처리가 안전하게 격리되어 실패 시 로깅 및 비치명적 경고 처리로 끝나야 하며, 편집기는 임시 샌드박스 파일 경로를 소스로 삼아 계속 구동되어야 합니다.

2. **Editor Navigation 연타 시의 키보드 Resign 및 락 현상 (Focus Race Condition)**
   - 플로팅 버튼 조작 시 텍스트 뷰의 First Responder 획득/상실 주기와 SwiftUI state 갱신 주기 어긋남으로 인해, 연타 중에 stale blur가 감지되어 편집 모드가 `.normal`로 강제 demote되는 위험이 있습니다.
   - **조치 요구**: Debounce가 적용되거나 focus transfer 상태 가드가 완벽히 내려갈 때까지 터치 이벤트를 억제하는 상호 락 메커니즘을 릴리즈 전에 점검해야 합니다.

3. **Must-Run Verification Gates (필수 검증 게이트)**
   - **Gate 1 (정적 분석)**: `SubtitleEditorRowView.swift`를 열어 `isGap` 분기 시 `silenceRow`와 OutlineButton("Split", "Add", "Delete")이 정상적으로 보존되어 있는지 정적으로 확인합니다.
   - **Gate 2 (의도적 권한 실패 테스트)**: AV1 트랜스코딩을 read-only 성격의 가상 디렉토리 파일로 시도하여, Sibling 복사 실패 시에도 세션 로드 자체가 무사히 완료되는지 fail-safe 예외 catch를 확인합니다.
   - **Gate 3 (실기기 스트레스 UI 테스트)**: 연결된 iPad Pro에서 플로팅 다이아몬드 패드의 위/아래 이동 버튼을 극도로 빠르게 연속 탭(10회 이상)하여, 키보드가 원치 않게 숨겨지거나 포커스가 풀리지 않는지 검증합니다.

defer:
- Dav1d 소프트웨어 디커 컴파일 매크로 제어는 이번 릴리즈 검증 범위에서 제외합니다.

덱스 확인 포인트:
- **lesson_n_learned 준수**: 볼륨 조절 위젯(`VerticalVolumeSlider`) 및 무음 행 전용 메뉴 단추가 임의 삭제되지 않고 원복 상태를 유지하고 있는지 최종 patch 병합 단계에서 검사해 주십시오.
