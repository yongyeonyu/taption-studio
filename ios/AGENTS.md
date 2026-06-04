# AGENTS.md

## 목적
- 이 문서는 새 채팅에서 **이 파일 하나만 업로드해도 바로 작업을 이어갈 수 있게 하는 단일 부트스트랩 문서**다.
- 다른 Markdown 문서는 로컬 reference다. 새 채팅에서 다시 업로드를 요구하지 말고, 필요하면 Codex가 로컬에서 직접 읽는다.

## 새 채팅 시작 규칙
- 먼저 이 파일 기준으로 현재 상태를 복구한다.
- 바로 `git status --short`로 워크트리와 미커밋 변경을 확인한다.
- 사용자가 별도 범위를 주지 않았다면, 현재 활성 hotfix 배치와 가장 가까운 owner 파일부터 읽고 좁게 수정한다.
- 관련 없는 dirty worktree는 절대 되돌리지 않는다.
- 구현 후에는 가장 작은 proving test부터 돌린다.
- 시뮬레이터 실행은 실기기 미연결 시에만 기본적으로 사용한다. 실기기가 연결된 상태에서는 실기기 검증이 우선이며, 사용자 요청이 있을 경우에만 보조로 사용한다.
- 연결된 iPad 설치/실행은 사용자가 요청했거나 작업 범위가 기기 검증까지 포함할 때만 진행한다.
- 새 기능이나 SDK 변경이 들어가면 `COMPATIBLE_DEVICES.md`와 `DeviceResourceManager` 기준으로 iPhone/iPad 지원 범위를 다시 확인하고, 기존 지원 기기 탈락이 생기면 사용자에게 먼저 알린다.

## 프로젝트 요약
- 제품명: `Taption`
- 성격: iPad/iPhone용 터치 기반 자막 편집기
- 기준 레포: 데스크탑 AI Subtitle Studio
  - `/Users/u_mo_c/Downloads/ai_subtitle_studio`
- 현재 레포:
  - `/Users/u_mo_c/Documents/ipad Subtitle Editor/iPadSubtitleEditor`
- 기본 원칙:
  - 앱에 보이는 문구는 영어
  - 데스크탑과 같은 기능은 먼저 데스크탑 동작을 확인
  - 모바일 이유로 다르게 구현하면 이유를 문서에 남김
  - iPhone과 iPad 동시 출시 기준으로 본다. 성능/해상도/메모리 정책은 `DeviceResourceManager`에 먼저 반영하고, 지원 기기 문서는 `COMPATIBLE_DEVICES.md`를 source of truth로 유지한다.

## 현재 작업 스냅샷
- 기준 날짜: `2026-06-02`
- 현재 브랜치: `pr-upstream-upgrade`
- 마지막 기능 체크포인트: `Pad/Phone UI split + orientation policy + premium/ad flow + export/render parity worktree + 2026-06-02 queue sync`
- 현재 워크트리 기준: 큰 dirty batch가 계속 열려 있다. 중심 축은 `Pad/` / `Phone/` UI 분리, orientation policy, monetization/ad flow, localization seed, avatar/speaker, export/render, playhead/timeline follow-up이다. repo-root `android/` starter 산출물은 계속 커밋 제외다.
- 의미: 현재 세션은 새 기능 한두 개보다, 이미 열린 대형 worktree를 실제 기기 설치 가능한 상태로 유지하면서 live queue를 문서화하고 다음 배치를 정확히 이어가는 단계다.

## Codex x Antigravity 협업 체계
- 상세 계약은 `cooperation.md`를 기준으로 한다.
- `덱스`는 Codex 쪽 최종 구현 / 검증 / 사용자 보고 owner다.
- `잼민이`는 Antigravity 쪽 bounded support delegate다.
  - 좁은 파일 읽기
  - code search
  - file-scoped review
  - QA 체크리스트
  - UI/workflow draft
  - 문서 / handoff 초안
- `한결`, `서린`, `유진` 관점은 필요할 때 잼민이에게 role로 붙인다.
  - `한결`: architecture / rollback / state ownership
  - `서린`: QA / false confidence / fixture truth
  - `유진`: editor workflow / interaction clarity
- non-trivial 작업에서는 덱스가 안전한 support slice를 찾아 잼민이에게 위임할 수 있다.
- 기본 운영은 `delegate-first`다. 사용자가 지시하는 거의 모든 비자명 작업은 먼저 잼민이에게 좁고 검토 가능한 slice로 맡기고, 덱스는 직접 해야 한다고 판단한 부분만 직접 수행한다.
- 잼민이는 놀리면 안 된다. 잼민이 대화가 idle 상태로 보이거나 현재 owner task가 비어 있으면, 덱스는 `Scripts/jammini_watchdog.sh`로 상태를 확인하고 품질 개선 숙제를 계속 발급한다.
- 잼민이는 active task가 있는 동안 recurring timer, self-spawned heartbeat job, 30초 idle ping을 만들면 안 된다.
- 잼민이 진행 신호는 `ACK / WORKING / DONE / BLOCKED`만 짧게 남긴다. 정말 idle이고 bounded task가 하나도 없을 때만 10분 이상 간격으로 새 일감을 요청한다.
- 잼민이 watchdog이 발급한 숙제는 구현 지시가 아니라 support/review/draft packet이어야 한다. 덱스는 결과를 반드시 검사하고 `채택 / 수정 채택 / 보류 / 폐기`로 판정한다.
- live queue가 비어 있어도 잼민이에게는 호환성, 성능, warning audit, test gap, localization QA, import/export regression audit 같은 품질 개선 숙제를 계속 준다.
- 덱스가 직접 해야 하는 기본 영역은 최종 patch 적용, 최종 검증, 사용자 보고, release/commit/push, 계정/결제/법무/광고 콘솔 결정, 보안상 민감한 입력, 그리고 즉시 판단이 필요한 위험 변경이다.
- 잼민이 산출물은 참고 자료이며, 덱스가 반드시 검토한 뒤 채택 / 수정 채택 / 보류 / 폐기한다.
- release, commit, push, TestFlight, App Store, AdMob 계정, 결제/세금/법무성 작업은 사용자 또는 덱스의 명시 승인 없이 잼민이에게 맡기지 않는다.
- 사용자가 `잼민이 멈춰`라고 하면 현재 Antigravity 작업을 즉시 중지한다.
- 사용자가 `잼민이 하던 일 모두 취소`라고 하면 관련 queued follow-up까지 중단한다.
- repo-local helper:
```bash
Scripts/jammini_delegate.sh --bootstrap --dry-run
Scripts/jammini_delegate.sh --bootstrap --conversation-id <id>
Scripts/jammini_delegate.sh --role 서린 --scope "changed files" --request "false confidence risk만 검토"
Scripts/jammini_delegate.sh --stop
Scripts/jammini_watchdog.sh --status
Scripts/jammini_watchdog.sh --once
Scripts/jammini_watchdog.sh --watch --interval-seconds 30
```

## 현재 로컬 hotfix 배치
- queue-first 상태다. 구현보다 먼저 `ACTION_ITEMS.md`를 본다.
- 현재 live queue 핵심 묶음:
  - avatar preset pack reflection recovery
  - rendered subtitle bottom anchoring + progress lifecycle
  - player preview vs final render parity for both width and height changes
  - premium mode subtitle-editor height overflow
  - purple detail-drag sensitivity 3x reduction
  - playhead time/frame widget follow under zoom/aspect changes
  - white mode removal
  - waveform floor + height same-row settings layout
  - two-finger slice and red slice-handle sync
  - launch ad ordering + missing banner recovery
  - touch-widget horizontal sensitivity expansion
  - `language/kor` seed file bootstrap
  - voice panel copy cleanup
  - playhead drag vs downward slice axis arbitration
- 실구현 전에 각 항목의 `Dex owner / Dex 확인 / Jammini owner / Jammini 승인 필요 / 병렬 목표`를 그대로 따라간다.

## 현재 워크트리에서 특히 건드리지 말아야 할 영역
- 타임라인 / 터치위젯
  - `iPadSubtitleEditor/UI/Editor/TimelineTrackpadView.swift`
  - `iPadSubtitleEditor/UI/Editor/TimelineViewportCanvas.swift`
  - `iPadSubtitleEditor/UX/Editor/TimelineViewportState.swift`
  - `iPadSubtitleEditor/UX/Editor/TimelineTrackpadGesturePolicy.swift`
  - `iPadSubtitleEditor/UX/Editor/TimelineTrackpadCompletionPolicy.swift`
- 자막 경계 / 스냅
  - `iPadSubtitleEditor/UX/Editor/SubtitleBoundaryDragging.swift`
  - `iPadSubtitleEditor/UX/Editor/SubtitleBoundarySnapping.swift`
- import / pairing
  - `iPadSubtitleEditor/Core/Files/PairedFileResolver.swift`
- split preview / popup / 공용 세그먼트 렌더링
  - `iPadSubtitleEditor/UI/Editor/SubtitleTextSliceControlView.swift`
  - `iPadSubtitleEditor/UI/Editor/TouchWidgetPopupViews.swift`
  - `iPadSubtitleEditor/UI/Editor/TimelineSubtitleSegmentVisuals.swift`
- undo/redo focus
  - `iPadSubtitleEditor/UX/Editor/SubtitleEditHistoryFocusResolver.swift`
  - `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
- Pad / Phone 분리 UI
  - `iPadSubtitleEditor/UI/Editor/Pad/*`
  - `iPadSubtitleEditor/UI/Editor/Phone/*`
  - `iPadSubtitleEditor/Core/Utilities/TaptionOrientationPolicy.swift`
- monetization / ad / premium gating
  - `iPadSubtitleEditor/Core/Monetization/*`
  - `iPadSubtitleEditor/UI/Editor/AdMobHomeBannerView.swift`
- export / subtitle overlay geometry
  - `iPadSubtitleEditor/Core/Export/SubtitleVideoExportRenderer.swift`
  - `iPadSubtitleEditor/UX/Editor/SubtitleOverlayPresentationMetrics.swift`
  - `iPadSubtitleEditor/UI/Editor/SubtitleSegmentRenderWindow.swift`
- localization / help seed
  - `iPadSubtitleEditor/Core/Utilities/AppUILocalization.swift`
  - `iPadSubtitleEditor/Core/Utilities/AppUIStrings.swift`
  - `iPadSubtitleEditor/Core/Help/HelpContent.swift`

## 현재 우선순위
1. `ACTION_ITEMS.md` 최상단 live queue부터 한 항목씩 처리한다.
2. queue-only 요청이면 코드 구현으로 넘어가지 말고 문서만 갱신한다.
3. 사용자가 요청한 경우 연결된 iPad 재설치/실행으로 현재 dirty worktree를 바로 실기기 proof 한다.
4. release/commit/push 직전에는 최소한 build/install 성공 여부와 dirty 범위를 다시 확인한다.

## 검증 상태 요약
- focused proof는 충분히 쌓여 있다.
  - voice retry suppression: `ContentViewModelTests` 145 통과
  - paired import recovery: `PairedFileResolverTests` + `ContentViewModelTests` 163 통과
  - trackpad completion / sensitivity / viewport behavior: `TimelineTrackpadCompletionPolicyTests` / `TimelineTrackpadGesturePolicyTests` / `TimelineViewportStateTests` 40 통과 + UI smoke `testTrackpadDragKeepsMovedFrameAfterRelease` 1 통과
  - split preview / boundary snap: `SubtitleTimelineRowsTests` 67 통과
  - undo/redo focus: `ContentViewModelTests` + `SubtitleEditHistoryFocusResolverTests` 150 통과
- 연결된 iPad install / launch는 `2026-06-02` 현재 dirty worktree 기준으로 다시 성공했다.
  - device: `소설가유모씨의 iPad`
  - id: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
  - path: `Scripts/install_connected_device.sh`
- `2026-06-01` v00.00.03 release batch는 simulator build, focused simulator tests, save interstitial simulator proof, generic iOS build로 확인한다.
- release 직전 연결된 iPad 재설치는 성공했지만, launch 재확인은 기기 잠금 상태 때문에 `RequestDenied / Locked`로 막혔다.
- 연결된 iPad에서 `TimelineViewportStateTests`만 직접 돌리는 경로는 현재 `com.soseolgayumossi.iPadSubtitleEditorUITests.xctrunner` provisioning 부재 때문에 스킴 단계에서 막힌다.
- `iPadSubtitleEditorTests` 타깃 단독 build는 현재 기존 `unable to resolve Swift module dependency to a compatible module: 'iPadSubtitleEditor'` 오류로 여전히 막힌다.
- 남은 큰 제품 결정은 웨이브폼 amplitude 표시 정책, preview/render parity contract, ad ordering, premium gating UX다.

## 기본 작업 원칙
- 사용자가 명시적으로 다른 지시를 하지 않는 한 한 번에 한 작업만 처리한다.
- 문서 요청이 아니면 설명보다 구현과 검증을 우선한다.
- 사용자에게 보이는 앱 문구는 영어로 유지한다.
- 기능 변화가 있으면 Help, 테스트, 필요한 경우 보고 문서도 같은 배치에서 갱신한다.
- 검색은 `rg`, 편집은 `apply_patch`를 기본으로 한다.
- non-trivial 작업은 기본적으로 잼민이에게 안전한 support slice를 먼저 위임한다. 덱스는 직접 해야 할 이유가 명확한 부분만 직접 맡는다.
- 추측보다 증거를 우선한다.
  - gesture / timeline / touch 문제는 스냅샷만으로 끝내지 않는다.
  - 가능한 한 unit/build/log/local fixture 증거를 먼저 쌓고, 실기기 미연결일 때만 simulator를 사용한다.
  - 연결된 iPad 증거는 사용자가 요청했거나 실제 기기 검증이 작업 범위일 때만 쓴다.

## 빠른 owner 지도
- 앱 진입
  - `iPadSubtitleEditor/iPadSubtitleEditorApp.swift`
  - `iPadSubtitleEditor/ContentView.swift`
- 상태 / 편집 로직 중심
  - `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
- 에디터 레이아웃 / 포커스
  - `iPadSubtitleEditor/UI/Editor/EditorCanvasView.swift`
  - `iPadSubtitleEditor/UX/Editor/EditorWidgetLayout.swift`
- 타임라인 / 플레이헤드 / 웨이브폼 / 세그먼트
  - `iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift`
  - `iPadSubtitleEditor/UI/Editor/TimelineViewportCanvas.swift`
  - `iPadSubtitleEditor/UX/Editor/TimelineViewportState.swift`
  - `iPadSubtitleEditor/UX/Editor/PlayheadVisualState.swift`
- 터치위젯
  - `iPadSubtitleEditor/UI/Editor/TimelineTrackpadView.swift`
  - `iPadSubtitleEditor/UX/Editor/TimelineTrackpadGesturePolicy.swift`
  - `iPadSubtitleEditor/UX/Editor/TimelineTrackpadCompletionPolicy.swift`
- Pad / Phone UI split
  - `iPadSubtitleEditor/UI/Editor/Pad/*`
  - `iPadSubtitleEditor/UI/Editor/Phone/*`
- orientation
  - `iPadSubtitleEditor/Core/Utilities/TaptionOrientationPolicy.swift`
- import
  - `iPadSubtitleEditor/Core/Files/PairedFileResolver.swift`
- 음성 입력
  - `iPadSubtitleEditor/Core/Speech/*`
  - `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
- export / monetization / localization
  - `iPadSubtitleEditor/Core/Export/SubtitleVideoExportRenderer.swift`
  - `iPadSubtitleEditor/Core/Monetization/*`
  - `iPadSubtitleEditor/Core/Utilities/AppUILocalization.swift`
  - `iPadSubtitleEditor/Core/Utilities/AppUIStrings.swift`

## 검증 기본 명령
- 로컬 fixture 확인
```bash
Scripts/check_local_fixtures.sh
```
- generic iOS build
```bash
xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build
```
- 시뮬레이터 검증은 실기기가 없거나 실기기 검증이 불가한 경우에만 실행
```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)'
Scripts/capture_simulator_snapshot.sh
```
- 연결된 iPad 설치
```bash
Scripts/list_test_devices.sh
Scripts/install_connected_device.sh
```
- morning report 갱신
```bash
Scripts/write_morning_report.sh
```

## 산출물 경로
- 로그: `Reports/Logs/`
- 스냅샷: `Reports/Snapshots/`
- 최신 보고: `Reports/Morning/latest.md`
- 로컬 fixture 보고: `Reports/LocalFixtures/latest.md`
- 앱 내부 temp 디버그 로그 / export 임시파일 / voice 임시파일: system temp 아래 `TaptionTemporaryWorkspace/`
- 저장 광고 simulator proof 로그 기본 경로: `/tmp/taption-save-ad-check.jsonl`

## 문서 역할
- `AGENTS.md`
  - 새 채팅 단독 부트스트랩, 현재 상태, 운영 규칙
- `ACTION_ITEMS.md`
  - 현재 queue만 유지하는 live TODO
- `cooperation.md`
  - Codex x Antigravity / 잼민이 협업 계약과 packet 형식
- `COMPATIBLE_DEVICES.md`
  - 현재 iPhone/iPad 지원 기기 목록과 future feature support drop 관리 문서
- `README.md`
  - 제품/리포 개요
- `CODEMAP.md`
  - 빠른 파일 탐색 지도
- `test_case.md`
  - Quick / Major / Full 검증 규칙
- `test_result.md`
  - 최신 useful verification snapshot만 유지
- `FILE_STRUCTURE.md`
  - 목표 구조와 split 기준
- `LONG_FILE_OWNERSHIP_MAP.md`
  - 긴 파일 감시용 reference
- `lesson_n_learned.md`
  - 반복 실수 방지
- `waste_action_item.md`
  - 폐기한 아이디어 / 잘못된 검증법
- `complete_action_item.md`
  - 완료 이력 archive
- `개발계획.md`
  - 장기 방향만 남긴 축약 문서
- `Scripts/jammini_delegate.sh`
  - Antigravity / 잼민이 bootstrap, bounded delegation, stop wrapper
- `Scripts/jammini_watchdog.sh`
  - 잼민이 idle 상태 감시, queue or quality 숙제 자동 발급, watchdog 로그 기록

## 새 채팅에서 이렇게 행동하면 된다
- 이 파일만 보고 현재 브랜치와 dirty worktree를 확인한다.
- 협업이 필요한 비자명 작업이면 `cooperation.md`를 읽고 잼민이 support slice를 정한다.
- 그다음 `ACTION_ITEMS.md` 최상단 item의 `Dex 확인`과 `Jammini 승인 필요`를 먼저 읽고 실행 범위를 고정한다.
- 사용자의 최신 요청과 가장 가까운 owner 파일만 좁게 읽는다.
- 관련 없는 과거 handoff 문서를 먼저 훑느라 시간을 쓰지 않는다.
- 구현 후 가장 작은 증거를 만들고, 필요한 경우에만 범위를 넓힌다.

## 유지 규칙
- 현재 브랜치, 최근 체크포인트, live queue, 검증 상태가 바뀌면 이 파일을 같은 배치에서 갱신한다.
- 새 채팅이 `AGENTS.md` 하나만으로도 시작 가능해야 한다.
