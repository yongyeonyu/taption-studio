# Taption iPad/iPhone Editor

터치 기반 iPad/iPhone 자막 편집기이며, 데스크탑 AI Subtitle Studio의 편집 흐름을 모바일에 맞게 포팅하는 프로젝트다.

## Start Here
- 새 채팅에서는 `AGENTS.md` 하나만 업로드하면 된다.
- 다른 문서는 Codex가 로컬에서 필요할 때 참조하면 된다.
- `잼민이` / Antigravity 협업이 필요한 작업은 `cooperation.md`와 `Scripts/jammini_delegate.sh`를 사용한다.
- 잼민이는 active task 중에는 30초 timer ping을 만들지 않고 `ACK / WORKING / DONE / BLOCKED`만 남긴다.

## Current Status
- branch: `pr-upstream-upgrade`
- last committed checkpoint: `92ac759`
- workspace: local hotfix batch가 누적된 dirty 상태
- current focus:
  - touch-widget / timeline interaction stabilization
  - paired import recovery
  - voice retry suppression
  - split preview / undo-redo focus polish

## Product Rules
- 사용자에게 보이는 앱 문구는 영어
- 데스크탑 parity가 있는 기능은 먼저 데스크탑 동작을 확인
- gesture / timeline / playback 변경은 좁은 테스트와 실앱 증거를 함께 남김

## Frequent Commands
```bash
Scripts/check_local_fixtures.sh
Scripts/list_test_devices.sh
Scripts/install_connected_device.sh
Scripts/write_morning_report.sh
```

```bash
xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build
```

Simulator commands are opt-in only, not default verification:

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
Scripts/capture_simulator_snapshot.sh
```

## Document Map
- `AGENTS.md`: 단일 부트스트랩
- `ACTION_ITEMS.md`: 현재 queue
- `cooperation.md`: Codex x Antigravity 협업 계약
- `CODEMAP.md`: 파일 owner 지도
- `test_case.md`: QA 규칙
- `test_result.md`: 최신 useful verification
- `FILE_STRUCTURE.md`: 구조 기준
- `complete_action_item.md`: 완료 이력 archive
- `Scripts/jammini_delegate.sh`: 잼민이 bootstrap/delegation/stop helper

## Jammini Delegation
```bash
Scripts/jammini_delegate.sh --bootstrap --dry-run
Scripts/jammini_delegate.sh --bootstrap --conversation-id <id>
Scripts/jammini_delegate.sh --role 서린 --scope "changed files" --request "false confidence risk만 검토"
Scripts/jammini_delegate.sh --stop
Scripts/jammini_watchdog.sh --watch --interval-seconds 30
```

## Artifacts
- logs: `Reports/Logs/`
- snapshots: `Reports/Snapshots/`
- morning report: `Reports/Morning/latest.md`
