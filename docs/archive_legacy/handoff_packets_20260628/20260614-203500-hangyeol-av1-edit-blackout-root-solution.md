DEX_REVIEW_READY
역할: 한결
범위: AV1 edit-mode black-out root solution
읽은 파일:
- [VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)
- [AV1SoftwarePlaybackController.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1SoftwarePlaybackController.swift)
- [ContentViewModel+AV1SoftwarePlayback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1SoftwarePlayback.swift)
- [EditorWidgetLayout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorWidgetLayout.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)

## 1. root cause (근본 원인 분석)

### A. 자막 편집 모드 진입 시 비디오 플레이어 뷰의 Unmount 발생
1. `EditorWidgetLayout.swift` 의 `keyboardFocusedSpecs` 함수([EditorWidgetLayout.swift:L427](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorWidgetLayout.swift#L427))를 보면, 자막 편집/포커스 모드(`.keyboardFocused`) 레이아웃 스펙으로 변환될 때 `.videoPlayer` (비디오 플레이어)의 스펙이 **목록에서 완전히 제외**됩니다.
2. 이에 따라 SwiftUI 뷰 엔진은 자막 편집 모드 진입 시 `VideoPlayerPanelView` 및 하위의 `AV1SoftwareVideoPlayerView` 를 **뷰 트리에서 제거(unmount)**합니다.
3. 이 시점에 underlying `SwiftVLC.VideoView` 도 함께 제거되므로, libVLC 의 비디오 출력을 수신하고 있던 UIView 포인터(VLC drawable) 바인딩이 **완전히 파괴/릴리즈**됩니다.

### B. 편집 모드 종료 시 Drawable 재바인딩 실패 및 영구 블랙아웃
1. 자막 편집 모드가 종료되어 기존 레이아웃(`.padLandscape` 등)으로 복구되면, `.videoPlayer` 가 다시 스펙에 편입되면서 `VideoPlayerPanelView` 가 **새로 마운트(re-mount)**됩니다.
2. 이때 `ContentViewModel` 이 메모리에 강하게 유지하고 있던 **기존 `av1SoftwarePlayer` 객체(SwiftVLC.Player)**가 새로 생성된 `AV1SoftwareVideoPlayerView` 에 다시 주입됩니다.
3. 그러나 libVLC 엔진은 **이미 재생 파이프라인이 열려 있거나 리소스를 물고 있는 활성 플레이어 인스턴스에 새로운 UIView 포인터를 즉시 매핑(재바인딩)하지 못하거나**,
4. `SwiftVLC.VideoView` 의 `UIViewRepresentable` 내부 구현이 **"플레이어 상태가 active일 때의 drawable 갱신 계약"** 을 온전히 처리하지 못해 새로 바인딩된 UIView 에 픽셀 버퍼가 흐르지 않게 됩니다.
5. 결과적으로 drawable 포인터가 공백/유실 상태로 남게 되어, 편집 모드 종료 후 재생(play)을 눌러도 화면이 검은색으로 고착되는 영구 블랙아웃이 발생합니다.

---

## 2. durable fix architecture (지속 가능한 설계 구조)

### 제안 A: 레이아웃 레벨에서의 뷰 인스턴스 보존 (Layout-level Preservation - 권장)
- 자막 편집 모드(`.keyboardFocused`)에서도 비디오 플레이어 판넬(`.videoPlayer`)의 SwiftUI 뷰가 디태치(unmount)되지 않고 메모리에 계속 살아남아 있도록 보장합니다.
- `keyboardFocusedSpecs` 에서 `.videoPlayer` 스펙을 삭제하지 않고 유지하되, 프레임 크기(`frame`)를 `.zero`로 축소하거나, `opacity`를 `0`으로 처리하고 `allowsHitTesting = false` 설정을 부여합니다.
- 이렇게 하면 `VideoView` 의 drawable 컨텍스트가 뷰 트리에서 끊기지 않고 원천 보존되어, 편집 모드 종료 시점에도 깜빡임이나 검은 화면 고착 없이 기존 드로잉 버퍼가 매끄럽게 복구됩니다.

### 제안 B: 플레이어 재구성 및 세션 리로드 강제화 (VLC-level Lifecycle Sync)
- 뷰가 새로 마운트되는 시점(`VideoPlayerPanelView` 의 `onAppear`)을 명시적으로 트리거하여, 기존 VLC 플레이어 세션을 완전히 해제(`.clear()`)하고, 미디어 파일을 다시 처음부터 로드(`configureIfNeeded`)하여 새 drawable 포인터를 가진 바인딩 세션을 밑바닥부터 다시 생성해 올립니다.

---

## 3. 피해야 할 임시방편 (Temporary Hacks to Avoid)
- **전역 UIView 포인터 캐싱**: deinit된 이전 UIView 객체의 raw pointer를 들고 있으면서 강제로 VLC drawable에 주입하는 우회 기법은 **메모리 오염(Use-After-Free) 및 앱 크래시**를 유발할 수 있으므로 절대 피해야 합니다.
- **재생 헤드 유실을 동반한 강제 리로드**: 재생 상태(isPlaying, currentTime)를 싱크하지 않고 무조건 play/seek 를 연달아 뿜는 로직은 재생 헤드가 튀는 오차와 함께 메인 스레드에 엄청난 I/O 부하를 주어 앱의 정지(UI Freeze)를 유발합니다.

---

## 4. 검증 포인트 (Validation Hints)
- **재생 및 일시정지 상태 복구 검증**:
  1. AV1 미디어를 로드하고 비디오 재생 중인 상태(Playing)에서 자막 편집 모드로 진입합니다.
  2. 키보드가 올라온 편집 상태에서 에디터를 나간 뒤(edit mode 종료), 비디오가 깜빡임이나 검은 화면 없이 원래 재생 상태와 화면 프레임을 온전히 유지하며 재생을 계속하는지 확인합니다.
  3. 일시정지(Paused) 상태에서도 진입/이탈 시 첫 프레임 썸네일 가시성이 검은 화면으로 망가지지 않고 정상 복원되는지 확인합니다.
