DEX_REVIEW_READY
역할: 서린
범위: release 01.00.16 changed files review
읽은 파일:
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [TimelineInputOverlayView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift)
- [ContentViewModel+PlaybackTimeline.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)

결론:
현재 main dirty tree를 기준으로 01.00.16 릴리즈 전 변경 사항들을 상세 리뷰한 결과, Metal 픽셀 정렬 최적화 및 키보드 상태 머신 로깅 강화 등으로 안정성이 올라갔으나, 플레이헤드 스크럽 시의 일시적 포커스 유실, 외장 키보드 연결 시의 explicit keyboard hide 포커스 락 교착, 그리고 줌/스크롤 중 Metal의 정수 픽셀 정렬로 인한 계단식 미세 Stutter 가능성 등 P0/P1급 위험 요인이 존재하므로 사전 확인이 필요합니다.

findings:
1. **Timeline Scrub Highlight 관련 P1 위험**
   - **위험**: `ContentViewModel+PlaybackTimeline.swift`의 `scrubWaveform` 시작 시 `selectedSubtitleID = nil`로 즉시 리셋됩니다. 아주 미세한 터치 스크럽 동작이 감지되어 플레이헤드가 아주 약간만 seek되더라도 기존에 선택 및 편집 중이던 자막의 하이라이트가 즉각 소실됩니다.
   - **영향**: 스크럽이 끝난 뒤 뷰포트가 맞춰지더라도 포커스 복구 로직이 부재하여, 사용자가 이전에 편집하던 텍스트 박스로 되돌아가기 위해 추가 터치를 유발하게 만듭니다. (UX 포커스 보존성 결함)
   - **해결 방안**: 스크럽 중에는 포커스를 임시 해제(Preview)하되, 스크럽 종료(`finished == true`) 시점에 플레이헤드 위치에 있는 자막 ID로 선택을 안전하게 복원하는 보존 Seam이 요구됩니다.

2. **Portrait Touch Widget Bottom Line 관련 P1 위험**
   - **위험**: `VideoTimelinePanels.swift` 의 `touchWidgetArea` overlay에서 `extendedTrackpadHeight - 1` 높이로 1pt 테두리 선을 그릴 때, 기기 회전이나 자막 에디터 창의 동적 리사이즈로 인해 터치패드 높이가 동적으로 변할 경우, 테두리 사각형의 Y좌표 경계선과 실제 터치패드 뷰 영역 간에 1px 간격이 벌어져 흰색/회색 빈 공간이 보이는 Visual Glitch 위험이 큽니다.
   - **영향**: 세로모드(Portrait)의 하단 구분선이 들쭉날쭉하게 깨져 보여 프리미엄 디자인 완성도를 해치게 됩니다.

3. **Metal Default / Perf Trace 관련 P0 위험**
   - **위험**: `TimelineMetalSurfaceView.swift` 에서 안티앨리어싱 블러를 잡기 위해 `pixelScale` 기반의 `pixelAlignedRect` 및 `pixelAlignedPoint` 정수 픽셀 맞춤 연산을 도입했습니다.
   - **영향 (Stutter)**: 타임라인을 부드럽게 스크롤(Pan)하거나 줌 아웃할 때, 소수점 단위로 부드럽게 이동해야 하는 라인 및 세그먼트의 좌표가 정수 픽셀 경계(`(value * scale).rounded() / scale`)로 매 순간 강제 고정되면서, 렌더링 화면이 툭툭 끊기며 움직이는 미세 지터(계단식 떨림)가 감지될 수 있습니다.
   - **영향 (Hitch)**: static geometry 캐시 서명(`StaticGeometrySignature`)에 `pixelScale`이 포함됨에 따라, 디바이스의 bounds 크기 변화나 회전 시 `pixelScale`이 일시적으로 변할 때 캐시가 무효화되어 다량의 Metal Vertex 버퍼가 재생성되는 순간적인 UI Hitch가 동반됩니다.

4. **Keyboard Hide 관련 P0 위험**
   - **위험**: `EditorCanvasView.swift` 에서 `ensureKeyboardHideRequestTraceID` 및 explicit hide 락이 대거 보강되었습니다.
   - **영향 (Touch Freeze)**: 외장 키보드(Magic Keyboard 등)를 연결하여 시스템 가상 키보드가 아예 올라오지 않거나, 특정 시스템 이벤트 유실로 `didHide` 알림이 수신되지 않을 경우, `textInputNavigationController.hasPendingExplicitKeyboardHide`와 `isBlockingFocusAcquisitionForKeyboardHide` 락 상태가 해제되지 않고 무한 대기(Lock)되어 사용자의 터치 입력 포커스 획득이 영구 차단되는 프리징 현상이 발생할 수 있습니다.

5. **Version / Doc Consistency & TestFlight Release Readiness**
   - **검토**: `project.pbxproj` 및 `AppVersion.swift`가 `01.00.16 (66)` 으로 버전 업 타이틀이 통일되었는지 확인이 필요합니다.
   - **TestFlight 대비**: `docs/release_notes/RELEASE_v01.00.16.md` 및 `test_result.md`에 해당 빌드 스모크 테스트 통과 증거가 최종 기재되어야 하며, `jammini_watchdog.sh --status` 바인딩이 메인 채팅방으로 제대로 유지되고 있는지를 재확인해야 릴리즈 게이트를 통과합니다.

defer: none

덱스 확인 포인트:
1. 외장 키보드 연결 상태에서 에디터를 진입했다가 Esc키나 터치로 편집을 빠져나올 때, `explicit_keyboard_hide_did_hide_settled` 경로가 타임아웃(Safe Guard) 없이 무한 락에 걸리지 않는지 런타임 락업 방지 코드 검토 권장.
2. Metal 픽셀 정렬(`pixelAlignedRect`)을 줌/스크롤 중(즉, 드래그 제스처 활성 상태)에는 바이패스하고 정지 시에만 정렬(Align)하게 가드는 방법의 설계 검토.
