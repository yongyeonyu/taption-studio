# test_result.md

이 문서는 **최신 useful verification snapshot만** 남긴다. 오래된 상세 이력은 `Reports/Logs/`, `Reports/Snapshots/`, git history에 맡긴다.

## Current Verification Snapshot
- date: `2026-05-31`
- branch: `pr-upstream-upgrade`
- release target: `Release v00.00.02 hotfix batch`
- workspace: current UX hotfix + paired-import permission recovery batch validated for commit/push; generated `build/` output remains excluded

## Focused Proof Already Collected
- voice retry suppression
  - `ContentViewModelTests` 145 passed
- paired video + subtitle import recovery
  - `PairedFileResolverTests` + `ContentViewModelTests` 163 passed
  - `2026-05-31` decorated subtitle companion lookup now prefers the plain canonical MP4 over derived `_자막입힘` / `_자막소스` video variants
  - `2026-05-31` device logs confirmed iOS granted MP4 scope only; folder-scope fallback now re-presents the picker and reloads the matching SRT after access is granted
- touch-widget completion / sensitivity / viewport behavior
  - `TimelineTrackpadCompletionPolicyTests` / `TimelineTrackpadGesturePolicyTests` / `TimelineViewportStateTests` 40 passed
  - UI smoke `testTrackpadDragKeepsMovedFrameAfterRelease` 1 passed
  - `2026-05-31` playback-centered drag-start jump hotfix: generic iOS app build + generic iOS test build passed without simulator
  - release 직전 connected iPad install succeeded; launch retry was blocked because the physical device was locked
- split subtitle preview parity + boundary/playhead snap
  - `SubtitleTimelineRowsTests` 67 passed
- undo / redo focus-to-change
  - `ContentViewModelTests` + `SubtitleEditHistoryFocusResolverTests` 150 passed

## Device / Runtime Notes
- connected iPad install은 `2026-05-31` playback-centered drag-start jump hotfix까지 다시 확인됨
- latest launch attempt stopped with `RequestDenied / Locked` because the physical iPad was locked.
- connected iPad에서 `TimelineViewportStateTests`만 직접 실행하려 하면 현재 `com.soseolgayumossi.iPadSubtitleEditorUITests.xctrunner` provisioning 부재 때문에 스킴 빌드 단계에서 중단된다.
- `iPadSubtitleEditorTests` 타깃 단독 build는 현재 기존 `unable to resolve Swift module dependency to a compatible module: 'iPadSubtitleEditor'` 오류로 실패한다.
- 남은 큰 제품 결정은 웨이브폼 amplitude 표시 정책이다.

## Useful Artifacts
- latest morning report: `Reports/Morning/latest.md`
- latest generic snapshots:
  - `Reports/Snapshots/latest.png`
  - `Reports/Snapshots/latest_app.png`
- latest touch-widget drag smoke log:
  - `Reports/Logs/ui-test-trackpad-edge-drag-release.log`
- split preview proof:
  - `Reports/Snapshots/split-popup-preview-final.png`
- device logs:
  - `Reports/Logs/device-build.log`
  - `Reports/Logs/device-install.log`
  - `Reports/Logs/device-launch.log`

## Current Gap
- 남은 큰 제품 결정은 웨이브폼 amplitude 표시 정책이다.
