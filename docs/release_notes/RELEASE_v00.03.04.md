# Taption 00.03.04 (308)

- Release app version: `00.03.04`
- Document version: `00.03.04-ios`
- App build number: `308`
- Request: `CUT010F378`, owner-reported false cut at frame 2177.
- Candidate source: the main admission commit containing this version. Its exact SHA is recorded in `ios/Reports/CUT010F378/candidate-308.json` before the device build.
- Delivery scope: main commit/push, connected iPad install and verification. TestFlight is outside this request.

## Changes

- Check sealed motion candidates against five consecutive original frames before displaying a split. Reject continuous same-scene motion while retaining isolated small edits and incomplete evidence.
- Share the request-local decision between progressive display, recovery and final commit so a rejected frame cannot reappear during completion.
- Preserve source FPS and the first-PTS clock, the sealed engine/API, project format, default analysis route and original media.

## Evidence status

- Simulator source/build: r1 built successfully and ran all 11 requested selectors, with 10 passing and one source-clock fixture failure. The fixture had requested a frame inside a leading empty edit. Corrected r2 built and passed its exact 1/1 selector; all 11 unique focused checks are now covered. No app code changed for that fixture repair.
- Original inspection on unchanged 307: eight 241-frame regions were captured. Frame 2177 and seven other nominated boundaries are continuous motion; 2030 is an actual scene change. The old 230-frame reference contained these false positives, so reference equivalence is not ground-truth accuracy.
- New candidate main admission, device build/signing, exact native selectors, installed readback and visible behavior: pending. Original projects and the 57/78 queues were copied before evidence capture; final preservation comparison is pending.
- Artifacts and selector verdicts: `ios/Reports/CUT010F378/`.

## Candidate-specific unproved gates

- The isolated LED-screen change at frame 5456 remains `CUT010S379`; it is retained by this motion veto to preserve small actual edits.
- A full 29:56 analysis on this candidate has not been run. Earlier timing, full-run and caption-preservation results belong to their recorded candidates.
- The unavailable 159291-frame original remains open. The shorter source does not close that gate.
- No TestFlight processing, group visibility or client install is implied.
