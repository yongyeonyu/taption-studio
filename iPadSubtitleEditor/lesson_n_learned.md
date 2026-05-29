# lesson_n_learned.md

이 파일은 iPad/iPhone 앱 개발 중 반복하면 안 되는 판단 실수, 검증 실수, UX 오판을 저장한다.

## 사용 규칙

- `ACTION_ITEMS.md` 실행 또는 새 아이디어 발굴 전에 이 파일과 `waste_action_item.md`를 먼저 확인한다.
- 같은 실수를 다시 검토하려면 새 기기, 새 OS, 새 fixture, 새 계측처럼 이전 결론을 뒤집을 근거를 먼저 적는다.
- lesson은 짧게 남기되, 가능하면 원인, 금지할 반복 행동, 다시 해야 할 검증을 함께 적는다.
- 앱 사용자 표시 문구는 영어로 유지한다. 이 문서는 대표님 판단용이므로 한국어를 허용한다.

## Lessons Learned

### 2026-05-27

- UX 백로그 정리 요청은 구현으로 확장하지 않는다.
  - 이유: 대표님이 "지금 실행하지 말고", "액션아이템에 추가"라고 말한 항목은 다음 채팅/자동 실행을 위한 queue 정리다.
  - 다음 원칙: `ACTION_ITEMS.md`와 `temp_action_item.md`만 갱신하고, `git diff --check`로 문서 무결성만 확인한다.

- connected iPad 설치가 가능할 때는 `Scripts/install_connected_device.sh`가 build, install, launch까지 한 번에 처리한다.
  - 이유: 현재 연결된 iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`는 2026-05-27 기준 provisioning/signing이 통과했고 앱 실행까지 성공했다.
  - 다음 원칙: 설치 요청이 오면 먼저 `Scripts/list_test_devices.sh` 또는 `xcrun devicectl list devices`로 기기를 확인하고, 같은 스크립트로 로그를 `Reports/Logs/device-*.log`에 남긴다.

### 2026-05-25

- `FORCE_KEYBOARD_LAYOUT` 스냅샷을 실제 키보드 표시 증거로 보고하지 않는다.
  - 이유: 해당 플래그는 레이아웃만 키보드 대응 상태로 바꾸며, 실제 iOS 소프트 키보드가 올라온 것은 아니다.
  - 다음 원칙: 키보드 기능 보고에는 실제 `TextField` focus, 시뮬레이터 소프트 키보드 표시, 스냅샷 증거를 함께 확인한다.

- 시뮬레이터 키보드 스냅샷은 하드웨어 키보드 연결 상태를 먼저 확인한다.
  - 이유: Mac hardware keyboard 연결이 켜져 있으면 앱의 텍스트 필드가 focus 되어도 소프트 키보드가 화면에 보이지 않을 수 있다.
  - 다음 원칙: 키보드 스냅샷 스크립트는 필요 시 `ConnectHardwareKeyboard=false`를 적용하고, 스냅샷에서 실제 키보드가 보이는지 눈으로 확인한다.

- 자막 에디터 편집과 타임라인 세그먼트 편집의 키보드 레이아웃을 섞지 않는다.
  - 이유: 자막 에디터는 상단 에디터가 유지되고 키보드가 하단 영역을 덮는 UX이고, 타임라인 세그먼트 편집은 waveform/segments를 키보드 위로 재배치하는 UX다.
  - 다음 원칙: `EditorKeyboardFocusContext.subtitleEditor`와 `.timeline`을 분리해서 검증한다.

- UI 테스트 runner 실패를 곧바로 앱 기능 실패로 단정하지 않는다.
  - 이유: 이 프로젝트에서는 `IDELaunchParametersSnapshot: no debugger version` 및 simulator clone launch 오류가 반복된 적이 있다.
  - 다음 원칙: UI runner가 불안정하면 unit/build/snapshot으로 기능 경로를 따로 검증하고, runner 안정화는 별도 트랙으로 남긴다.

- 데스크탑과 다르게 구현한 타임라인 UX는 반드시 이유를 남긴다.
  - 이유: 대표님은 데스크탑 앱의 자막 세그먼트/다이아몬드/화살표 UX를 기준으로 피드백한다.
  - 다음 원칙: 모바일 터치, Pencil, iOS 키보드, 저사양 기기 성능 때문에 다른 결정을 했으면 `ACTION_ITEMS.md`, `CODEMAP.md`, 또는 관련 Docs에 근거를 남긴다.
