# Taption iPad/iPhone Editor

터치 기반 iPad/iPhone 자막 편집기이며, 데스크탑 AI Subtitle Studio의 편집 흐름을 모바일에 맞게 포팅하는 프로젝트다.

## Start Here
- 새 채팅에서는 `AGENTS.md` 하나만 업로드하면 된다.
- 다른 문서는 Codex가 로컬에서 필요할 때 참조하면 된다.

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
Scripts/capture_simulator_snapshot.sh
Scripts/list_test_devices.sh
Scripts/install_connected_device.sh
Scripts/write_morning_report.sh
```

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
```

## Document Map
- `AGENTS.md`: 단일 부트스트랩
- `ACTION_ITEMS.md`: 현재 queue
- `CODEMAP.md`: 파일 owner 지도
- `test_case.md`: QA 규칙
- `test_result.md`: 최신 useful verification
- `FILE_STRUCTURE.md`: 구조 기준
- `complete_action_item.md`: 완료 이력 archive

## Artifacts
- logs: `Reports/Logs/`
- snapshots: `Reports/Snapshots/`
- morning report: `Reports/Morning/latest.md`
