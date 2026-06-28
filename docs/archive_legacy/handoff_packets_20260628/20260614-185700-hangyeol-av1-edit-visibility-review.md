DEX_REVIEW_READY
역할: 한결
범위: AV1 subtitle edit visibility owner path
읽은 파일:
- [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)
- [AV1SoftwareVideoPlayerView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/AV1SoftwareVideoPlayerView.swift)
- [ContentViewModel+AV1SoftwarePlayback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1SoftwarePlayback.swift)
- [AV1SoftwarePlaybackController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1SoftwarePlaybackController.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
- [EditorCanvasView+Widgets.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Widgets.swift)
- [EditorWidgetLayout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorWidgetLayout.swift)

## 1. findings first (근본 원인 분석)

### A. AV1 소프트웨어 재생 중 자막 편집 모드 진입 시 영상이 검게 변하는 현상
1. **에디터 가용 크기 수축**:
   - 자막 편집 모드 진입 시 키보드가 올라오며 `EditorCanvasView` 내 GeometryReader 가용 높이가 축소됩니다.
   - 이에 따라 `EditorWidgetLayoutBuilder`의 `padLandscape` 레이아웃 상에서 비디오 플레이어 판넬(`.videoPlayer`)의 프레임 bounds(특히 `topHeight` 및 `videoWidth`)가 동적으로 축소/재계산됩니다.
2. **SwiftVLC.VideoView의 drawable 리사이즈**:
   - `VideoPlayerPanelView.swift` 내의 `AV1SoftwareVideoPlayerView` 가 리사이즈된 bounds에 맞춰 UIViewRepresentable 하위 뷰의 frame을 갱신합니다.
   - 이때 underlying VLC 렌더러의 비디오 출력 drawable 컨텍스트가 갱신됩니다.
3. **디코더 일시정지 상태로 인한 렌더링 누락 (Root Cause)**:
   - 자막 편집 모드로 들어갈 때 일반적으로 비디오는 **일시정지(paused)** 상태입니다.
   - AVPlayer는 CoreAnimation/CALayer가 기존 픽셀 버퍼를 뷰 bounds에 맞게 스케일링해 유지하므로 화면이 검어지지 않습니다.
   - 반면 소프트웨어 디코딩 기반인 SwiftVLC(libVLC)는 일시정지 상태에서 drawable bounds가 변하더라도 **스스로 다음 비디오 프레임을 재렌더링하지 않고 대기**합니다.
   - 리사이즈 완료 직후 `SwiftVLC.Player.nextFrame()` 을 강제로 호출해 새로운 bounds의 drawable 영역에 픽셀을 명시적으로 채워넣어야 하는데, 현재 뷰 레이어 및 뷰모델 어디에도 **리사이즈/가시성 변경 이벤트와 연동된 `nextFrame()` 드로우 트리거**가 누락되어 있습니다.

---

## 2. relevant owner seam (연관 소유권 분기선)
- **레이아웃 상태 변경**: `EditorCanvasView.swift` -> `EditorWidgetHostView`가 리사이즈된 specs 정보를 주입하여 `VideoPlayerPanelView`를 다시 레이아웃합니다.
- **화면 갱신 트리거**: `ContentViewModel+AV1SoftwarePlayback.swift` -> `seekAV1SoftwarePlayback` 및 `AV1SoftwarePlaybackController.swift`가 seek/nextFrame 동작을 캡슐화하고 있습니다.

---

## 3. do-not-break list (유지 및 주의 사항)
- **비디오 재생성 락 유지**: `VideoPlayerPanelView.swift` L68의 `.id(ObjectIdentifier(av1SoftwarePlayer))`는 유지해야 합니다. 키보드 애니메이션 중에 `VideoView` 자체가 파괴 및 재구성되면 메인 스레드 블러킹이 유발될 수 있으므로, 뷰 자체의 재생성이 아닌 **기존 뷰 인스턴스에 대한 강제 드로우 트리거**로 대응해야 합니다.

---

## 4. validation hints (설계 계약 및 검증안)
- **설계 제안 (Proposal)**:
  - `VideoPlayerPanelView.swift` 내 GeometryReader 내부 ZStack 단에 `onChange(of: proxy.size)` 관찰자를 추가합니다.
  - 가용 bounds 크기가 변경되었고, 현재 재생 중이 아니며(`!isPlaying`), AV1 소프트웨어 플레이어가 로드되어 있다면(`let av1SoftwarePlayer`), `av1SoftwarePlayer.nextFrame()` 을 비동기로 강제 트리거합니다.
  - 또는 자막 편집 모드 진입 완료 직후 `ContentViewModel` 단에서 `av1SoftwarePlayer?.nextFrame()` 을 직접 수행하도록 세션을 연결합니다.
- **검증안**:
  - AV1 동영상을 불러오고 일시정지시킵니다.
  - 타임라인 세그먼트를 더블클릭하여 자막 편집 모드(키보드 팝업)로 진입합니다.
  - 키보드가 완전히 올라온 상태에서도 비디오 화면이 검게 변하지 않고, 리사이즈된 프레임 크기에 맞춰 비디오 썸네일이 정상 유지되는지 검증합니다.
