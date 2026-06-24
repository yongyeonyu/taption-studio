# Taption Metal Performance Implementation Plan

이 문서는 다음 작업자가 이 파일과 `optimize.md`만 읽고 Metal 성능 개선
목표를 바로 실행할 수 있도록 유지한다. 완료된 과거 작업 로그는 이 파일에
남기지 않는다.

## Goal

Metal을 기본 타임라인 렌더링 backend로 유지하면서 iPad 편집/재생 성능을
높인다.

범위:

- 기본 backend는 `metal`.
- SwiftUI rollback은 `AISS_TIMELINE_RENDER_BACKEND=swiftui`로 유지한다.
- UIKit input overlay, Metal boundary chrome, on-demand chrome, render-only
  drag preview는 별도 gate 전까지 기본 off로 유지한다.
- 앱에 보이는 UI/UX 문구와 동작은 성능 개선 때문에 바꾸지 않는다.
- commit, push, archive, TestFlight upload는 사용자가 다시 명시 요청할
  때만 한다.

## Start Protocol

항상 먼저 실행한다.

```bash
git status --short --branch
ios/Scripts/jammini_watchdog.sh --status
```

그 다음 현재 Metal 기본값이 유지되는지 확인한다.

```bash
rg -n "defaultTimelineRenderBackend|AISS_TIMELINE_RENDER_BACKEND" ios/Taption ios/TaptionTests ios/TaptionUITests
```

Dirty worktree가 있으면 되돌리지 말고, 현재 변경이 Metal default/performance
목표와 관련 있는지 먼저 분류한다.

## Current Operating Assumptions

- `TimelineRenderPerformanceTuning.defaultTimelineRenderBackend`는 `.metal`
  이어야 한다.
- `AISS_TIMELINE_RENDER_BACKEND=swiftui`는 즉시 rollback proof에 사용할 수
  있어야 한다.
- `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=0`
- `AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=0`
- `AISS_TIMELINE_ON_DEMAND_HANDLES=0`
- `AISS_TIMELINE_ON_DEMAND_CHROME_OVERLAYS=0`
- `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=0`
- Metal 성능 개선은 render path, packet generation, diagnostics cost,
  invalidation frequency, input routing cost 순서로 좁게 진행한다.

## Execution Order

### P3. Real iPad Verification

목표: 시뮬레이터 proof와 별도로 실제 iPad에서 Metal 기본 경로의 성능과
터치감을 확인한다.

우선 최신 iCloud 로그 확인:

```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt' -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
```

실기기 설치/실행:

```bash
cd ios && Scripts/list_test_devices.sh
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh
```

실기기 Metal 로그 수집:

```bash
cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-metal-default Scripts/collect_device_automation_log.sh
```

필수 확인:

- latest app launch timestamp가 설치 이후인지 확인.
- app/input log session id가 일치하는지 확인.
- backend가 `metal`인지 확인.
- `display_hz`가 가능한 장비에서 120으로 잡히는지 확인.
- playback frame-drop p95, drop count, CPU p95를 기록.
- boundary drag, diamond drag, whole-segment move, keyboard hide, playhead tail
  동작을 같은 세션에서 확인.

현재 gate 상태:

- `2026-06-24 14:46:35 +0900` 최신 iCloud 로그
  `TaptionLogs-20260624-144635.txt`는 build `64` / backend `swiftui`로
  기록되어 Metal 기본 proof로 인정하지 않는다.
- 연결된 iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`는 `unavailable`이라
  최신 Metal dirty build 설치/실행 proof를 아직 만들 수 없다.
- iPad가 available이 되면 위 설치/수집 명령부터 다시 실행한다.

SwiftUI rollback comparison:

```bash
cd ios && AISS_TIMELINE_RENDER_BACKEND=swiftui \
  DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E \
  DEVICE_LABEL=ipad-swiftui-rollback \
  Scripts/collect_device_automation_log.sh
```

### P4. Metal Input And Boundary Chrome Promotion

기본 Metal render path가 실기기에서 통과하기 전까지 promotion 금지.

첫 promotion 후보:

```bash
AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1
AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=0
```

두 번째 promotion 후보:

```bash
AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1
AISS_TIMELINE_METAL_BOUNDARY_HANDLE_CHROME=1
```

각 후보는 11인치, 13인치, 실기기에서 boundary/diamond/segment move proof가
있어야 다음 단계로 이동한다.

## Global Validation Gate

코드 변경 후 항상:

```bash
git diff --check
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
```

문서만 바꾼 경우에는 `git diff --check`만 필수다.

## Completion Rule

완료된 항목은 이 파일에서 삭제한다. 증거는 `docs/test_result.md` 또는
해당 report/log/result bundle 경로에 남긴다. 이 파일에는 다음 실행자가
바로 수행해야 할 open work만 남긴다.
