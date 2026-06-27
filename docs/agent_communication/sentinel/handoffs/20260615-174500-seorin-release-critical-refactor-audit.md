DEX_REVIEW_READY
역할: 서린
범위: release-critical refactor audit
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [LONG_FILE_OWNERSHIP_MAP.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/LONG_FILE_OWNERSHIP_MAP.md)

결론:
Taption main 브랜치 기준 대형 파일, 미사용/중복 코드 및 메모리/성능 Red Flag에 대한 정적 분석 감사 리포트입니다.

findings:
1. **대형 Swift 파일 모듈화 Seam**:
   - `AppUIStrings.swift` (1,926줄): 다국어 리소스 집중으로 사소한 문구 변경 시 프로젝트 전체 재컴파일 유발. Editor, Monetization, Settings 도메인별 분할 권장.
   - `SubtitleBoundaryDragging.swift` (1,343줄): 복잡한 스냅/드래그 상태 및 Trim/Grow 분기가 얽혀 있음. 스냅 계산 유틸 및 OverwriteTrim 헬퍼 분할 필요.
   - `EditorCanvasView.swift` (1,182줄): 뷰 레이아웃, 키보드 높이 감지, sheet 컨테이너 및 팝업 렌더링 책임을 과다 보유.
2. **미사용 및 중복 의심 코드 (Dead Code/Stub)**:
   - `VideoTimelinePanels.swift` 내 `dismissPortraitEditingForTouchpadInput()`: 세로 키보드 유지용으로 비워져 있으나 명확한 fallback 처리 없는 비어있는 함수 상태.
   - `TimelineTrackpadGesturePolicy.swift` 내 `shouldConsumeTouchForEditingDismiss` 및 `shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss`: 항상 `false`만 반환하도록 고정된 stub 코드.
   - `SubtitleSegmentEditingPresentationPolicy`와 `SubtitleFrameTrackView` 간에 boundary arrow/diamond 렌더링 여부를 결정하는 `isEditing` 분기 논리가 분산 중복되어 있음.
3. **Memory / Performance Red Flags**:
   - **Continuation & Task Cancellation**: `SubtitleVideoExportRenderer.swift` 및 `LumaProjectExport.swift`와 같이 장시간 소요되는 내보내기/렌더링 백그라운드 Task에서 `Task.isCancelled`를 체크하여 자원을 조기 해제하는 루프가 누락될 경우 CPU/GPU 누수 유발.
   - **In-Memory ZIP OOM**: `LumaProjectExport.swift`에서 비디오 프로젝트 패키징 시 스트리밍 기반 쓰기가 아닌 전체 바이너리를 RAM에 로드하여 zip 처리를 할 경우 대용량 미디어 압축 시 OOM crash 위험 존재.
   - **Retain Cycle**: `EditorCanvasView.swift`에서 `@StateObject` 및 비동기 클로저 캡처 시 `[weak self]` 누락으로 인한 뷰 인스턴스 누수(Leak) 발생 여부 상시 모니터링 필요.

focused test suggestions:
- **LumaProjectExportTests**: 대용량 가상 데이터를 스트리밍 압축 시 메모리 allocation peak가 일정 기준(예: 50MB) 이하로 유지되는지 메모리 프로파일링 단위 테스트.
- **ExportCancellationTests**: 비디오 렌더링 도중 Task 취소 시 즉각 렌더링 루프를 탈출하고 AVAssetReader/Writer가 정리되는지 취소 전파 단위 테스트.
- **MemoryLeakTests**: `EditorCanvasView` 및 `ContentViewModel` 해제 시 `deinit`이 정상 호출되는지 weak reference assertion 테스트.

defer:
- `AppUIStrings.swift`를 Localizable.xcstrings 또는 개별 리소스 번들로 이전하는 장기 다국어화 고도화 작업은 post-release 로드맵으로 이관(defer).

덱스 확인 포인트:
- 출시 안정성을 위해 `LumaProjectExport` 내 ZIP 버퍼 누수 방지 및 `ExportRenderer` 내 Task 취소 전파 보강을 P0 릴리즈 블로커 급으로 격상하여 검토할 것을 권장합니다.
