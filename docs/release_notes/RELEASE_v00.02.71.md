# Taption 00.02.71 (275)

- Release app version: `00.02.71`
- Document version: `00.02.71-ios`
- App build number: `275`
- Delivery request: `QUE004W312` / `ALL004E311`: main commit/push, TestFlight and iPad.
- Candidate source: `ee5ce22d7c4f675a5a75a3d0dd0e58342b7a415b`, recorded after freeze in `ios/Reports/QUE004W312/candidate-275/`; later evidence-only commits are separate from app source.

## Changes

- Cap the portrait caption queue at 740pt instead of filling the entire available width. Narrower regions still constrain the panel.
- Preserve bottom placement, the side opposite Special controls, three-row expanded height, collapsed transport height and existing buttons/styles. Landscape width remains 480pt.
- Retain274 correction-learning, original recognition, queue/group project and export behavior. No additional feature or schema change.

## Evidence status

- Before cut: changed geometry compiled in generic iOS Debug with exit0; frozen source hashes and documentation checks passed. Existing layout expectations were adjusted; no new tests were added.
- Prior274: signed developer/TestFlight install/full-SHA, ASC VALID/Internal/tester screens and correction UI passed for that source. These do not prove275's changed width.
- Focused275: exact seven layout tests and the version checkpoint passed8/8, failed0/skipped0; all requested selectors and the zero-execution gate were verified. No new tests were added.
- Developer275: canonical build/signature/install/launch/full-SHA screen passed. Portrait logical width740pt has AX outer frame `-0,994,741,321`; three full48pt rows fit a170pt viewport with filenames, metadata and44pt action controls. Collapsed frame `-0,1260,741,54` stays at the bottom. Transport/Special controls do not overlap; landscape-to-portrait returns the same frame. Exact RemoteControl UI host passed1/1 separately from product observations.
- Distribution275: clean candidate main commit/push, archive/export/upload exit0, verified archive/IPA signature/version/build/full SHA. ASC build `09b29415-a1dd-41f5-9127-4aad505546cd` is VALID and belongs to Internal with one tester. Actual group screen shows275/testing; tester screen shows installed00.02.71(275) on the target iPad Pro12.9(6th)/iOS27.0.1. English/Korean beta notes were saved. GitHub branch protection is false and CI list is empty; no bypass or CI-pass claim.
- TestFlight275: install/Open/launch/full-SHA screen and the same portrait queue frame passed; exact UI host passed1/1. First help tap immediately after cold launch did not open help, so the subsequent version lookup failed and later commands did not execute. Preserved that command trace, observed the current editor, then confirmed identity with a settled tap. This is not crash evidence or a universal startup/keyboard pass.
- Preservation: queue and correction suggestions remained byte-identical across UI/developer/TestFlight installs; stopped/ready23/archived20 and738 observations/10 prior dismissals were retained. Queue processing and editing were not started. Archive warnings and the SwiftCompile exit0/no-output diagnostic are retained; final archive succeeded.
- Evidence: `ios/Reports/QUE004W312/candidate-275/delivery-verdict.json`, focused/physical/TestFlight xcresults and selector reports, layout/source screenshots, archive/IPA verdicts, ASC API/browser readbacks and data preservation checks. QUE004W312 was removed from temp after its width criteria passed. Other layout combinations and existing feature gates remain open.
- OPEN: real recognition-original save/reopen, learned correction/application/Undo, dynamic Rules count Korean localization, group edited-child roundtrip, active queue cancellation/completed archival, external output/source bytes, performance/memory/thermal/background and human editing/listening.
- Deferred by owner: help/iPhone and unavailable original21 camera MP4 lossless/A-V/proxy linkage. No simulator restoration or source/result deletion.
