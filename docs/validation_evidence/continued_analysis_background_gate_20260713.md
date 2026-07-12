# Continued analysis background gate — 2026-07-13

## Result

- Build/device: Taption `01.01.88 (220)`, iPad Pro 12.9-inch (6th generation), iPadOS 26.5.
- `BGContinuedProcessingTaskRequest` handler registration: PASS (`registered=true`).
- Submission and system start: PASS (`route=continued_processing`, `status=running`).
- Actual AVFoundation cut-analysis continuation during eight seconds on Home: FAIL/open.
- Background GPU entitlement/signing: BLOCKED by the current provisioning profile.

## Runtime evidence

Session `4CEC576F-FA64-404B-84BB-9ACAE481A061`:

- `15:58:44.050Z` `clip_analysis_scan_started`, 180-second real media, 5,400 frames.
- `15:58:44.052Z` unique handler registered with wildcard permit, `registered=true`.
- `15:58:44.052Z` request submitted; `15:58:44.092Z` system task started.
- `15:58:46.333Z` scene entered `background` at progress approximately `0.565`.
- Sixteen progress records followed, ending at `0.583689` at `15:58:46.553Z`.
- No more progress occurred before the scene returned `active` at `15:58:54.789Z`.
- A detached top-level cut worker produced the same stop, rejecting inherited MainActor execution as the primary cause.

Artifacts:

- `ios/Reports/XCResult/continued-analysis-background-detached-220.xcresult`
- `ios/Reports/Logs/continued-analysis-background-detached-ui-220.log`
- `ios/Reports/Logs/continued-analysis-gpu-generic-220.log` (expected provisioning failure)

## Signing evidence

Adding the official `com.apple.developer.background-tasks.continued-processing.gpu` entitlement caused the generic device build to fail because `iOS Team Provisioning Profile: com.taption.app` does not include Background GPU Access. The entitlement was removed so the repository remains buildable and shippable.

## Acceptance boundary

Do not call this feature complete until the App ID and provisioning profile expose Background GPU Access, the request conditionally asks for `.gpu` on a supported device, and Auto Caption, VAD, and cut analysis each show progress throughout Home/lock/app-switch intervals and complete after reactivation. User force-quit remains outside the iOS guarantee.
