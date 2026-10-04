# Taption 00.02.71 (275)

- Release app version: `00.02.71`
- Document version: `00.02.71-ios`
- App build number: `275`
- Delivery request: `QUE004W312` / `ALL004E311`: main commit/push, TestFlight and iPad.
- Candidate source: recorded after freeze in `ios/Reports/QUE004W312/candidate-275/`; later evidence-only commits are separate from app source.

## Changes

- Cap the portrait caption queue at 740pt instead of filling the entire available width. Narrower regions still constrain the panel.
- Preserve bottom placement, the side opposite Special controls, three-row expanded height, collapsed transport height and existing buttons/styles. Landscape width remains 480pt.
- Retain274 correction-learning, original recognition, queue/group project and export behavior. No additional feature or schema change.

## Evidence status

- Before cut: changed geometry compiled in generic iOS Debug with exit0; frozen source hashes and documentation checks passed. Existing layout expectations were adjusted; no new tests were added.
- Prior274: signed developer/TestFlight install/full-SHA, ASC VALID/Internal/tester screens and correction UI passed for that source. These do not prove275's changed width.
- OPEN275: exact focused layout/version tests, clean candidate developer build/signing/install/full-SHA, physical width/three-row/control/rotation/collapse evidence, archive/export/upload/VALID/Internal group/tester readback and TestFlight iPad install/launch.
- OPEN: real recognition-original save/reopen, learned correction/application/Undo, dynamic Rules count Korean localization, group edited-child roundtrip, active queue cancellation/completed archival, external output/source bytes, performance/memory/thermal/background and human editing/listening.
- Deferred by owner: help/iPhone and unavailable original21 camera MP4 lossless/A-V/proxy linkage. No simulator restoration or source/result deletion.
