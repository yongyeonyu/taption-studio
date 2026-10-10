# Taption 00.03.00 (304)

- Release app version: `00.03.00`
- Document version: `00.03.00-ios`
- App build number: `304`
- Request: `SNP010L373`, `DEV010I374`.
- Source: clean main candidate `e066425b9f4318abf19a416ced4119d0320e4b87`; admission is in Reports/DEV010I374/candidate-304.json. Later evidence-only commits are separate.
- Delivery: the owner explicitly approved auto-snap repair, main commit/push, connected iPad install and verification. No TestFlight upload is requested.

## Changes

- Turning Subtitle Auto Snap from OFF to ON after analysis now aligns the current captions to existing internal cuts in one undoable edit. Keep source FPS, caption identities/text/speakers and non-cut gaps.
- Publish the source-overlay projection once before returning from the setting callback. Preserve the edit through undo, redo and project persistence.
- Keep active analysis/recognition and transient editing transactions in control; log why post-analysis application was applied, unchanged or skipped.
- Retain the previous bounded long-video cut analysis and caption preparation/cost improvements.

## Evidence status

- Source freeze: Reports/SNP010L373/source-freeze.json. Exact Simulator12/12 PASS, failed/skipped/missing0, including5 new post-toggle tests and7 regression tests. Reports/SNP010L373/focused-fix-r1-verdict.json.
- Baseline303 on iPad: exact7/7 PASS. This predates the auto-snap repair and is only a comparison baseline. Reports/DEV010I374/native-r1-verdict.json.
- Candidate304 canonical build/signature/embedded SHA PASS; normal app installed/launched and registry00.03.00/304 confirmed. Exact native13/13 PASS, failed/skipped/missing0. Reports/DEV010I374/native-304-verdict.json and artifact-304.json.
- Existing iPad settings, Documents/project and BatchCaptionQueue remained byte-identical after installation:2248 files/611122635 bytes, including57/78 queues. Reports/DEV010I374/preservation-304-verdict.json. Runtime app_launched also reports00.03.00/304. A separate project copy was prepared under Documents/DEV010I374; no physical edits executed.

- UI runner initialization failed awaiting the iPad passcode prompt for Enable UI Automation. No touch command executed. Direct Help SHA and physical OFF/ON/Undo/save/reopen remain pending device authentication; normal304 was restored after the attempt. Reports/DEV010I374/ui-r1-verdict.json.

## Candidate-specific unproved gates

- The original44-minute159291-frame input, Whisper cold/warm model inference, thermal/energy improvement and listening quality retain their prior independent gates in temp.md.
- No TestFlight processing, Internal visibility or client install is implied.
