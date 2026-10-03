# Taption 00.02.64 (268)

- Release app version: `00.02.64`
- Document version: `00.02.64-ios`
- App build number: `268`
- Delivery request: `REV003R302`; main commit/push, TestFlight upload and Internal readback, iPad development install are approved. Help and iPhone remain deferred.
- Candidate source: the clean main commit admitted in `ios/Reports/REV003R302/candidate-source.json`. Build, App Store and installed provenance are separate gates; subsequent documentation commits do not become installed app source.

## Changes

- Carry the previously local queue settings/recovery fixes: start, resume and failed-only retry use the current main Auto Caption snapshot; completed results are preserved. Cold restore waits for explicit resume and terminal-only queues cannot start.
- Route failed-only retry through the same global analysis/export/project-lock admission as normal start. A rejected attempt cannot mutate queue settings or results.
- Align the file-open, project and video-output menus to the same bottom container, card padding and header/command spacing.
- Prefer the widest free area beneath transport controls in portrait. Keep queue information on one line, reserve three compact cards, and use symmetric padding and smaller Special-style buttons with unchanged touch targets.
- Extract pure queue placement and finite-safe duration/FPS formatting into the existing TaptionCoreEngine package. Share the queue/Special cell visual adapter without moving gesture or keyboard ownership.
- Keep source and timeline frame rates separate in smart-cut requests. Compare rational durations exactly and reject retiming/invalid rates; never silently reinterpret timeline frames as source frames.
- Bound invalid/huge source FPS before integer conversion. Normal observer cadence and the independent 120Hz display clock retain their contracts.
- Include the already locally validated clip/silence trim and Undo synchronization, smart-cut A/V time mapping/audio-sample preservation and collision-safe `_cut_01` output naming.
- CoreEngine source API contract is `01.25.00`; the frozen XCFramework remains `01.18.00`. No engine tag or binary package is published, and project format/dependency revisions/original media are unchanged.

## Evidence status

- Package r2: exact18 executed/passed,0 failed/skipped/missing. Duration/FPS safety, queue public API and playback policy pass. The r1 stale public observer expectation failure is preserved separately.
- App focused r2: exact50 executed/passed,0 failed/skipped/missing; Coordinator32, layout7, SmartCut6, Special3 and import boundary2. Requested selectors and source-freeze hashes match; zero-execution gate PASS. The r1 defining-module import compile failure executed0 tests and is preserved.
- Release checkpoint: exact `TaptionTests/versionMatchesCurrentReleaseCheckpoint()`1/1 PASS,0 failed/skipped/missing; candidate hashes match and zero-execution gate PASS. Total current focused evidence69/69 passes.
- Clean candidate commit/push, archive/export/upload, processing VALID, Internal group/tester UI visibility and iPad install/version/full SHA are pending their own execution/readback records under `ios/Reports/REV003R302/`.
- Prior unchanged encoder evidence is scoped to the recorded266 source in `ios/Reports/LLC003S297/`:76 synthetic outputs plus actual0085 LRF and generated30min Photos roundtrip. New timeline-request guards have focused tests; representative camera MP4, external saved bytes and listening remain OPEN.
- Whole-GOP video is copied; arbitrary-cut boundary video remains lossy re-encoding and audio is decoded PCM rather than source AAC packet copy. This release does not claim byte-lossless original containers or every DJI side track.
- Prior physical silence trim/Undo evidence is scoped to267 and `ed21e533fce5aa9f6894122010eff17d935b9b2a`, retained in `ios/Reports/CLP003S298/`. Queue/source/native results are preserved.
- OPEN: new portrait/Special/menu physical combinations, large OS fonts and short viewport, actual21-child collection and proxy/original linking, camera MP4/AUDI_A6/20min Photos inputs, external Files/Photos bytes/original hashes, touch/listening,120Hz/240Hz, memory/thermal/background expiration and remaining editor gates. A simulator or command-host PASS does not close them.
- TestFlight client install/launch/behavior is separate from ASC availability and a development install. Help/iPhone stay deferred.
