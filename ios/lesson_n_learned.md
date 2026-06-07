# lesson_n_learned.md

반복 실수를 줄이기 위한 짧은 메모만 유지한다.

## 핵심 규칙
- queue 정리 요청은 구현으로 확장하지 않는다
- connected iPad 설치 요청이 오면 `Scripts/install_connected_device.sh`를 우선 사용한다
- touch-widget / timeline 문제는 screenshot만으로 판단하지 않는다
- UI runner 실패와 앱 회귀를 같은 것으로 취급하지 않는다
- keyboard layout flag만 켠 스냅샷을 실제 키보드 증거로 보고하지 않는다

## Lessons

### 2026-06-07
- `MPVolumeView`에서 내부 슬라이더(`UISlider` / `MPVolumeSlider`)가 생성되지 않아 시스템 볼륨 동기화가 실패하는 문제가 있었다.
  - 이유: 투명도가 완벽한 `0`이거나 크기가 극소한 `1x1`인 `MPVolumeView`는 UIKit 레이아웃 엔진이 렌더링 대상에서 제외(Pruning)하여 내부 서브뷰들을 아예 인스턴스화하지 않는다.
  - 원칙: `MPVolumeView`를 보이지 않게 감추려면 `alpha = 0.0001`을 설정하고 크기를 최소 유효 규격(`64x44` 이상)으로 확보한 뒤, 화면 밖(`x: -2000, y: -2000`)으로 마이너스 오프셋 오프스크린 배치하여 렌더러가 정상 레이아웃 패스를 타도록 유도해야 한다.
- iPad/시뮬레이터에서 볼륨 슬라이더 이벤트가 안 나오는 경우, 시작부터 `video_panel_volume_slider_drag_*` 로그 존재 유무를 먼저 확인한다.
  - 조치: `VerticalVolumeSlider` 트랙 제스처를 루트 뷰로 통합하고 시작점이 트랙 안일 때만 `drag_*` 경로가 동작하도록 정규화했다.
  - 원칙: 시작점 체크(`trackInteractionFrame.contains`) 없이 트랙 외곽에서 들어온 입력은 반응하지 않게 하고, 트랙 좌표는 오프셋 보정 후 `1 - y/height`로 볼륨을 계산한다.
- 시작 광고가 타임아웃만 반복되어도 바로 실패로 종료하지 않고, root VC 재조회 기반 1회 재시도 경로를 둔다.
  - 조치: `interstitial_show_timeout_retry` 로그를 남기고 동일 인터스티셜을 재프레젠트한 뒤 재타임아웃을 기다린다.
  - 원칙: 재시도 후에도 미표시면 `finishCurrentRequest`로 상태를 clear 해 다음 `launch_interstitial_task`가 회복되도록 한다.
- 자막 에디터를 더블클릭하여 자막 편집 모드로 진입할 때, 키보드가 팝업되었다가 즉시 사라지는 현상을 방지하려면 `prepareSubtitleEditorTransfer(to:)`를 편집 시작 시점에 호출해야 한다.
  - 이유: 자막 편집 모드 진입 과정에서 playhead와 selection의 동기화로 인해 기존 포커스를 가진 row가 redraw될 때, transfer가 먼저 설정되어 있어야 hidden text field를 통해 키보드가 유지된다.
  - 원칙: 편집 모드를 수동으로 시작하는 모든 입구(예: `beginSubtitleEditorTextEditing`)에서 `prepareSubtitleEditorTransfer`를 선제적으로 선언해 준다.
- 설정 화면(`EditorSettingsPopupView`)의 카테고리 뷰들을 `ZStack`으로 묶어 한 번에 렌더링하면, 프로젝트/비디오가 아직 로드되지 않은 실행 초기(fresh launch) 상태에서 미초기화된 데이터나 바인딩을 가진 하위 카테고리(예: speech, system)가 강제로 평가되어 앱 크래시가 유발될 수 있다.
  - 원칙: 탭 형식의 설정 화면이나 여러 카테고리를 가지는 팝업 뷰에서는 모든 카테고리 콘텐츠를 `ZStack`으로 감싸지 않고, 선택된 카테고리만 `switch` 문으로 동적으로 평가하도록 구성해야 안전하다.
- 자막 세그먼트가 비디오보다 길어질 때, `timelineDuration`이 `videoState.durationFrameTime`보다 길어지므로 `DetailedWaveformView`에 `waveformDuration`으로 `timelineDuration`을 넘겨주면 안 된다.
  - 이유: `DetailedWaveformView`에 `timelineDuration`을 `waveformDuration`으로 넘겨주면, `WaveformVisibleRegionLayout.resolve()`에서 실제 60초짜리 오디오 파형이 65초로 늘어나서(stretching) 렌더링되므로, 오디오 파형과 비디오 싱크가 어긋나는(drift) 현상이 재발한다.
  - 원칙: `DetailedWaveformView`를 생성할 때는 반드시 `waveformDuration`으로 `cache.descriptor.duration`을 사용해야 실제 오디오 구간만큼만 파형이 렌더링되고 싱크가 정확히 맞는다.
- launch 광고가 앱 시작 시 `unavailable`로 끝나도 바로 다음 단계로 넘어가지 않게, launch 전용 internal sample interstitial 재시도 로그와 2차 요청 경로를 유지한다.
  - 원칙: `launch_interstitial_internal_sample_fallback_requested` 이벤트를 남기고, `app_launch_interstitial`은 첫 요청 실패 시 `ca-app-pub-3940256099942544/4411468910` 샘플 요청을 1회 더 시도한 뒤 다음 단계로 진행한다.
- iPad 볼륨 슬라이더 동작 디버깅은 slider 터치/드래그 이벤트를 자동화 로그로 추적해야 실제 적용여부를 판단한다.
  - 원칙: `video_panel_volume_slider_tapped`, `video_panel_volume_slider_drag_started`, `video_panel_volume_slider_drag_changed`, `video_panel_volume_slider_drag_ended`, `video_panel_volume_slider_apply_requested`와 `system_volume_bridge_*` 조합으로 iOS 물리볼륨 연동 루프를 증적한다.
- 앱 시작 광고 모드 강제 판정은 `AISS_FORCE_LAUNCH_AD_MODE` 명시 비활성(0/off/false) 외에는 항상 강제 모드로 동작한다.
  - 원칙: `shouldForceLaunchInterstitialAdMode` 기본 경로를 true로 변경해 내부빌드/시뮬레이터에서도 시작 광고 요청이 `disabled`로 스킵되지 않게 하고, 필요 시 명시 환경변수로만 회피한다.
- 앱 시작 광고가 표시되지 않고 `interstitial_show_timeout`만 올라오는 경우, 광고가 실제로 보여졌는지 판별할 수 없어서 `adDidPresent` 플래그와 timeout 취급 분기를 분리한다.
  - 원칙: `interstitial_show_presenting`에서 요청 토큰을 부여하고, `adDidPresentFullScreenContent`를 받으면 `interstitial_did_present` 로그 후 timeout은 단순 경고로만 남기고 `finishCurrentRequest`는 `adDidDismiss`/`didFail` 경로에서만 수행한다.
- iPad 볼륨 조절은 `player.volume` 반영 로그를 분리해, 시스템 슬라이더 반영 실패와 플레이어 반영 실패를 구분해 수집한다.
  - 원칙: `video_panel_volume_slider_apply_requested` 뒤에 `video_panel_volume_slider_player_synced`를 추가해 실제 플레이어 볼륨 반영값(`actual_player_volume`)을 남긴다.
- 우측 패널 볼륨 슬라이더는 터치 범위가 좁고 작은 경우 동작 로그가 거의 안 남을 수 있으므로 트랙 타겟팅 영역을 확대한다.
  - 원칙: `VerticalVolumeSlider`의 트랙 제스처를 0 거리 drag로 넓은 터치 영역에서 받되, 이동량 임계값을 둬 탭은 토글(`0 ↔ 0.5`)로 처리하고 드래그는 볼륨 변경으로 처리한다.
- `interstitial_will_present`와 `interstitial_did_present` 이벤트를 분리해 광고 시작/완료 콜백을 구분한다.
  - 원칙: `adWillPresentFullScreenContent`와 `adDidPresentFullScreenContent`에서 서로 다른 로그명을 남겨 타임아웃 구간에서의 실제 표시 유무를 정확히 판별한다.
- 시작 광고 조치가 실제 기기에서 유효했는지 검증할 때는 시스템 로그를 함께 보며 `interstitial_show_presenting`, `interstitial_show_timeout`, `interstitial_fail_to_present`를 연계해 판단한다.
  - 원칙: 표시 준비는 `presenting` 로그가 있어야 하고, 실패는 반드시 `fail_to_present` 또는 `did_dismiss`로 닫혀야 한다.
- iPad에서 시작 광고가 가끔 안 뜨는 원인은 광고 SDK 준비 상태를 안 기다린 상태로 `showAd`를 호출해 타임아웃이 나서였다.
  - 원칙: `AdMobConsentManager.waitForMobileAdsStartup(timeoutSeconds:)`로 `canRequestAds / didStartMobileAds` 준비를 짧게 대기한 뒤 `app_launch_interstitial`을 실행하고, `launch_interstitial_mobile_ads_startup` 로그로 실제 준비 상태를 남겨 추적한다.
- 오디오 볼륨 슬라이더는 트랙 기준 오프셋 계산이 너무 빡빡해 터치가 영역 안이어도 적용되지 않은 구간이 있었던 것으로 보인다.
  - 원칙: 오른쪽 슬라이더 트랙 오프셋은 아이콘/간격/패딩 기반의 단일 보정으로 정리하고, `volumeTrackStartOffset`/`clampVolumeY` 계산을 단순화해 `video_panel_volume_slider_*` 이벤트가 항상 발생하도록 만든다.
- 앱 시작 광고가 `interstitial_show_presenting` 직후 `interstitial_show_timeout`으로 멈추는 경우, 다음 `onAppear`에서 광고가 다시 걸리지 않고 `already_requested`만 반복되어 시작 광고가 누락되는 상황을 확인했다.
  - 원칙: `interstitial_show_timeout`에서 `activeInterstitial` 존재 여부와 관계없이 `finishCurrentRequest`를 호출해 인터스티셜 coordinator 상태를 즉시 clear 하도록 하고, 다음 시작 광고 호출이 다시 `launch_interstitial_task_started`까지 이어지게 한다.
- SwiftUI `UIViewRepresentable` 내부의 `UIPanGestureRecognizer`/`UITapGestureRecognizer`가 `hitTest` → `self` 반환해도 `touchesBegan`이 호출되지 않는 문제가 있었다.
  - 근본 원인: SwiftUI modifier들(`.clipped()`, `.clipShape()`, `.opacity()` 등)이 UIKit 레벨에서 `_UIInheritedView`라는 컨테이너 뷰를 생성하고 `clipsToBounds = true`를 설정한다. 자식 UIView의 `hitTest`가 `self`를 반환해도, 부모 `_UIInheritedView`의 `pointInside` 체크에서 좌표가 bounds 밖으로 판정되어 UIKit touch dispatch가 터치를 전달하지 않는다.
  - 디버깅 방법: `hitTest` override에서 superview 체인을 로깅하여 `clipsToBounds: true`인 부모 뷰를 특정한다. `hitTest` 호출은 되지만 `touchesBegan`이 안 오면 UIKit 부모 뷰의 clipping 문제이다.
  - 해결: 제스처를 UIView가 아닌 `UIWindow`에 직접 추가하여 SwiftUI 터치 체인을 완전 우회한다. `gestureRecognizerShouldBegin`에서 `convert(_:from: window)`로 터치 좌표를 변환하여 슬라이더 영역일 때만 제스처를 활성화한다.
  - 원칙: SwiftUI 안에서 UIKit 제스처가 필요할 때, 뷰 계층 깊이 2단계 이상이면 Window-level 제스처를 우선 고려한다. `_UIInheritedView`의 `clipsToBounds`는 SwiftUI가 내부적으로 관리하므로 직접 제어가 불가능하다.


### 2026-06-05
- 타임라인 자막세그먼트/터치패드 double click과 자막에디터 double click은 같은 편집모드가 아니다.
  - 원칙: 타임라인 자막세그먼트 double click과 터치패드 double click은 `beginTimelineSubtitleTextEditing`으로 연결하고, 자막에디터 row/text double click만 `beginSubtitleEditorTextEditing`으로 연결한다.
  - 이유: timeline inline edit는 세그먼트가 키보드 위로 올라가는 편집 UX이고, subtitle editor edit는 리스트 row 안에서 현재 텍스트를 수정하는 UX라서 owner와 keyboard behavior가 다르다.

### 2026-05-31
- iPadOS에서 영상 선택 후 같은 폴더의 sibling SRT를 자동 로드하려면, 앱 내부 권한 안내 alert를 끼우지 말고 folder document picker를 바로 띄운다.
  - 이유: 파일 하나를 선택해도 같은 폴더의 다른 파일 read 권한은 보장되지 않는다. 사용자에게 한 번 더 설명 alert를 띄우면 UX가 꼬이고, 실제 해결은 폴더 security-scoped access다.
  - 원칙: matching SRT를 찾았지만 read가 막히면 기존 file picker를 닫고, `UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)`를 `directoryURL = selectedVideo.deletingLastPathComponent()`로 열어 현재 폴더에서 바로 선택하게 한다.

- 새 채팅 부트스트랩은 `AGENTS.md` 하나로 끝나야 한다.
  - 이유: 루트 MD가 너무 많아지면 다음 대화가 문서 복구에 시간을 쓴다.
  - 원칙: 현재 상태, 브랜치, hotfix 배치, live queue, 기본 검증법은 `AGENTS.md`에 직접 쓴다.

### 2026-05-27
- connected iPad 설치가 가능할 때는 build / install / launch를 한 번에 증명하는 경로를 유지한다.
  - 원칙: `Scripts/list_test_devices.sh` 또는 `xcrun devicectl list devices`로 먼저 기기를 보고, 설치는 `Scripts/install_connected_device.sh`를 쓴다.

### 2026-05-25
- subtitle editor edit와 timeline inline edit의 키보드 UX는 별개다.
  - 원칙: 같은 keyboard context로 뭉개지 않는다.

- simulator UI runner 불안정은 별도 트랙으로 기록한다.
  - 원칙: unit/build/snapshot 증거를 분리해서 남긴다.

- 데스크탑과 다르게 구현한 UX는 이유를 남긴다.
  - 원칙: 모바일 터치, Pencil, iOS 정책, 성능 중 어떤 이유인지 문서에 적는다.
