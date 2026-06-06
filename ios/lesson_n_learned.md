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
- 자막 에디터를 더블클릭하여 자막 편집 모드로 진입할 때, 키보드가 팝업되었다가 즉시 사라지는 현상을 방지하려면 `prepareSubtitleEditorTransfer(to:)`를 편집 시작 시점에 호출해야 한다.
  - 이유: 자막 편집 모드 진입 과정에서 playhead와 selection의 동기화로 인해 기존 포커스를 가진 row가 redraw될 때, transfer가 먼저 설정되어 있어야 hidden text field를 통해 키보드가 유지된다.
  - 원칙: 편집 모드를 수동으로 시작하는 모든 입구(예: `beginSubtitleEditorTextEditing`)에서 `prepareSubtitleEditorTransfer`를 선제적으로 선언해 준다.
- 설정 화면(`EditorSettingsPopupView`)의 카테고리 뷰들을 `ZStack`으로 묶어 한 번에 렌더링하면, 프로젝트/비디오가 아직 로드되지 않은 실행 초기(fresh launch) 상태에서 미초기화된 데이터나 바인딩을 가진 하위 카테고리(예: speech, system)가 강제로 평가되어 앱 크래시가 유발될 수 있다.
  - 원칙: 탭 형식의 설정 화면이나 여러 카테고리를 가지는 팝업 뷰에서는 모든 카테고리 콘텐츠를 `ZStack`으로 감싸지 않고, 선택된 카테고리만 `switch` 문으로 동적으로 평가하도록 구성해야 안전하다.
- 자막 세그먼트가 비디오보다 길어질 때, `timelineDuration`이 `videoState.durationFrameTime`보다 길어지므로 `DetailedWaveformView`에 `waveformDuration`으로 `timelineDuration`을 넘겨주면 안 된다.
  - 이유: `DetailedWaveformView`에 `timelineDuration`을 `waveformDuration`으로 넘겨주면, `WaveformVisibleRegionLayout.resolve()`에서 실제 60초짜리 오디오 파형이 65초로 늘어나서(stretching) 렌더링되므로, 오디오 파형과 비디오 싱크가 어긋나는(drift) 현상이 재발한다.
  - 원칙: `DetailedWaveformView`를 생성할 때는 반드시 `waveformDuration`으로 `cache.descriptor.duration`을 사용해야 실제 오디오 구간만큼만 파형이 렌더링되고 싱크가 정확히 맞는다.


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
