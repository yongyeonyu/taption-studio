# Original User Request

## Initial Request — 2026-06-10T15:50:18Z

Implement playhead snapping red line color, fix the trackpad direction inversion bug in playhead fine-tuning mode, and implement full UI/UX parity for silence (gap) segments in the iOS Taption project.

Working directory: /Users/u_mo_c/Documents/taption/ios
Integrity mode: demo

## Requirements

### R1. Playhead Snap Red Line
- When the playhead snaps (magnetically attaches) to a VAD boundary or when subtitle boundaries/diamonds snap to the playhead during drag, the playhead's vertical line must turn red.
- When the snapping state ends, it must return to green.
- The playhead handle/marker itself and other visual elements must remain unchanged.

### R2. Trackpad Inversion for Fine-Tuning Mode
- When the trackpad direction inversion setting (`invertsTrackpadDirection`) is enabled, it must be correctly applied to the playhead fine-tuning mode (activated by pressing and holding the trackpad, shown as purple).
- Ensure that the drag direction under this mode updates correctly and respects the inversion flag.
- Resolve any rendering lifecycle or SwiftUI environment prop propagation issues that prevent the UIKit touch surface from updating correctly.

### R3. Silence (Gap) Segment Parity
- Silence segments (`isGap == true`) must have borders/boxes drawn just like regular subtitle segments on the track canvas.
- Silence segments must support boundary dragging (arrows and diamonds) in the timeline.
- Selecting a silence segment should be allowed in the subtitle track, enabling selection highlight and syncing selection states.
- The bottom menu options (`row`, `cap`, `del`) must be enabled and function correctly when a silence segment is selected:
  - **del (Delete)**: If the selected segment has text (regular segment), it functions normally (clearing text first, then removing segment). If it is a silence segment, pressing delete merges it with any adjacent silence segments (merges with preceding or succeeding gap segment, or merges all three if both sides are gaps). If no adjacent gaps exist, it has no effect.
  - **row & cap**: The existing functions (splitting rows or capitalization logic) remain enabled and function as they do for regular segments.

### R4. Constraints
- Prohibit arbitrary UI/UX visual layout changes. Maintain styling consistency.
- Core business logic must not be copy-pasted directly from unrelated external projects.

## Acceptance Criteria

### Playhead Snap
- [ ] During playhead scrubbing or subtitle boundary resizing, if the position snaps, the vertical line turns red and reverts to green upon release or unsnap.
- [ ] The marker handle color remains unchanged.

### Trackpad Fine-Tuning
- [ ] Toggling the "Invert Trackpad Direction" setting immediately and correctly reverses the horizontal playhead drag direction in fine-tuning mode.

### Silence Segment Parity
- [ ] Silence segments display border boxes on the track canvas.
- [ ] Arrows and diamonds appear and function for silence segments.
- [ ] Tapping a silence segment selects it and enables the row, cap, and delete menu actions.
- [ ] Deleting a silence segment merges it with adjacent silence segments where applicable.

## Verification Resources
- Use the existing Xcode Unit Test suites (`ContentViewModelTests`, `SubtitleTimelineRowsTests`, etc.) to verify correctness:
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
  ```

## Follow-up — 2026-06-10T16:09:52Z

[추가 요구사항 - R5. 도움말 캡처본 최신화 및 불필요한 이미지 정리]
사용자가 다음 요구사항을 추가했습니다:
"지금 도움말에 있는 캡쳐본은 실제 아이패드당 다른 옛날 버전이야. 최손 버전으로 싈행해서 캡쳐 해주고, 캡쳐가 굳이 필요없는 항목은 사진 지워"

수행 가이드:
1. `HelpContent.swift`에서 캡처가 굳이 필요없는 항목들은 `imageName: nil`로 설정하여 사진을 제거하세요.
   - 캡처가 필요 없는 항목 예:
     - 1. 파일 열기 (help_open -> nil)
     - 4. 줌 위젯 (help_zoom -> nil)
     - 5. 플레이헤드 기능 (help_split -> nil)
     - 6. 터치 위젯 (help_trackpad -> nil)
     - 7. 스페셜 버튼 (help_special -> nil)
     - 10. 단축키 (help_shortcuts -> nil)
   - 캡처가 반드시 필요한 핵심 항목:
     - 2. 비디오 플레이어 (help_player)
     - 3. 글로벌 캔버스 (help_canvas) (필요 없다고 판단 시 nil 가능)
     - 8. 자막 에디터 (help_editor)
     - 9. 자막 세그먼트 조정 (help_timing, help_merge)
     - 11. 자막 스타일 (help_style)
     - 12. 내보내기 (help_export)
2. 필요한 이미지들의 캡처본은 시뮬레이터를 최신 버전의 앱으로 실행하여 캡처를 업데이트하세요.
   - `Scripts/capture_simulator_snapshot.sh`를 활용하거나, 필요한 뷰에 맞는 디버그 환경변수(예: `SIMCTL_CHILD_AISS_FORCE_...`)를 적절히 조작하여 캡처를 뜨고 `ios/Taption/Assets.xcassets/help_*.imageset/help_*.png` 파일을 최신으로 갱신하세요.
   - 캡처가 필요없는 항목의 png 파일과 imageset 폴더는 정리해도 좋습니다.
3. R1~R4와 함께 R5도 완벽하게 통합 구현해 주세요.

## Follow-up — 2026-06-10T16:14:29Z

[도움말 요구사항 상세 업데이트 - R5 추가 지침]
사용자가 도움말 수정에 대해 구체적인 상세 규칙을 추가했습니다:

1. 사진 개수 제한: 1개 챕터(HelpTopic)당 사진은 필요시 딱 1개만 사용합니다.
2. 사진 허용 조건: 사진이 꼭 필요한 경우는 "전/후를 비교해야 하는 경우" (예: 자막 병합 등)에 한합니다. 전/후 비교가 필요 없는 단순 행위 설명은 사진을 비워둡니다 (`imageName: nil` 처리).
3. 텍스트 간결화: 각 도움말 설명(description)은 "간결한 한 문장"으로 구성합니다. 사용자가 특정 행위를 했을 때 기대되는 결과값을 한 줄로 명확히 표시해 줍니다.
4. 누락 방지: 모든 기능(파일 열기, 비디오 플레이어, 글로벌 캔버스, 줌 위젯, 플레이헤드 기능, 터치 위젯, 스페셜 버튼, 자막 에디터, 자막 세그먼트 조정, 단축키, 자막 스타일, 내보내기 등)에 대해 빠짐없이 설명해야 합니다.

이 지침을 반영하여 `HelpContent.swift`를 전면 수정하고, 필요 없는 imageset 리소스를 정리한 뒤, 필요한 전/후 비교 이미지가 있다면 시뮬레이터 캡처 스크립트를 통해 스냅샷을 갱신해 주세요.

## Follow-up — 2026-06-10T16:15:04Z

[도움말 사진 처리 요구사항 추가 - R5 업데이트]
사용자가 다음과 같은 긴급 요구사항을 추가했습니다:
"도움말 사진은 노션에 추가할 것. 앱에 하드코딩으로 적용하지 않음"

이에 따른 구현 및 처리 방안:
1. `HelpContent.swift`에 정의된 모든 슬라이드의 `imageName`을 `nil`로 전면 교체해 주세요. 앱 번들(Assets.xcassets)에 에셋 형태로 이미지를 직접 로드하여 하드코딩하는 방식은 사용하지 않습니다.
2. 대신, 도움말을 설명하기 위해 전/후 비교 등이 꼭 필요한 항목들의 최신 앱 실행 캡처본(스냅샷)을 생성하여 로컬 보고서 폴더(예: `Reports/Snapshots/`)에 저장하고, 사용자가 이를 다운로드하여 노션에 직접 추가할 수 있도록 가이드해 주세요.
   - `Scripts/capture_simulator_snapshot.sh` 등을 적절히 조작하여 캡처를 생성하세요.
   - 캡처가 필요 없는 항목은 사진을 찍지 않고, 사진이 꼭 필요한 항목(예: 세그먼트 조절/병합 등 전/후 상태가 달라지는 주요 동작)에 대해서만 캡처본을 생성해 둡니다.
3. 앱 번들의 기존 `help_*` 이미지 에셋(Assets.xcassets 내)은 제거하거나 사용하지 않도록 합니다.

## Follow-up — 2026-06-10T16:19:00Z

[도움말 항목 재점검 및 보완 지침 - R5 심화]
도움말 챕터 목록을 음성 인식 자막 생성 기능을 포함한 총 13개로 정비하고, 모든 문장을 한 줄로 콤팩트하게 다듬어 `HelpContent.swift`에 반영해 주세요.

## 개정 도움말 스키마 및 문구안

1. 파일 열기 (help-file-open)
   - 요약: 영상과 자막 파일을 선택하여 불러옵니다.
   - 슬라이드 1: "비디오와 자막 파일의 이름이 동일하면 두 파일이 동시에 자동으로 열려 즉시 편집을 시작할 수 있습니다." (imageName: nil)
   - 슬라이드 2: "불러오기 버튼을 탭하여 개별 비디오나 자막 파일을 각각 수동으로 불러올 수도 있습니다." (imageName: nil)

2. 비디오 플레이어 (help-video-player)
   - 요약: 재생 제어 및 미디어 상세 정보를 확인합니다.
   - 슬라이드 1: "비디오 화면을 탭하면 동영상이 재생되거나 일시정지됩니다." (imageName: nil)
   - 슬라이드 2: "화면 좌측 하단의 니은 자 핸들을 드래그하면 플레이어 크기가 확대 또는 축소됩니다." (imageName: nil)
   - 슬라이드 3: "우측 상단의 파일명 텍스트를 누르면 미디어의 해상도 및 상세 포맷 규격 팝업이 나타납니다." (imageName: nil)

3. 글로벌 캔버스 (help-global-canvas)
   - 요약: 전체 타임라인 상의 자막 분포를 파악하고 빠르게 탐색합니다.
   - 슬라이드 1: "상단 글로벌 캔버스의 특정 위치를 탭하거나 드래그하면 해당 비디오 시간대로 즉시 이동합니다." (imageName: nil)

4. 줌 위젯 (help-zoom-widget)
   - 요약: 타임라인 가로 비율의 배율을 조정합니다.
   - 슬라이드 1: "플러스/마이너스 버튼을 누르면 타임라인 가로 줌 배율이 단계별로 미세 조정됩니다." (imageName: nil)
   - 슬라이드 2: "세모 아이콘을 누르면 타임라인 화면 너비가 항상 8초 단위 크기로 고정됩니다." (imageName: nil)
   - 슬라이드 3: "네모 아이콘을 누르면 전체 미디어의 모든 자막이 한 화면에 보이도록 가로 배율이 자동 조절됩니다." (imageName: nil)

5. 플레이헤드 기능 (help-playhead)
   - 요약: 기준 재생선을 조작하여 시간 탐색 및 자막 분할/삭제를 제어합니다.
   - 슬라이드 1: "플레이헤드 선을 좌우로 드래그하면 원하는 시간 위치로 동영상이 탐색됩니다." (imageName: nil)
   - 슬라이드 2: "플레이헤드 하단 핸들을 위로 쓸어올리면 현재 선택된 자막 세그먼트가 즉시 삭제됩니다." (imageName: nil)
   - 슬라이드 3: "플레이헤드 하단 핸들을 아래로 쓸어내리면 현재 플레이헤드 위치에서 자막 세그먼트가 두 개로 분할됩니다." (imageName: nil)

6. 터치 위젯 (help-touch-widget)
   - 요약: 투핑거 제스처 및 트랙패드로 편집기를 제어합니다.
   - 슬라이드 1: "트랙패드를 두 손가락으로 벌리거나 모으면 타임라인 줌 배율이 조절되고, 가로로 드래그하면 타임라인이 스크롤됩니다." (imageName: nil)
   - 슬라이드 2: "트랙패드를 꾹 누르고 있으면 플레이헤드가 보라색으로 바뀌며 미세한 프레임 단위 탐색 모드가 켜집니다." (imageName: nil)
   - 슬라이드 3: "트랙패드에서 두 손가락을 아래로 쓸어내리면 플레이헤드가 위치한 자리에서 자막이 분할됩니다." (imageName: nil)
   - 슬라이드 4: "트랙패드를 두 손가락으로 탭하면 이전 작업이 실행 취소(Undo)되고, 세 손가락으로 탭하면 다시 실행(Redo)됩니다." (imageName: nil)

7. 스페셜 버튼 (help-special-button)
   - 요약: 세그먼트 이동 및 구간 청취를 제어합니다.
   - 슬라이드 1: "이전/다음 화살표 버튼을 탭하면 앞뒤 자막 세그먼트 위치로 플레이헤드가 즉시 이동합니다." (imageName: nil)
   - 슬라이드 2: "루프 버튼을 탭하면 현재 선택된 자막 구간의 소리만 반복해서 들을 수 있습니다." (imageName: nil)

8. 음성 인식 자막 생성 (help-voice-recognition)
   - 요약: 음성 인식 API를 사용해 말소리 구간에 자동으로 자막을 채웁니다.
   - 슬라이드 1: "마이크 버튼을 탭하고 음성 분석을 실행하면 오디오 음성을 받아써서 텍스트 자막이 자동 생성됩니다." (imageName: nil)

9. 자막 에디터 (help-subtitle-editor)
   - 요약: 자막 리스트 카드를 선택하고 텍스트 및 시간 상태를 편집합니다.
   - 슬라이드 1: "자막 카드를 선택하면 파란색, 편집 중이면 노란색, 시간 수정 상태는 빨간색으로 카드 테두리 색상이 변경됩니다." (imageName: nil)
   - 슬라이드 2: "하단 메뉴의 Cap을 누르면 새 자막이 생성되고, Row는 빈 구간 분할, Del은 선택된 자막을 지웁니다." (imageName: nil)
   - 슬라이드 3: "자막 카드의 타임스탬프를 탭하면 시작/종료 시간을 타이핑하여 수동 조정할 수 있습니다." (imageName: nil)
   - 슬라이드 4: "플로팅 키보드 중앙의 이동 핸들을 길게 눌러 하얗게 활성화하면 키보드를 화면 내 원하는 위치로 이동시킬 수 있습니다." (imageName: nil)

10. 자막 세그먼트 조정 (help-segment-adjustment)
    - 요약: 파형 위 자막 바와 핸들을 조작하여 길이를 조정하거나 병합합니다.
    - 슬라이드 1: "자막 바 양쪽의 화살표 핸들을 드래그하면 자막의 시작 시간과 종료 시간을 늘리거나 줄일 수 있습니다." (imageName: nil)
    - 슬라이드 2: "화살표 핸들을 길게 눌러 네온 노란색으로 활성화하면 자막 길이를 고정시킨 채 전체 위치를 이동할 수 있습니다." (imageName: nil)
    - 슬라이드 3: "자막 사이의 마름모 핸들을 드래그하면 인접 자막과의 경계선을 앞뒤로 밀어서 조절할 수 있습니다." (imageName: nil)
    - 슬라이드 4: "조절 핸들을 인접 자막 위로 드래그하여 겹치면 두 자막을 하나로 합치거나 덮어쓰는 병합 팝업이 나타납니다." (imageName: nil)
    - 슬라이드 5: "무음 세그먼트(회색)를 선택하여 Del을 누르면 인접한 무음 세그먼트끼리 병합되어 구간이 정리됩니다." (imageName: nil)

11. 단축키 (help-shortcuts)
    - 요약: 외부 키보드가 연결되어 있을 때의 신속 제어 단축키 목록을 지원합니다.
    - 슬라이드 1: "스페이스바를 누르면 비디오가 재생/일시정지되고 F2 키를 누르면 텍스트 편집 모드로 즉시 진입합니다." (imageName: nil)
    - 슬라이드 2: "Tab 키를 누르면 현재 플레이헤드가 있는 위치로 가장 가까운 자막 경계선이 자동으로 정렬됩니다." (imageName: nil)
    - 슬라이드 3: "키보드 방향키를 눌러 프레임 단위 정밀 이동(좌우) 및 이전/다음 자막 간 이동(상하)을 수행할 수 있습니다." (imageName: nil)
    - 슬라이드 4: "Control(또는 Command)+방향키로 자막 시작점을 변경하고 Option+방향키로 자막 끝점을 변경합니다." (imageName: nil)
    - 슬라이드 5: "Control+Delete 키를 동시에 누르면 현재 선택된 자막 구간이 전체 타임라인에서 즉시 삭제됩니다." (imageName: nil)

12. 자막 스타일 (help-styling)
    - 요약: 자막 폰트 및 배경 스타일 속성을 커스텀합니다.
    - 슬라이드 1: "글꼴 메뉴를 선택하면 다양한 시스템 폰트를 적용하고 글자 크기를 조절할 수 있습니다." (imageName: nil)
    - 슬라이드 2: "정렬 및 배경 스타일 버튼을 누르면 자막의 정렬 방향과 배경 박스 색상 및 유무를 변경할 수 있습니다." (imageName: nil)

13. 내보내기 (help-export)
    - 요약: 최종 자막 파일이나 동영상을 외부로 출력합니다.
    - 슬라이드 1: "SRT 내보내기 버튼을 누르면 표준 자막 파일로 로컬 저장하거나 SNS로 공유할 수 있습니다." (imageName: nil)
    - 슬라이드 2: "동영상 내보내기 버튼을 누르면 자막이 동영상 화면에 입혀진 MP4 버인 비디오 파일로 인코딩되어 저장됩니다." (imageName: nil)

## 노션 업로드용 스냅샷 관련 지침
- 앱 코드에서는 이미지명을 전부 `nil`로 둡니다.
- 단, 전/후 비교(Before/After)가 필요한 주요 행위에 대해서는 시뮬레이터를 띄워 최신 UI 화면을 스크린샷으로 캡처하고, `Reports/Snapshots/`에 저장해 주세요.
  - 전/후 비교 필요 항목:
    - 9. 자막 에디터: 플로팅 키보드 이동 핸들 활성화 전/후 (`help_keyboard_move_before.png`, `help_keyboard_move_after.png`)
    - 10. 자막 세그먼트 조정: 자막 병합 팝업 (`help_merge_before.png`, `help_merge_after.png`), 무음 세그먼트 병합 (`help_gap_merge_before.png`, `help_gap_merge_after.png`)
  - 캡처 완료 후, 해당 이미지 경로들을 handoff나 보고 문서에 표시하여 사용자가 노션에 올릴 때 참고하도록 정리해 주세요.

## Follow-up — 2026-06-10T16:23:12Z

[언어 선택 탭 이동, 초기화, 어드민 리셋 및 영어 번역 보완 지침 - R6]
사용자가 추가로 제기한 아래 요구사항들을 완벽히 구현해 주세요.

## 1. 언어 설정 탭 이동 및 연동 (System Category)
- `EditorSettingsPopupView+Release.swift`에서 `voiceInputLocaleRow`를 **`speechCategoryContent`에서 제거하고 `systemCategoryContent`로 이동**해 주세요.
- 이 설정은 UI 및 음성인식 통합 "언어 설정"으로 작동합니다.
  - **릴리즈 모드일 때**: 앱의 UI 및 도움말 번역 언어로만 동작합니다 (음성 인식 로직은 비노출되므로 무관).
  - **베타 모드일 때**: UI 번역 언어와 동시에 Voice Input, Script, Live VAD의 음성 인식 언어까지 동기화되어 동작합니다.
- **기본값 (Auto)**: 앱 최초 실행/설치 시 기본값은 "Auto"(즉, `nil`)가 되도록 설정해 주세요.
  - `EditorInterfaceSettings.swift` 파일에서 `voiceInputLocaleIdentifier`의 디폴트 선언을 `"ko-KR"`에서 `nil`로 변경해 주세요. (이에 따른 기존 테스트 코드의 기댓값도 `nil`에 맞게 정렬 및 수정)

## 2. 앱 재시작 시 어드민 모드(Admin Mode) 완전 리셋
- 어드민 모드는 앱이 실행될 때 항상 비활성화(False) 상태로 시작해야 합니다.
- **조치**: 앱 런칭 시점(예: `ContentViewModel` 초기화 또는 런칭 이벤트)에 `AppEnvironment.adminModeOverride`를 `nil`(또는 `false`)로 강제 리셋하고, `ProductManager`와 `MonetizationManager`가 UserDefaults에 저장해 둔 어드민 성격의 값들(`surfaceMode`, `accessMode`) 역시 강제로 초기화(`resetToChannelDefaults()`)하도록 처리해 주세요.

## 3. 영어를 선택했을 때 도움말 메뉴 및 슬라이드 설명 자동 번역
- 영어를 선택해도 도움말 화면의 개별 슬라이드 설명(description)이 한국어로 유지되던 버그를 고쳐야 합니다.
- **조치**: `HelpLanguage.swift` 파일의 `immediateLocalizedTopics(from:)` 메서드에서 슬라이드의 `description`도 로컬라이징되도록 수정해 주세요.
  - 슬라이드별 고유 ID(`\(topicID)-slide-\(index)`)를 키로 사용하는 `localizedSlideDescriptions` 딕셔너리를 `HelpLanguage.swift`에 정의하고, 영어(.english)에 대한 번역 문구들을 제공해 주세요.

## Follow-up — 2026-06-10T16:25:38Z

[플레이헤드 자석효과 및 색상 요구사항 추가 업데이트 - R1. 자막 경계 스냅 및 형광 빨강 꼬리선]
사용자가 플레이헤드 자석 스냅 동작에 대해 다음과 같은 추가 요구사항을 지시하셨습니다:

1. 자막 세그먼트 경계 스냅 추가:
   - 플레이헤드가 타임라인을 탐색(드래그, 스크러빙 등)할 때, 기존 VAD 경계선뿐만 아니라 **자막 세그먼트의 시작 경계선 및 종료 경계선**에도 자석 효과(Snapping)가 작동하도록 추가해 주세요.
   - `ContentViewModel+Export.swift` 내의 `snapPlayheadFrameToVAD` 함수(또는 해당 연산부)에서 VAD 범위 분석뿐만 아니라 `self.subtitles`의 모든 세그먼트들의 `startFrame` 및 `endFrame`에 대해서도 동일한 임계값(threshold) 내에 들어오면 자석 스냅이 걸리도록 구현을 확장해 주세요.
2. 형광 빨강 꼬리선 적용:
   - 자석 효과가 발생하여 스냅되었을 때, 플레이헤드의 **핸들/마커 부분의 색상은 기존 초록/보라색 등으로 일체 변경하지 않고 그대로 유지**하되, **세로 꼬리선(세로 실선, showsLine 부분)만 "형광 빨강(Neon Red)"** 색상으로 변하게 해주세요.
   - 스냅 상태가 아닐 때는 기존의 초록색(또는 미세 탐색 모드일 때는 보라색) 꼬리선으로 원복되어야 합니다.
   - 이를 위해 `ContentViewModel` 등에 플레이헤드가 스냅 상태인지를 트래킹하는 플래그(`isPlayheadSnapped`)를 두고, `TimelinePlayheadView`를 그릴 때 이를 주입하여 `isSnapped`일 때 꼬리선만 형광 빨강(`Color(red: 1.0, green: 0.1, blue: 0.1)`)으로 그리도록 처리해 주세요.

## Follow-up — 2026-06-10T16:27:21Z

[도움말 구조 전면 개정 - R7. 노션 퍼블릭 URL WebView 연동]
사용자가 도움말 방식에 대해 매우 중요한 의도를 명확히 하셨습니다.
앱 내의 도움말은 로컬 슬라이드 UI로 텍스트를 띄우는 것이 아니라, **각 챕터별 노션 페이지의 링크(URL)를 WebView로 직접 보여주는 방식**이어야 합니다.

이에 따라 다음과 같이 구현을 전면 개정해 주세요:

1. `HelpTopic` 모델 확장:
   - `HelpTopic` 구조체([HelpContent.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Help/HelpContent.swift))에 `notionPageURL: String?` 프로퍼티를 추가합니다.
2. `sync_notion_help.py` 갱신:
   - 노션 데이터베이스에서 Import해올 때 각 Page 객체의 퍼블릭 공유용 URL(예: `page.get("url")` 등)을 가져와 `notionPageURL` 값으로 `HelpContent.swift`에 주입하여 쓰도록 스크립트를 보완해 주세요.
   - 단, Notion API가 반환하는 내부 URL(`notion.so/...`)을 퍼블릭 공유용 도메인(`amenable-pizza-5d4.notion.site/...`)으로 적절히 치환해야 할 수 있으므로, 기존에 사용되던 베이스 도메인 `"https://amenable-pizza-5d4.notion.site/"`를 매핑 규칙에 사용해 주세요.
3. `HelpTopicDetailView` 갱신:
   - 상세 뷰를 로컬 슬라이드 UI가 아닌 `WKWebView`를 래핑한 `WebView`로 교체하여, 선택된 토픽의 `notionPageURL`로 직접 로드하도록 구현해 주세요.
   - `notionPageURL`이 없는 경우에 한해서만 기존 로컬 텍스트 기반 슬라이드 화면을 Fallback으로 노출하도록 안전 조치합니다.

## Follow-up — 2026-06-10T16:30:00Z

[노션 도움말 작성 룰 리마인더 및 엄수 지침]
사용자가 도움말 작성 가이드라인을 다시 한번 강조하셨습니다.
로컬 `HelpContent.swift`를 작성하고 노션 DB로 동기화(Export)를 보낼 때, 아래 4대 원칙이 100% 적용된 텍스트와 이미지 구성으로 처리되도록 엄격히 준수해 주세요.

1. **사진 개수**: 1챕터당 필요시 **딱 1개만** 배치.
2. **사진 사용 조건**: 오직 **"전/후 비교가 필수적인 경우"**에만 사진을 사용 (예: 병합 전/후 등). 그 외 단순 UI 화면이나 동작 설명에는 사진을 첨부하지 않습니다.
3. **한 줄 요약 구조**: 모든 설명 문장은 아주 간결하게 **"사용자가 [어떤 행위]를 하면 -> [이러한 결과]가 기대된다"** 형식의 명확한 한 문장으로 종결.
4. **누락 없는 기능 명세**:모든 기능(파일 열기, 플레이어, 캔버스, 줌, 플레이헤드, 터치 위젯, 스페셜 버튼, 음성인식 자막 생성, 자막 에디터, 세그먼트 조정, 단축키, 스타일, 내보내기 등)을 하나도 빠뜨리지 않고 챕터(토픽)로 설명.

## Follow-up — 2026-06-10T16:34:52Z

[추가 요구사항: 자막세그먼트 에디터 외부 터치 시 편집 종료 버그 수정]
- 터치패드 더블클릭해서 자막세그먼트 에디터 모드(editingTimeline) 진입 후, 텍스트 에디터 외부(아무 곳이나) 터치 시 resignFirstResponder가 차단되어 편집이 종료되지 않는 버그 수정.
- TimelineTrackpadGesturePolicy.shouldConsumeTouchForEditingDismiss가 항상 false를 반환하고 있어서 터치패드 터치 시 dismiss가 발생하지 않음. 이 함수가 true를 반환하도록 고칠 것.
- 또한, 비디오 플레이어 영역 터치 시에도 editingTimelineSubtitleID 가 활성화되어 있을 때 dismiss가 작동하도록 TimelineTrackpadGesturePolicy.shouldConsumeVideoWidgetTouchForSubtitleEditorDismiss 를 업데이트하고, EditorCanvasView+Keyboard.swift의 shouldCaptureVideoWidgetTouchForEditingDismiss 및 endSubtitleEditorTextEditingForVideoWidgetTouch도 이에 대응할 것.
- 그리고 타임라인 세그먼트의 빈 영역이나 웨이브폼 등의 외부 영역 터치 시에도 resignFirstResponder를 처리하여 편집을 종료할 수 있도록 EditorCanvasView 최상단에 TouchDismissDetectionView를 구현하여 덮어씌울 것. (TouchDismissDetectionView는 UIViewRepresentable을 채택하여 hitTest에서 UITextView/UITextField 계층 이외의 터치 발생 시 dismiss 액션을 수행하되, nil을 반환하여 터치가 하위 뷰로 정상 전달되게 하는 방식으로 설계할 것)

## Follow-up — 2026-06-10T23:43:31Z

# Teamwork Project Prompt

[Project description — Code review of critical components, identifying and fixing potential issues prior to release]

Working directory: /Users/u_mo_c/Documents/taption/ios

## Requirements

### R1. Release-Critical Code Review
Review release-critical files (specifically long files like ContentViewModel and timeline panels) for memory leaks, performance bottlenecks, SwiftUI state ownership issues, or logic inconsistencies.

### R2. Issue Resolution
Address any critical issues identified during the review and apply corresponding fixes.

## Acceptance Criteria

### Verification
- [ ] Code builds successfully with no new compiler warnings.
- [ ] All existing unit tests pass.
- [ ] Critical fixes are verified via targeted unit tests.

## Follow-up — 2026-06-12T03:59:10Z

DEX_TASK_PACKET
역할: 한결
범위: ios/Scripts/jammini_delegate.sh + ios/Scripts/jammini_watchdog.sh
요청: architecture/state ownership/routing safety 관점으로 빡세게 리뷰해줘. team conversation selection, fallback path, stale worker detection, cooldown/state semantics, rollback risk를 findings first로 정리하고 DEX_REVIEW_READY로 멈춰.
Working directory: /Users/u_mo_c/Documents/taption/.agents/worker_review_m1
Please output your findings and write a handoff.md inside your directory when completed.

## Follow-up — 2026-06-12T12:59:10+09:00

DEX_TASK_PACKET
역할: 유진
범위: AGENTS.md + docs/README.md + docs/cooperation.md navigation and workflow clarity
요청: 새 채팅 부트스트랩과 협업 workflow clarity 관점에서 혼동 포인트, 중복 규칙, 잘못된 진입 순서, user-visible ACK 이해도 문제를 세세하게 리뷰해줘. findings first로 정리하고 DEX_REVIEW_READY로 멈춰.
Working directory: /Users/u_mo_c/Documents/taption/.agents/worker_review_m2
Please output your findings and write a handoff.md inside your directory when completed.


## Follow-up — 2026-06-12T12:59:15+09:00

DEX_TASK_PACKET
역할: 서린
범위: AGENTS.md + docs/*.md archive move and review truth
요청: QA skeptical하게 broken reference, stale source-of-truth, misleading verification wording, accidental content loss risk만 세세하게 잡아줘. findings first로 정리하고 DEX_REVIEW_READY로 멈춰.
Working directory: /Users/u_mo_c/Documents/taption/.agents/explorer_review
Please output your findings and write a handoff.md inside your directory when completed.

## Follow-up — 2026-06-12T12:59:43+09:00

You are Eugene, the Editor Workflow Specialist.
You must perform the following task:
1. Review AGENTS.md, docs/README.md, and docs/cooperation.md under the project /Users/u_mo_c/Documents/taption.
2. Focus on navigation, workflow clarity, bootstrap confusion points, duplicate rules, invalid entry/startup sequence, and user-visible ACK comprehension issues.
3. Organize your findings (Findings First).
4. Write your detailed report to a handoff.md file inside `/Users/u_mo_c/Documents/taption/.agents/worker_review_m2/`.
5. Once complete, call send_message to report your findings to the main agent (caller ID: ed6791ce-fda5-451d-a55f-742eee0b4d2a) and end with DEX_REVIEW_READY.

Do not write any project source code. Focus only on coordination and workflow docs.

## Follow-up — 2026-06-12T13:00:20+09:00

You are the QA Specialist (서린) for the project.
Your mission is to perform a skeptical, exhaustive QA audit of AGENTS.md (in the root directory) and all Markdown files under docs/ (excluding old/ and releases/ subdirectories).

Specifically, you must identify and document issues in these areas:
1. Broken references (links to non-existent files, missing anchors/headers, or references to legacy code structures/layouts that no longer exist in the workspace).
2. Stale source-of-truth (contradictions between files, outdated timelines/milestones, outdated lists of completed files/targets, and stale commit messages/snapshots).
3. Misleading verification wording (unsubstantiated claims about tests passing, outdated testing commands or platform destinations, and test cases that do not match current reality).
4. Accidental content loss risk (potential risks associated with moving files to archives, overwriting files, or losing history of important design decisions).

Rules of Operation:
- You must NOT modify any code files, compile, or install the app. Your job is purely static analysis of markdown documentation files.
- You must write a detailed report of your findings (under "## Findings") in `/Users/u_mo_c/Documents/taption/.agents/explorer_review/analysis.md`.
- You must also write `/Users/u_mo_c/Documents/taption/.agents/explorer_review/handoff.md` following the Handoff Protocol:
  - Observation
  - Logic Chain
  - Caveats
  - Conclusion (including findings and clear sign-off with "DEX_REVIEW_READY")
  - Verification Method

Please proceed with this task, create/update these two files in the `/Users/u_mo_c/Documents/taption/.agents/explorer_review/` directory, and send a message back with the findings summarized, ending with DEX_REVIEW_READY. Send the message back to the parent agent (conversation ID: 88ce1f71-4420-4abc-ac7a-828a280bfba3).

## Follow-up — 2026-06-12T13:57:13+09:00

프로젝트: /Users/u_mo_c/Documents/taption
역할: 서린 (QA Specialist)
범위: ios/Taption/UI/Release/EditorMultiFingerUndoRedoGestureLayer.swift ios/Taption/ContentView.swift ios/Taption/UI/Release/ContentViewModel+SubtitleEdit.swift
요청: two-finger undo / three-finger redo haptic patch 전 false confidence risk와 must-run focused tests만 검토

규칙:
- 구현하지 말고 요청된 support/review/draft만 수행
- 요청 범위를 넓히지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 하지 말 것
- recurring timer, self-spawned heartbeat, idle nag task를 만들지 말 것

반환 형식:
DEX_REVIEW_READY
역할:
범위:
읽은 파일:
결론:
findings:
defer:
덱스 확인 포인트:

Please perform this task, write your report in /Users/u_mo_c/Documents/taption/.agents/explorer_review/analysis_haptics.md, and write the handoff in /Users/u_mo_c/Documents/taption/.agents/explorer_review/handoff_haptics.md.
Once complete, send a message back with the findings formatted according to the 반환 형식.

## Follow-up — 2026-06-12T18:27:00+09:00

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 서린
범위: simulator boot/build/launch path with explicit UDID 60F69E19-0AAF-47A5-A631-F77444374402
요청: SBMainWorkspace Busy, duplicate iPad Air target, build.db locked 같은 simulator infra risk만 짧게 검토

대상 파일:
(none)
규칙:
- 구현하지 말고 요청된 support/review/draft만 수행
- 요청 범위를 넓히지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 하지 말 것
- recurring timer, self-spawned heartbeat, idle nag task를 만들지 말 것
- active 상태에서는 ACK, WORKING, DONE, BLOCKED만 짧게 출력할 것

반환 형식:
DEX_REVIEW_READY
역할:
범위:
읽은 파일:
결론:
findings:
defer:
덱스 확인 포인트:

## Follow-up — 2026-06-12T14:00:19Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 서린
범위: release closeout proof
요청: false confidence risk only. identify must-run focused tests, device proof gaps, TestFlight/upload honesty gaps, and release blocker wording. no implementation.

대상 파일:
(none)
규칙:
- 구현하지 말고 요청된 support/review/draft만 수행
- 요청 범위를 넓히지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 하지 말 것
- recurring timer, self-spawned heartbeat, idle nag task를 만들지 말 것
- active 상태에서는 ACK, WORKING, DONE, BLOCKED만 짧게 출력할 것

반환 형식:
DEX_REVIEW_READY
역할:
범위:
읽은 파일:
결론:
findings:
defer:
덱스 확인 포인트:


## Follow-up — 2026-06-12T14:00:20Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: editor workflow regressions in recent release changes
요청: workflow clarity review only. findings first on user-facing subtitle/gap/trackpad/help interactions that could still regress in release. no implementation.

대상 파일:
(none)
규칙:
- 구현하지 말고 요청된 support/review/draft만 수행
- 요청 범위를 넓히지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 하지 말 것
- recurring timer, self-spawned heartbeat, idle nag task를 만들지 말 것
- active 상태에서는 ACK, WORKING, DONE, BLOCKED만 짧게 출력할 것

반환 형식:
DEX_REVIEW_READY
역할:
범위:
읽은 파일:
결론:
findings:
defer:
덱스 확인 포인트:

## Follow-up — 2026-06-12T14:00:59Z

Perform a static analysis and code review of release-critical owner files and recent release commits under /Users/u_mo_c/Documents/taption.
Focus specifically on architecture, state ownership, and rollback risks in the release closeout path for:
1. ContentViewModel (state updates, state sharing, memory leaks, concurrency issues)
2. VideoTimelinePanels (ui-state sync, touch/gesture coordinates, playhead tracking)
3. EditorCanvasView (layout parameters, layout pass performance, hierarchy issues)
4. Recent boundary/helper/release-doc commits (identify them from git log, check for potential regression risks, logic gaps, or rollback possibilities)

No implementation code should be written. Provide only review findings, deferred items, and key verification points for Codex/Dex to check.
Output the report in the requested 반환 형식:
DEX_REVIEW_READY
역할: 한결
범위: release-critical owner files + recent release commits
읽은 파일: [list of files read]
결론: [high level conclusion]
findings: [architectural, state ownership, and rollback risks findings]
defer: [items that can be deferred]
덱스 확인 포인트: [critical verification points for Dex]

Send the final report back to the parent agent using send_message.


## Follow-up — 2026-06-12T23:01:47+09:00

Perform a static analysis and code review under /Users/u_mo_c/Documents/taption.
Role: 한결
Scope: ios/Scripts new simulator run helper + docs/VALIDATION.md
Task: Check rollback risk, naming, and doc sync points of the explicit UDID simulator runner helper.
No implementation.
Output in 반환 형식:
DEX_REVIEW_READY
역할: 한결
범위: ios/Scripts new simulator run helper + docs/VALIDATION.md
읽은 파일:
결론:
findings:
defer:
덱스 확인 포인트:
Send the final report back via send_message.

## Follow-up — 2026-06-12T23:12:07+09:00

You are the Codebase Researcher (JAMMINI). Your mission is to analyze the 6 items listed below under the project /Users/u_mo_c/Documents/taption. Do not make code modifications or write code, just conduct static code analysis and search.
For each item, identify: 1) owner files, 2) likely regression points, 3) focused tests, 4) risky interactions.
1) 자막세그먼트 더블탭 -> 자막세그먼트 편집모드 회귀 원인
2) 자막에디터 모드에서 한 단어 자막일 때 위/아래 화살표로 종료되는 버그 원인
3) 자석강도 현재 -5~5에서 원점/표시/실제 값 매핑을 -10~10 요구사항으로 바꿀 때 건드릴 owner
4) 자막이 무음세그먼트 1개를 덮칠 때 팝업 없이 gap 삭제 + 길이 확장 + 앞 자막에 붙는 규칙 owner
5) 세그먼트 어느 부분이든 long press 시 양쪽 화살표 노랑 + 길이 유지 그림자 + 햅틱 + 이동 미리보기 요구사항과 현재 프로토타입/회귀 상태
6) 두손가락 탭 redo, 세손가락 탭 undo(or current mapped gesture) 시 햅틱 추가 owner

Write your findings to /Users/u_mo_c/Documents/taption/.agents/worker_review_workflows/hotfixes.md and handoff.md under /Users/u_mo_c/Documents/taption/.agents/worker_review_workflows/ and return with the requested 반환 형식 ending with DEX_REVIEW_READY:
DEX_REVIEW_READY
역할: 잼민이
범위: 6-item hotfix analysis
읽은 파일: [list of files]
결론: [conclusion summary]
findings: [detailed findings]
defer: [items deferred]
덱스 확인 포인트: [dex points]

Send the final report back via send_message.

## Follow-up — 2026-06-13T00:12:05+09:00

DEX_TASK_PACKET
역할: 유진
범위: SegmentTimelineBlockView long-press subtitle body path
요청: Review removing subtitle body long-press move/merge gesture that causes stray purple highlighted preview on long press. Need file-scoped risk notes only, no patch. Inspect the following files:
- ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift
- ios/Taption/UI/Release/SegmentTimelineBlockView.swift
- ios/Taption/UX/Release/SubtitleSegmentLongPressMergeGesturePolicy.swift
Write your findings to /Users/u_mo_c/Documents/taption/.agents/worker_review_workflows/long_press_merge_risk.md.

## Follow-up — 2026-06-13T00:16:15+09:00

DEX_TASK_PACKET
역할: 서린
범위: subtitle editor keyboard dismiss vs external enter exit
요청: ACK only after reading owner path. Review subtitle editor exit behavior: iPad software keyboard hide should close editor mode, but external keyboard Enter should close instead. Need file-scoped risk notes only, no patch.

## Follow-up — 2026-06-13T00:20:27+09:00

DEX_TASK_PACKET
역할: 서린
범위: timeline and subtitle-editor keyboard dismiss parity
요청: ACK only after reading owner path. Review making timeline inline edit and subtitle-editor row edit share the same exit contract: iPad software keyboard hide closes mode, external keyboard Enter closes mode. Need file-scoped risk notes only, no patch.

## Follow-up — 2026-06-12T19:02:39Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 한결
범위: Taption hotfix: overwrite gap error, keyboard/floating focus, AV1 playback/export, arrow move preview
요청: ACK first to root. Support review only, no patch. Find likely owner files and regression risks for: silence-including overwrite error subtitle, segment edit keyboard lift, subtitle-editor floating up/down ending edit mode, AV1 input black preview while HEVC export required, arrow long-press move-mode original-length preview. Return concise DEX_REVIEW_READY with files and must-run focused tests.

## Follow-up — 2026-06-12T19:04:56Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 한결
범위: Taption hotfix scope correction
요청: ACK first to root. Scope update: AV1 preview/playback must use the original AV1 asset directly, no compatibility HEVC proxy replacement. Export/burned subtitles must still require HEVC/H.265 output. Support review only, no patch. Re-check owner files and regression tests under this corrected contract.

## Follow-up — 2026-06-13T04:32:19+09:00

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 서린
범위: main ahead 3 release candidate review before 01.00.01
요청: Support review only, no patch, no commit, no push, no TestFlight. Review the local ahead commits and current clean tree for release-blocking risks before version 01.00.01: AV1 direct playback/HEVC export separation, single-gap overwrite popup suppression, keyboard/floating editor behavior, singleEdgeMove/body move timeline regressions, and release version surfaces. Return DEX_REVIEW_READY with concrete blockers only, safe small fixes if any, and must-run verification. Do not broaden.

Your working directory is /Users/u_mo_c/Documents/taption/ios/.agents/reviewer_rc_1/

Your identity:
- Role: 서린 (QA Specialist)
- Subagent type: self

Rules:
- Do not make any code modifications or write code (support/review/draft only).
- Keep context light.
- Output a detailed handoff.md in your working directory and report the findings back.
- Be concise.

## Follow-up — 2026-06-13T19:53:23Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 서린
범위: AV1 first-load thumbnail missing before playback
요청: Support review only, no edits. 증상: AV1 codec 영상은 재생 후 썸네일/프레임이 잘 나오지만 처음 불러온 직후에는 썸네일이 안 나온다. 원인 후보를 초기 warm-up/first frame/preview seek 경로 중심으로 찾아라. AVAssetImageGenerator로 우회하지 말고 SwiftVLC/libVLC software playback path 기준. owner 함수, smallest fix, focused test 후보를 .agents/sentinel/handoffs/ 새 timestamp 파일로 DEX_REVIEW_READY 형식 저장하고 index만 prepend. Chat ACK는 참고용.

## Follow-up — 2026-06-13T20:02:32Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 한결
범위: all Core source review
요청: Support review only, no edits. 모든 Core 소스파일을 직접 산출해서 리뷰: find ios/Taption/Core -type f \( -name '*.swift' -o -name '*.m' -o -name '*.mm' -o -name '*.h' -o -name '*.metal' \) | sort. 범위는 Core/Common, Core/Release, Core/Beta 전체. 관점: architecture/state ownership/memory/resource lifetime/security-scope/export/media/monetization risk. P0/P1 actionable findings만 파일:라인 근거와 함께 작성. 단순 스타일/취향/이미 테스트 있는 내용 제외. 모든 파일을 다 읽었는지 coverage 요약 포함. 결과는 .agents/sentinel/handoffs/ 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장하고 index만 prepend.

## Follow-up — 2026-06-13T20:02:47Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 한결
범위: all UX source review
요청: Support review only, no edits. 모든 UX 소스파일을 직접 산출해서 리뷰: find ios/Taption/UX -type f \( -name '*.swift' -o -name '*.m' -o -name '*.mm' -o -name '*.h' -o -name '*.metal' \) | sort. 범위는 UX/Common, UX/Release, UX/Beta 전체. 관점: editor state machines, timeline drag sessions, snapping/overwrite contracts, keyboard/focus policies, gesture smoothing, undo/redo state. P0/P1 actionable findings만 파일:라인 근거와 함께 작성. 사용자가 반복 지적한 계약(키보드 숨기기, floating buttons, one-gap overwrite, whole-segment move, AV1 seek)은 반드시 회귀 위험 확인. 모든 파일 coverage 요약 포함. 결과는 .agents/sentinel/handoffs/ 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장하고 index만 prepend.

## Follow-up — 2026-06-13T20:02:59Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: all UI source review
요청: Support review only, no edits. 모든 UI 소스파일을 직접 산출해서 리뷰: find ios/Taption/UI ios/Taption/ContentView.swift ios/Taption/TaptionApp.swift -type f \( -name '*.swift' -o -name '*.m' -o -name '*.mm' -o -name '*.h' -o -name '*.metal' \) 2>/dev/null | sort. 범위는 UI/Common, UI/Release, UI/Beta 및 앱 진입 UI. 관점: SwiftUI lifecycle, hit testing, keyboard/layout, video panel AV1 overlay, timeline rendering, gesture conflicts, memory retention via Tasks/closures. P0/P1 actionable findings만 파일:라인 근거와 함께 작성. 반복 회귀 계약(자막세그먼트 키보드 위 lift, floating buttons not dismissing, move cursor, AV1 first thumbnail/scrub)을 반드시 확인. 모든 파일 coverage 요약 포함. 결과는 .agents/sentinel/handoffs/ 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장하고 index만 prepend.

## Follow-up — 2026-06-13T20:04:08Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 서린
범위: all Tests source review
요청: Support review only, no edits. 모든 테스트 소스파일을 직접 산출해서 리뷰: find ios/TaptionTests -type f \( -name '*.swift' -o -name '*.m' -o -name '*.mm' -o -name '*.h' -o -name '*.metal' \) | sort. 범위는 TaptionTests/Core, UX, UI 전체. 관점: critical regression coverage, false confidence, missing owner-path tests for dirty changes, brittle tests, AV1 first thumbnail/scrub, keyboard/floating-button retention, one-gap overwrite, whole-segment move cursor, monetization/ad contracts. P0/P1 actionable findings만 파일:라인 근거와 함께 작성. 모든 파일 coverage 요약 포함. 결과는 .agents/sentinel/handoffs/ 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장하고 index만 prepend.

## Follow-up — 2026-06-13T20:04:22Z

You are 서린 (QA Specialist - All Tests Source Review). Your task is:
1. Conduct a static analysis and code review of all Tests source files in the project.
2. Scope: `ios/TaptionTests` (including Core, UX, UI subdirectories entirely).
3. Identify files using:
   find ios/TaptionTests -type f \( -name '*.swift' -o -name '*.m' -o -name '*.mm' -o -name '*.h' -o -name '*.metal' \) | sort
4. View all files in the scope and perform static review.
5. Focus areas: critical regression coverage, false confidence, missing owner-path tests for dirty changes, brittle tests, AV1 first thumbnail/scrub, keyboard/floating-button retention, one-gap overwrite, whole-segment move cursor, monetization/ad contracts.
6. Write only P0/P1 actionable findings with exact file and line number references.
7. Output findings to `.agents/sentinel/handoffs/` in a new timestamped file (e.g. `20260614-xxxxxx-tests-source-review.md`) in DEX_REVIEW_READY format, prepend the pointer to `.agents/sentinel/handoff.md`, and write a detailed analysis.md and handoff.md inside your working directory: `/Users/u_mo_c/Documents/taption/.agents/reviewer_seorin_tests_audit/`.
8. Strictly support review only: no edits, no patches, no commits.
9. When completed, send_message back to the parent agent (conversation ID: ed6791ce-fda5-451d-a55f-742eee0b4d2a).

Your working directory is: /Users/u_mo_c/Documents/taption/.agents/reviewer_seorin_tests_audit/

## Follow-up — 2026-06-13T20:10:40Z

프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: whole-segment move cursor anchor review
요청: Support review only, no edits. 자막 전체 이동모드가 현재 잘 동작하므로 동작은 보존하고, 드래그 방향별 이동 커서 앵커만 확인하세요. 요구사항: 왼쪽으로 드래그하면 이동 커서는 자막의 왼쪽 시작점에서 시작, 오른쪽으로 드래그하면 자막의 오른쪽 끝점에서 시작. owner 파일은 SubtitleFrameTrackGestureManager+Move.swift, SubtitleFrameTrackView.swift, SubtitleSegmentDragPreviewPolicy.swift, 관련 tests로 한정. 현재 구현에서 cursor frame/x가 어디서 계산되는지, 최소 패치 지점과 필요한 focused test를 DEX_REVIEW_READY로 .agents/sentinel/handoffs/ 새 파일에 남기세요.

HANDOFF_CONTRACT:
1. Chat ACK/WORKING은 참고용이다. 최종 신뢰 기준은 물리 파일이다.
2. review/draft 결과가 있으면 .agents/sentinel/handoffs/ 아래 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장한다.
3. .agents/sentinel/handoff.md는 기존 내용을 절대 overwrite하지 말고, 상단 index pointer만 prepend한다.
4. root conversation에 WORKING을 보내지 않는다. 확실히 ACK를 보낼 수 없으면 chat signal을 생략하고 파일 handoff만 완료한다.

대상 파일:
(none)
규칙:
- 구현하지 말고 요청된 support/review/draft만 수행
- 요청 범위를 넓히지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- root conversation id: aa4dc40d-4c66-45ce-ab51-5d55440a5ba6
- HANDOFF_CONTRACT가 이 규칙 목록보다 우선한다
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 하지 말 것
- recurring timer, self-spawned heartbeat, idle nag task를 만들지 말 것
- active 상태에서는 ACK, WORKING, DONE, BLOCKED만 짧게 출력할 것
- 정말 idle이고 현재 bounded task가 없을 때만 10분 이상 간격으로 새 일감을 요청할 것
- 최신 DEX control update가 오래된 규칙보다 우선이다

반환 형식:
DEX_REVIEW_READY
역할:
범위:
읽은 파일:
결론:
findings:
defer:
덱스 확인 포인트:

## Follow-up — 2026-06-14T05:10:51+09:00

DEX_TASK_PACKET
역할: 유진
범위: whole-segment move cursor anchor review
요청: Support review only, no edits. 자막 전체 이동모드가 현재 잘 동작하므로 동작은 보존하고, 드래그 방향별 이동 커서 앵커만 확인하세요.
요구사항: 왼쪽으로 드래그하면 이동 커서는 자막의 왼쪽 시작점에서 시작, 오른쪽으로 드래그하면 자막의 오른쪽 끝점에서 시작.
owner 파일:
- Taption/UX/Release/SubtitleFrameTrackGestureManager+Move.swift
- Taption/UI/Release/SubtitleFrameTrackView.swift
- Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift
- 관련 tests

태스크:
1. 현재 구현에서 cursor frame/x가 어디서 어떻게 계산되는지 분석하십시오.
2. 왼쪽/오른쪽 드래그 방향에 따라 이동 커서 앵커를 각각 시작점/끝점으로 설정하기 위한 최소 패치 지점과 코드 수정 가이드를 작성하십시오.
3. 관련하여 추가/수정해야 할 focused test 후보들을 발굴하십시오.
4. 분석 및 검토 결과를 `DEX_REVIEW_READY` 형식으로 작성하여 `.agents/sentinel/handoffs/` 디렉토리 아래 새 timestamp 파일(예: `20260614-xxxxxx-whole-segment-move-cursor.md`)에 저장하고, `.agents/sentinel/handoff.md` 상단 인덱스에 이 새 handoff 파일 경로를 prepend하십시오 (기존 handoff.md 내용을 지우거나 overwrite하지 말고 오직 상단 index pointer만 추가해야 합니다).
5. 본인의 working directory인 `/Users/u_mo_c/Documents/taption/.agents/reviewer_yujin_whole_segment_move_cursor/` 아래에 detailed `handoff.md`와 `analysis.md`를 작성하십시오.
6. 완료되면 parent agent (conversation ID: ed6791ce-fda5-451d-a55f-742eee0b4d2a)에게 결과를 보고하는 send_message를 호출하십시오.

규칙:
- 구현하지 말고 요청된 support/review/draft만 수행
- 요청 범위를 넓히지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 하지 말 것
- recurring timer, self-spawned heartbeat, idle nag task를 만들지 말 것
- active 상태에서는 ACK, WORKING, DONE, BLOCKED만 짧게 출력할 것
- 최신 DEX control update가 오래된 규칙보다 우선이다

Working directory: /Users/u_mo_c/Documents/taption/.agents/reviewer_yujin_whole_segment_move_cursor/

## Follow-up — 2026-06-13T20:17:05Z

Fixes and improvements to the subtitle segment editor mode in Taption, resolving UI/UX clipping, handle overlap, focus retention under keyboard, and arrow navigation bugs.

Working directory: /Users/u_mo_c/Documents/taption
Integrity mode: benchmark

## Requirements

### R1. Global Canvas Positioning and Visibility
Move the global canvas timeline slightly upward so it is fully visible and not clipped. Currently, it is drawn in `EditorCanvasView+Widgets.swift` or `VideoTimelinePanels.swift`.

### R2. Resize Handle Visibility
Hide the L-shaped corner resize handle ("ㄴ"자 핸들) when the editor is in subtitle text editing mode (both subtitle editor panel and timeline segment editor). This handle is drawn by `EditorLayoutSplitHandleLayer` in `EditorWidgetLayoutHandleView.swift`. It should be hidden when `editorMode.isEditing` is true.

### R3. Subtitle Editor Panel Frame Adjustments under Keyboard
Modify the frame of the subtitle editor panel when keyboard text editing is active so that the active/selected row is not obscured by the keyboard.
- Adjust the subtitle editor's widget frame height by subtracting the keyboard height during editing, keeping the overall safe area ignored to prevent other layouts from squishing.
- Modify `subtitleEditorWidgetFrame(from:topReservedHeight:)` or the corresponding layout calculations to account for `keyboardHeight` when `isSubtitleEditorTextFocused` or `editingSubtitleEditorID != nil` is true.

### R4. Arrow Navigation Dismiss Bug Fix
Fix the bug where pressing hardware keyboard arrow keys in the subtitle editor row text field causes the editing mode to exit.
- Inside `EditorCanvasView.swift`, the `onMoveUp` and `onMoveDown` callbacks of `GlobalKeyboardShortcutView` are currently bound to `selectAdjacentSubtitle(direction:)`, which terminates editing mode.
- Update these callbacks so that if `editorMode.isEditing` is true, they route to `moveKeyboardNavigationUp()` and `moveKeyboardNavigationDown()` respectively, preserving the editing mode during focus transfer.

## Acceptance Criteria

### UI/UX Layout
- [ ] Global canvas timeline is fully visible without clipping.
- [ ] L-shaped handle is invisible when editing mode (`editorMode.isEditing`) is active.
- [ ] Subtitle editor panel height is adjusted to fit above the keyboard during text editing.

### Keyboard Navigation
- [ ] Pressing Up/Down arrow keys on a hardware keyboard in subtitle editor editing mode successfully transfers focus to the adjacent row without exiting edit mode.

## Follow-up — 2026-06-13T22:52:54Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: subtitle segment move drag-and-drop UX
요청: 자막 이동모드에서 magnet off + silence gap snap disable, subtitle reorder preview moves neighbors immediately, out-of-viewport drag should keep viewport revealing the dragged box. Review changed owner files only and write DEX_REVIEW_READY handoff with findings/tests.

HANDOFF_CONTRACT:
1. Chat ACK/WORKING은 참고용이다. 최종 신뢰 기준은 물리 파일이다.
2. review/draft 결과가 있으면 .agents/sentinel/handoffs/ 아래 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장한다.
3. .agents/sentinel/handoff.md는 기존 내용을 절대 overwrite하지 말고, 상단 index pointer만 prepend한다.
4. root conversation에 WORKING을 보내지 않는다. 확실히 ACK를 보낼 수 없으면 chat signal을 생략하고 파일 handoff만 완료한다.

태스크 상세:
1. 자막 전체 이동모드(Whole-segment move / drag) 시 다음 3가지 UX 개선에 관련된 소스 코드 owner 파일들을 식별하고 분석하십시오:
   - 자막 이동 중 자석 효과 비활성화(magnet off) 및 무음 세그먼트(silence gap) 스냅 비활성화.
   - 자막 순서 재배치 프리뷰 시 이웃 세그먼트들을 즉시 이동(moves neighbors immediately).
   - 뷰포트 영역 밖으로 드래그 시 드래그 중인 박스가 화면에 보이도록 뷰포트를 계속 갱신(out-of-viewport drag should keep viewport revealing the dragged box).
2. 각 항목별로 현재 어떻게 구현되어 있는지 분석하고, 요구사항을 구현하기 위한 최소 패치 지점과 코드 설계 가이드를 도출하십시오.
3. 이 동작을 검증하기 위한 focused unit tests/integration tests 후보들을 제시하십시오.
4. 분석 및 검증 결과 보고서를 `DEX_REVIEW_READY` 형식으로 작성하여 `.agents/sentinel/handoffs/` 디렉토리 아래 새 timestamp 파일(예: `20260614-xxxxxx-drag-drop-ux.md`)로 저장하십시오.
5. `.agents/sentinel/handoff.md` 상단에 새 handoff 파일 경로를 index pointer로 prepend하십시오.
6. 본인의 working directory인 `/Users/u_mo_c/Documents/taption/.agents/reviewer_yujin_drag_drop_ux/` 아래에 detailed `analysis.md`와 `handoff.md`를 작성하십시오.
7. 완료되면 parent agent (conversation ID: ed6791ce-fda5-451d-a55f-742eee0b4d2a)에게 결과를 보고하는 send_message를 호출하십시오.

규칙:
- 구현하지 말고 요청된 support/review/draft만 수행
- 요청 범위를 넓히지 말 것
- dirty worktree 보존
- 사용자에게 보이는 앱 문구는 English 유지
- Simulator는 owner가 명시한 경우에만 기본 검증에 포함
- release/commit/push/account/payment/ad-console decision은 하지 말 것
- recurring timer, self-spawned heartbeat, idle nag task를 만들지 말 것
- active 상태에서는 ACK, WORKING, DONE, BLOCKED만 짧게 출력할 것
- 최신 DEX control update가 오래된 규칙보다 우선이다

## Verification Plan

### Manual Verification
- Deploy to a connected iPad device using `Scripts/install_connected_device.sh`.
- Verify the global canvas positioning, resize handle visibility in editing mode, and subtitle editor frame height when editing with the software keyboard.
- Verify that pressing Up/Down arrow keys on a hardware keyboard navigates rows while remaining in edit mode.

## Follow-up — 2026-06-13T23:08:05Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: subtitle move yellow box vs red dashed insertion UX
요청: 대표님 피드백: 자막 이동모드 long press/drag에서 빨간 점선 위치가 맞고 노란 박스가 너무 앞/뒤로 밀림. 노란 박스를 빨간 점선 기준에 맞추고, 자막 재정렬 preview가 빨간 점선으로 반짝이며 새로고침되는 느낌을 제거해 일반 영상 편집 컷 이동처럼 깔끔하게 보이게 할 owner 파일/테스트 위험만 review. 구현하지 말고 DEX_REVIEW_READY 파일 handoff 작성.

HANDOFF_CONTRACT:
1. Chat ACK/WORKING은 참고용이다. 최종 신뢰 기준은 물리 파일이다.
2. review/draft 결과가 있으면 .agents/sentinel/handoffs/ 아래 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장한다.
3. .agents/sentinel/handoff.md는 기존 내용을 절대 overwrite하지 말고, 상단 index pointer만 prepend한다.
4. root conversation에 WORKING을 보내지 않는다. 확실히 ACK를 보낼 수 없으면 chat signal을 생략하고 파일 handoff만 완료한다.

## Follow-up — 2026-06-13T23:31:40Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: ios/Taption/UI/Release/EditorCanvasView.swift, ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift, ios/Taption/UI/Release/SubtitleEditorRowView.swift, ios/Taption/UI/Release/SubtitleEditorPanelView.swift, ios/Taption/UX/Release/EditorWidgetLayout.swift
요청: file-scoped workflow review only. 자막 세그먼트 에디터 모드에서 글로벌 캔버스가 너무 아래로 밀리고, 이전/다음 화살표 이동 시 선택된 자막 에디터 행이 하단에 가려지며, 자막 에디터 더블클릭이 편집 모드에 진입하지 않는 원인 후보와 안전한 수정 포인트만 정리해줘. 구현하지 말고 handoff만.

HANDOFF_CONTRACT:
1. Chat ACK/WORKING은 참고용이다. 최종 신뢰 기준은 물리 파일이다.
2. review/draft 결과가 있으면 .agents/sentinel/handoffs/ 아래 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장한다.
3. .agents/sentinel/handoff.md는 기존 내용을 절대 overwrite하지 말고, 상단 index pointer만 prepend한다.
4. root conversation에 WORKING을 보내지 않는다. 확실히 ACK를 보낼 수 없으면 chat signal을 생략하고 파일 handoff만 완료한다.

## Follow-up — 2026-06-13T23:42:40Z

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 유진
범위: ios/Taption/UI/Release/SegmentTimelineBlockView.swift, ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift, ios/Taption/UI/Release/SubtitleFrameTrackView.swift, ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift, ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift
요청: workflow review only. 사용자 요청은 자막 이동 모드를 과감히 축소해서 '화살표 꾹 눌러 노란 상태' 경로만 남기고, 나머지 이동 진입/미리보기는 일단 비활성화한 뒤 빨간 점선 기준으로 네모 박스가 따라가게 만드는 것. 어떤 경로를 잠그고 어떤 preview source를 box anchor로 삼아야 안전한지 findings만 handoff로 정리해줘. 구현하지 말 것.

HANDOFF_CONTRACT:
1. Chat ACK/WORKING은 참고용이다. 최종 신뢰 기준은 물리 파일이다.
2. review/draft 결과가 있으면 .agents/sentinel/handoffs/ 아래 새 timestamp 파일에 DEX_REVIEW_READY 형식으로 저장한다.
3. .agents/sentinel/handoff.md는 기존 내용을 절대 overwrite하지 말고, 상단 index pointer만 prepend한다.
4. root conversation에 WORKING을 보내지 않는다. 확실히 ACK를 보낼 수 없으면 chat signal을 생략하고 파일 handoff만 완료한다.

## Follow-up — 2026-06-14T08:43:21+09:00

Read and review the files in the scope:
- ios/Taption/UI/Release/SegmentTimelineBlockView.swift
- ios/Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Move.swift
- ios/Taption/UX/Release/SubtitleSegmentDragPreviewPolicy.swift

The user request is: 자막 이동 모드를 과감히 축소해서 '화살표 꾹 눌러 노란 상태' 경로만 남기고, 나머지 이동 진입/미리보기는 일단 비활성화한 뒤 빨간 점선 기준으로 네모 박스가 따라가게 만드는 것. 어떤 경로를 잠그고 어떤 preview source를 box anchor로 삼아야 안전한지 findings만 정리하시오. 구현은 절대로 하지 마십시오 (Support review only).

Create the files inside `/Users/u_mo_c/Documents/taption/.agents/reviewer_yujin_drag_scaling_review/`:
1. `analysis.md` (detailed explanation of which paths to lock, which preview source to use as box anchor, minimum patch location, UX/workflow risks)
2. `handoff.md` (structured handoff: Observation, Logic Chain, Caveats, Conclusion ending with DEX_REVIEW_READY)

## Follow-up — 2026-06-25T23:27:31+09:00

Taption iPad subtitle editor의 현재 dirty tree (build 73 기준)에서 재생 중 CPU p95 101% 병목, 플레이헤드 꼬리/자막 경계 blur, 120Hz SwiftUI invalidation 폭발, 자막 경계 바운더리 돌파 시 stutter를 종합적으로 해결한다. sync/time/frame 로직 변경이 허용되지만, 120Hz timeline cadence는 유지해야 한다.

Working directory: /Users/u_mo_c/Documents/taption
Integrity mode: development

## Critical Architectural Constraints (from lesson_n_learned.md)

아래 규칙은 실기기 iPad에서 반복적으로 증명된 교훈이며, 이번 최적화에서 반드시 준수해야 한다:

1. **120Hz cadence는 절대 낮추지 않는다.** CPU 압력을 줄이기 위해 60Hz cap을 거는 것은 금지. 120Hz를 유지하면서 tick당 작업량을 줄여야 한다.
2. **Timeline panes는 하나의 playback render clock을 공유한다.** waveform과 subtitle pane이 각각 CADisplayLink를 소유하지 않는다.
3. **Subtitle segment border와 playhead body tail은 하나의 2D renderer owner가 그린다.** SubtitleSegmentTrackCanvasLayer가 segment fill/border를 그리면 playhead body tail도 같은 Canvas가 그린다.
4. **1 physical pixel line is pixel center에 정렬한다** — `(floor(x * scale) + 0.5) / scale`. Edge 정렬이 아닌 center 정렬.
5. **Hard 2D chrome is filled rect primitive로 그린다** — `context.stroke(Path(...))` 사용 금지. 대신 pixel-aligned filled rect를 사용한다.
6. **Canvas border는 opaque-composited color를 사용한다** — 반투명 stroke 및 상시 `compositingGroup()` 금지.
7. **Playback 중 editing cursor(UITextView)는 자막 경계마다 이동하지 않는다.** Selection/visual chrome만 따라가고, 실제 text-view editing target 이동은 playback 정지 후 1회만 수행한다.
8. **재생 중 inline text focus acquisition 금지.** 정지 시점에만 지연 복구한다.
9. **Pixel-align the timeline motion transform, not only the primitives inside it.** 부모 SwiftUI `transformEffect`의 fractional x offset도 `displayScale` 기준으로 정렬한다.
10. **AVPlayerLayer는 이미 GPU 재생 경로이다.** 커스텀 Metal 재생 렌더러를 만들기 전에 CPU-side sync churn을 먼저 줄인다.

## Requirements

### R1. CPU p95 저감
재생 중 메인 스레드 CPU 점유율을 현재 p95 101%에서 p95 65% 이하로 낮춘다. 120Hz timeline cadence를 유지하면서 `addPeriodicTimeObserver` 콜백 빈도, SwiftUI `videoState` 배포 빈도, `emitPlaybackDiagnostic` 메인 스레드 연산을 최적화하여 메인 스레드 부하를 절감한다.

### R2. Playhead tail / segment border blur-free 복원
SubtitleSegmentTrackCanvasLayer가 segment fill, border, playhead body tail을 모두 pixel-aligned filled rect로 그려서, 정지 상태 및 재생 중 모든 프레임에서 iPad Retina 해상도(2x/2.2x) 기준 blur가 발생하지 않도록 한다. 부모 viewport transform도 displayScale 기준으로 정렬한다.

### R3. 120Hz SwiftUI invalidation 격리
playback tick마다 SwiftUI 뷰 트리 전체가 무효화되는 구조를 개선한다. `videoState` @Published 변경이 waveform/ruler/subtitle track 전체를 body 재평가하지 않도록 하되, 120Hz render cadence 자체는 유지한다. Timeline panes가 하나의 playback render clock을 공유하도록 한다.

### R4. Canvas 드로잉 경로 정리
`Canvas(rendersAsynchronously: true)` 전환 시 발생하는 드래그/스크롤 중 렌더링 프레임 불일치 blur 리스크를 해결한다. 동기 Canvas가 blur-free chrome을 보장하는 기본 경로로 유지되거나, 비동기 Canvas를 사용하되 pixel-locked drawing이 깨지지 않는 방법을 구현한다.

### R5. 자막 경계 바운더리 돌파 시 stutter 제거
재생 중 자막 세그먼트 경계를 통과할 때 발생하는 시각적 버벅임(stutter)을 제거한다. `selectedSubtitleID` 변경, active subtitle sync, keyboard focus churn이 메인 스레드에 병목을 주지 않도록 한다. Playback 중 editing target(UITextView)은 이동하지 않고 selection visual만 따라가며, 정지 시 1회 복구한다.

## Acceptance Criteria

### CPU Performance
- [ ] 실기기 iPad에서 60초 연속 재생 후 `playback_performance_sample` 로그의 `process_cpu_p95` ≤ 65
- [ ] 120Hz timeline render cadence가 로그 `effective_render_fps` ≥ 110으로 유지됨
- [ ] `emitPlaybackDiagnostic` 연산이 메인 스레드에서 실행되지 않음 (background queue 격리 확인)

### Pixel-Aligned Blur-Free Chrome
- [ ] 정지 상태에서 프레임 68, 90, 125, 147, 169, 204, 283에 playhead tail과 segment top border가 blur 없이 선명하게 표시됨 (실기기 iPad 스크린샷 증거)
- [ ] 드래그 중 VAD boundary에서 playhead tail이 gray로 표시되지 않고 정상 green 유지
- [ ] `context.stroke(Path(...))` 호출이 SubtitleSegmentTrackCanvasLayer의 hard chrome 경로에 존재하지 않음

### SwiftUI Invalidation
- [ ] playback tick에서 `SegmentTimelineBlockView.body` 재평가 횟수가 자막 경계 통과 시에만 발생 (초당 0~3회 수준, 30회/초 아님)
- [ ] waveform/ruler pane이 독립 CADisplayLink 대신 공유 render clock을 사용

### Boundary Stutter
- [ ] 재생 중 자막 경계 통과 시 `text_view_dismantled_unregistered` / `keyboardWillHide` / `reacquire` 이벤트 시퀀스가 발생하지 않음
- [ ] playback 중 `editingTimelineSubtitleID` 변경이 0회 (정지 후에만 변경)

### Build / Test
- [ ] `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` 성공
- [ ] 기존 단위 테스트 모두 통과
- [ ] 실기기 iPad 설치 및 60초 재생 테스트 성공
