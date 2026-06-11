# test_result.md

이 문서는 **최신 useful verification snapshot만** 남긴다. 오래된 상세 이력은 `Reports/Logs/`, `Reports/Snapshots/`, git history에 맡긴다.

## Current Verification Snapshot
- date: `2026-06-04`
- branch: `main`
- release target: `Taption identity cleanup + code-review fix batch`
- workspace: live `Taption` rename follow-through, helper script/doc truth repair, test target rename cleanup, waveform/app-environment warning reduction; generated `build/` output remains excluded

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
- current identity/build proof
  - `2026-06-04` generic iOS build passed with `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO`
  - `2026-06-04` live docs/helper scripts realigned to `taption.xcodeproj` / `Taption` / `com.taption.app`
  - `2026-06-04` test target filenames/classes realigned to `TaptionTests` / `TaptionUITests`

## Device / Runtime Notes
- connected iPad install은 `2026-06-02` dirty worktree 기준으로 다시 성공했으며, 최신 장치 identity는 `소설가유모씨의 iPad` / `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`다.
- latest physical-device launch blocker note remains historical: one prior retry stopped with `RequestDenied / Locked` because the iPad was locked.
- connected iPad에서 `TimelineViewportStateTests`만 직접 실행하려 하면 현재 `com.taption.appUITests.xctrunner` provisioning 부재 때문에 스킴 빌드 단계에서 중단된다.
- `TaptionTests` 타깃 단독 build failure note is historical reference only and should be rechecked live before acting on it.
- `2026-06-04` batch는 simulator/device rerun 없이 generic iOS build + live identity/document proof 중심으로 마감한다.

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
- 남은 큰 제품 결정은 웨이브폼 amplitude 표시 정책이며, Swift 6/AVFoundation warning 잔량은 future cleanup batch로 분리 관리하는 편이 안전하다.
