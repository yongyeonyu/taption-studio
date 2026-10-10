# Taption 00.03.04 (308)

- Release app version: `00.03.04`
- Document version: `00.03.04-ios`
- App build number: `308`
- Request: `CUT010F378`, owner-reported false cut at frame 2177.
- Candidate source: `d16256dec752e2dfcc27c5072c24ced358c028c6`, recorded in `ios/Reports/CUT010F378/candidate-308.json` before the device build. Later documentation commits are not installed app revisions.
- Delivery scope: main commit/push, connected iPad install and verification. TestFlight is outside this request.

## Changes

- Check sealed motion candidates against five consecutive original frames before displaying a split. Reject continuous same-scene motion while retaining isolated small edits and incomplete evidence.
- Share the request-local decision between progressive display, recovery and final commit so a rejected frame cannot reappear during completion.
- Preserve source FPS and the first-PTS clock, the sealed engine/API, project format, default analysis route and original media.

## Evidence status

- Simulator source/build: r1 built successfully and ran all 11 requested selectors, with 10 passing and one source-clock fixture failure. The fixture had requested a frame inside a leading empty edit. Corrected r2 built and passed its exact 1/1 selector; all 11 unique focused checks are now covered. No app code changed for that fixture repair.
- Original inspection on unchanged 307: eight 241-frame regions were captured. Frame 2177 and seven other nominated boundaries are continuous motion; 2030 is an actual scene change. The old 230-frame reference contained these false positives, so reference equivalence is not ground-truth accuracy.
- Main commit/push, device build/signing, normal install/launch and installed Help readback passed for this exact candidate. Native iPad tests passed all three exact selectors, rejecting eight inspected motion candidates while preserving real cut 2030.
- The normal app's bounded UI run rejected 2177 before display and retained 2030 and 2533. First displayed cut: 198.125 seconds. The input is a saved NLE composition, so this is not a same-input benchmark against the earlier raw-asset run. Final completion remains open.
- Read-only preservation comparison passed: 177 original project files and all 91 files in the 57/78 queues have identical bytes/hashes. The saved verification project still had its prior 231 clips and 490 real captions at that snapshot, before subsequent user edits.
- Both UI harness sessions ended with signal kill (one failed selector each); the normal app remained alive and continued analysis. Further automation, installation and relaunch were suspended for user editing. The user explicitly chose to leave analysis running. No completed handoff marker was written.
- Artifacts and selector verdicts: `ios/Reports/CUT010F378/`.

## Candidate-specific unproved gates

- The isolated LED-screen change at frame 5456 remains `CUT010S379`; it is retained by this motion veto to preserve small actual edits.
- The 29:56 analysis is still running at the recorded observation. Final cuts, total duration, cancel response and saved cold reopening on this candidate remain unproved. Earlier full-run results belong to their recorded candidates.
- The user's later silence-plus interaction report is tracked as `SUB010A380`; this installed candidate does not contain a fix for it.
- The unavailable 159291-frame original remains open. The shorter source does not close that gate.
- No TestFlight processing, group visibility or client install is implied.
