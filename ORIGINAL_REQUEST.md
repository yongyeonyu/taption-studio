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
