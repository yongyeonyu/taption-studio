# Taption 01.06.63 (695)

- Release app version: `01.06.63`
- Document version: `01.06.63-ios`
- App build number: `695`

This candidate restores the app-wide rule that every user-visible mutation is
published before its owning main-actor input callback returns.

## Immediate editor input publication

- Subtitle popup actions execute in the button callback; only the cosmetic
  progress reset remains delayed.
- Low-zoom pencil/F2 entry publishes zoom and edit-mode state in the same input
  callback instead of scheduling a second toggle.
- Edit-mode boundary jumps publish selection, logical editing target, caret
  intent and timeline focus immediately. Only UIKit responder acquisition is
  coalesced after publication.
- The UIKit-backed volume slider updates its SwiftUI binding and release
  callback directly without a redundant main-queue hop.

## Contract and regression coverage

- `EDITOR_INPUT_CALLBACK_VISIBILITY.md` defines the app-wide publication order,
  allowed follow-up work and release semantics.
- CODEMAP, validation routing and the timeline skill point to the contract.
- `EditorInputCallbackVisibilityContractTests` pins all four corrected paths.

## Device diagnosis

- The pre-fix iPad `01.06.62 (694)` app-container log contains 4 subtitle
  boundary-drag sessions and 66 preview updates. The first retained subtitle
  render follows the preview callback, while popup-open windows contain no
  subtitle delete/merge action event.
- Collected evidence:
  `ios/Reports/stage2-input-callback-694/20260801-045558-ipad-694-before-fix-latest.jsonl`.

## Required gates

- Pass version and documentation validation.
- Execute the focused input-callback, popup, boundary-jump, zoom and volume
  suites with nonzero execution.
- Pass the release checkpoint and a serialized signed iOS Release build.
- Commit and push the complete candidate before connected-iPad installation.
- Install, launch and read back `01.06.63 (695)` on the connected iPad.
- Keep install/readback separate from direct physical interaction observation.

## Evidence status

- Version and documentation validation pass for `01.06.63 (695)`.
- The focused simulator regression executes 100 tests with 100 passed, 0
  failed and 0 skipped. Evidence:
  `ios/Reports/20260801-stage2-input-callback.xcresult`.
- The release checkpoint executes 1 test with 1 passed, 0 failed and 0 skipped.
  Evidence: `ios/Reports/20260801-695-release-checkpoint.xcresult`.
- The signed Release build, connected-iPad install/readback and post-fix
  physical interaction remain post-commit gates.
