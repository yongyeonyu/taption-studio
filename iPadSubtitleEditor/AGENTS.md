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
- 시뮬레이터 실행은 사용자가 원할 때만 한다. 기본 검증에는 포함하지 않는다.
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
- 기준 날짜: `2026-06-01`
- 현재 브랜치: `pr-upstream-upgrade`
- 마지막 기능 체크포인트: `save interstitial before SRT save + temp workspace logging + speaker-color SRT save/import + iPhone/iPad resource manager`
- 현재 워크트리 기준: release 직전에는 iPad app 쪽 monetization/help/speaker/export/temp-diagnostics/resource-manager 변경이 한 배치로 묶여 있었다. repo-root `android/` starter 산출물은 계속 커밋 제외다.
- 의미: iPad/iPhone 공용 앱 기준으로 free/premium, help localization, speaker/avatar, SRT color save/import, export, temp diagnostics, device compatibility/resource allocation, save interstitial이 한 release batch에 합쳐졌다.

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
```

## 현재 로컬 hotfix 배치
- 터치위젯 드래그 종료 시 플레이헤드가 튀지 않도록 마지막 drag frame 유지
- 터치위젯 감도 개선
  - one-finger pan dead zone 축소
  - dead zone을 넘긴 첫 이동량 carryover 반영
- 웨이브폼 / 룰러 직접 드래그 스크럽 경로 복구
- 영상/자막 세트 import 복구
  - `PairedFileResolver.swift` 한글 파일명 / percent-encoding / `/var` vs `/private/var` 정규화
  - decorated subtitle companion 탐색 시 `_자막입힘` / `_자막소스` 같은 파생 영상보다 plain canonical MP4를 우선
  - iOS가 sibling SRT 권한을 막으면 containing folder 권한을 요청해 세트 로드를 완료
- 음성 인식 성공 후 늦게 도착한 실패 이벤트가 `retry`를 덮지 못하도록 수정
- 자막 경계 드래그 시 플레이헤드 magnet / stop 후보 추가
- split subtitle popup 미리보기를 실제 세그먼트 렌더링 경로와 정렬
- undo / redo 후 변경된 자막 구간으로 포커싱
- 터치위젯 가장자리 드래그가
  - 처음/끝에 잠깐 자연스럽게 붙고
  - 드래그 시작 프레임 + drag delta만으로 단순하게 이어지도록 정리
- 재생 중 터치위젯 드래그 시작이 playback-centered visual offset을 그대로 이어받도록 정렬
  - 첫 move에서 플레이헤드가 왼쪽으로 튀던 회귀 수정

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

## 현재 우선순위
- `ACTION_ITEMS.md`의 live queue는 비어 있다.
1. 현재 dirty worktree를 review / refactor / release candidate로 정리한다.
2. iPad generic build와 Android `testDebugUnitTest + assembleDebug + connectedDebugAndroidTest + lintDebug`를 release gate로 유지한다.
3. 사용자가 요청하면 연결된 iPad 재설치/실행으로 실기기 proof를 추가한다.
4. 저장 직전 full-screen interstitial proof는 sample AdMob unit + simulator automation log로 먼저 확인하고, 실제 AdMob fill 최종 proof는 연결된 실기기에서 다시 확인한다.

## 검증 상태 요약
- focused proof는 충분히 쌓여 있다.
  - voice retry suppression: `ContentViewModelTests` 145 통과
  - paired import recovery: `PairedFileResolverTests` + `ContentViewModelTests` 163 통과
  - trackpad completion / sensitivity / viewport behavior: `TimelineTrackpadCompletionPolicyTests` / `TimelineTrackpadGesturePolicyTests` / `TimelineViewportStateTests` 40 통과 + UI smoke `testTrackpadDragKeepsMovedFrameAfterRelease` 1 통과
  - split preview / boundary snap: `SubtitleTimelineRowsTests` 67 통과
  - undo/redo focus: `ContentViewModelTests` + `SubtitleEditHistoryFocusResolverTests` 150 통과
- 연결된 iPad install / launch는 `2026-05-31` edge-drag verification 배치까지 다시 확인됨
- `2026-06-01` v00.00.03 release batch는 simulator build, focused simulator tests, save interstitial simulator proof, generic iOS build로 확인한다.
- release 직전 연결된 iPad 재설치는 성공했지만, launch 재확인은 기기 잠금 상태 때문에 `RequestDenied / Locked`로 막혔다.
- 연결된 iPad에서 `TimelineViewportStateTests`만 직접 돌리는 경로는 현재 `com.soseolgayumossi.iPadSubtitleEditorUITests.xctrunner` provisioning 부재 때문에 스킴 단계에서 막힌다.
- `iPadSubtitleEditorTests` 타깃 단독 build는 현재 기존 `unable to resolve Swift module dependency to a compatible module: 'iPadSubtitleEditor'` 오류로 여전히 막힌다.
- 남은 큰 제품 결정은 웨이브폼 amplitude 표시 정책이다.

## 기본 작업 원칙
- 사용자가 명시적으로 다른 지시를 하지 않는 한 한 번에 한 작업만 처리한다.
- 문서 요청이 아니면 설명보다 구현과 검증을 우선한다.
- 사용자에게 보이는 앱 문구는 영어로 유지한다.
- 기능 변화가 있으면 Help, 테스트, 필요한 경우 보고 문서도 같은 배치에서 갱신한다.
- 검색은 `rg`, 편집은 `apply_patch`를 기본으로 한다.
- non-trivial 작업은 기본적으로 잼민이에게 안전한 support slice를 먼저 위임한다. 덱스는 직접 해야 할 이유가 명확한 부분만 직접 맡는다.
- 추측보다 증거를 우선한다.
  - gesture / timeline / touch 문제는 스냅샷만으로 끝내지 않는다.
  - 가능한 한 unit/build/log/local fixture 증거를 먼저 쌓고, simulator는 사용자 요청이 있을 때만 쓴다.
  - 연결된 iPad 증거는 사용자가 요청했거나 실제 기기 검증이 작업 범위일 때만 쓴다.

## 빠른 owner 지도
- 앱 진입
  - `iPadSubtitleEditor/iPadSubtitleEditorApp.swift`
  - `iPadSubtitleEditor/ContentView.swift`
- 상태 / 편집 로직 중심
  - `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`
- 에디터 레이아웃 / 포커스
  - `iPadSubtitleEditor/UI/Editor/EditorCanvasView.swift`
- 타임라인 / 플레이헤드 / 웨이브폼 / 세그먼트
  - `iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift`
  - `iPadSubtitleEditor/UI/Editor/TimelineViewportCanvas.swift`
  - `iPadSubtitleEditor/UX/Editor/TimelineViewportState.swift`
- 터치위젯
  - `iPadSubtitleEditor/UI/Editor/TimelineTrackpadView.swift`
  - `iPadSubtitleEditor/UX/Editor/TimelineTrackpadGesturePolicy.swift`
  - `iPadSubtitleEditor/UX/Editor/TimelineTrackpadCompletionPolicy.swift`
- import
  - `iPadSubtitleEditor/Core/Files/PairedFileResolver.swift`
- 음성 입력
  - `iPadSubtitleEditor/Core/Speech/*`
  - `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`

## 검증 기본 명령
- 로컬 fixture 확인
```bash
Scripts/check_local_fixtures.sh
```
- generic iOS build
```bash
xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build
```
- 시뮬레이터 검증은 사용자가 명시 요청한 경우에만 실행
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

## 새 채팅에서 이렇게 행동하면 된다
- 이 파일만 보고 현재 브랜치와 dirty worktree를 확인한다.
- 협업이 필요한 비자명 작업이면 `cooperation.md`를 읽고 잼민이 support slice를 정한다.
- 사용자의 최신 요청과 가장 가까운 owner 파일만 좁게 읽는다.
- 관련 없는 과거 handoff 문서를 먼저 훑느라 시간을 쓰지 않는다.
- 구현 후 가장 작은 증거를 만들고, 필요한 경우에만 범위를 넓힌다.

## 유지 규칙
- 현재 브랜치, 최근 체크포인트, live queue, 검증 상태가 바뀌면 이 파일을 같은 배치에서 갱신한다.
- 새 채팅이 `AGENTS.md` 하나만으로도 시작 가능해야 한다.
