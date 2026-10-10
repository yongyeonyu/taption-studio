# Taption 00.03.00 (304)

- Release app version: `00.03.00`
- Document version: `00.03.00-ios`
- App build number: `304`
- Request: `SNP010L373`, `DEV010I374`.
- Source: the clean main candidate commit containing this version set; admission and full SHA are recorded in Reports/DEV010I374/candidate-304.json before building.
- Delivery: the owner explicitly approved auto-snap repair, main commit/push, connected iPad install and verification. No TestFlight upload is requested.

## Changes

- Turning Subtitle Auto Snap from OFF to ON after analysis now aligns the current captions to existing internal cuts in one undoable edit. Keep source FPS, caption identities/text/speakers and non-cut gaps.
- Publish the source-overlay projection once before returning from the setting callback. Preserve the edit through undo, redo and project persistence.
- Keep active analysis/recognition and transient editing transactions in control; log why post-analysis application was applied, unchanged or skipped.
- Retain the previous bounded long-video cut analysis and caption preparation/cost improvements.

## Evidence status

- Source freeze: Reports/SNP010L373/source-freeze.json. Exact Simulator12/12 PASS, failed/skipped/missing0, including5 new post-toggle tests and7 regression tests. Reports/SNP010L373/focused-fix-r1-verdict.json.
- Baseline303 on iPad: exact7/7 PASS. This predates the auto-snap repair and is only a comparison baseline. Reports/DEV010I374/native-r1-verdict.json.
- Candidate304 build, installed version/SHA, focused native execution and physical OFF/ON/Undo/save/reopen are pending separate readbacks.
- Existing iPad settings, Documents/project and BatchCaptionQueue were copied and hashed before installation. Physical editing uses a copy under Documents/DEV010I374.

## Candidate-specific unproved gates

- The original44-minute159291-frame input, Whisper cold/warm model inference, thermal/energy improvement and listening quality retain their prior independent gates in temp.md.
- No TestFlight processing, Internal visibility or client install is implied.
