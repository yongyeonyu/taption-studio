# Next Chat Prompt - v01.00.19

아래 내용을 새 Codex 채팅 첫 메시지로 사용한다.

```text
대표님 작업 이어받기.

AGENTS.md를 먼저 읽고, 즉시 다음을 확인해라:
1. git status --short --branch
2. docs/agent_communication/scripts/jammini_watchdog.sh --status
3. git log -1 --oneline

현재 레포:
/Users/u_mo_c/Documents/taption

현재 릴리즈 체크포인트:
- Taption v01.00.19 / build 75
- TestFlight: VALID / INTERNAL_ONLY
- delivery UUID: 7919fed2-fa94-433b-8ee8-44d4b6384376

중요 증거:
- release note: docs/release_notes/RELEASE_v01.00.19.md
- latest validation: docs/quality_validation/test_result.md
- handoff: docs/workflow_operations/HANDOFF.md
- live queue: docs/planning_queue/ACTION_ITEMS.md
- completed queue archive: docs/planning_queue/complete_action_item.md
- archive: ios/Reports/Archives/Taption-01.00.19-75.xcarchive
- IPA: ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa
- upload log: ios/Reports/Logs/testflight-upload-01.00.19-75.log

이번 릴리즈에 포함된 핵심:
- docs 폴더 재분류 및 docs hub 정리
- ACTION_ITEMS.md live queue-only 정리
- 완료 proof를 complete_action_item.md로 이관
- Debug/Beta-only real-device validation harness 추가
- root implementation_plan.md / ORIGINAL_REQUEST.md / ios/ORIGINAL_REQUEST.md archive 이동
- AV1 validation matrix audit token 판정 수정

통과한 검증:
- git diff --check
- docs/agent_communication/scripts/jammini_watchdog.sh --status
- ios/Scripts/check_agent_harness.sh
- python3 ios/Scripts/test_audit_av1_current_path.py
- python3 ios/Scripts/test_audit_nle_goal_completion.py
- python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready
- python3 -m unittest discover ios/Scripts -p 'test_*.py'
- cd ios && Scripts/validate_version.sh
- focused simulator version test
- generic iOS build
- Release generic iOS build
- TestFlight archive/export/upload

주의:
- TestFlight upload/VALID는 delivery proof다. connected-iPad runtime behavior proof와 동일하게 말하지 마라.
- Release generic build에는 iOS 18 `Bundle.main.appStoreReceiptURL` deprecation warning이 남아 있으며, TestFlight/internal-channel 판정 보존 때문에 post-release cleanup으로 추적한다.
- 실기기 UX/재생/편집 회귀가 들어오면 최신 iCloud/app-container/automation-input 로그부터 확인해라.
- 관련 없는 dirty worktree는 절대 되돌리지 마라.
```
