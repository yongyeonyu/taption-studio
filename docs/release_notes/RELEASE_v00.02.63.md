# Taption 00.02.63 (267)

- Release app version: `00.02.63`
- Document version: `00.02.63-ios`
- App build number: `267`
- Delivery request: `CLP003S298`; local main commit and iPad development install under existing `ALL002E290` approval. Help, iPhone, push and TestFlight remain deferred.
- Source: `ed21e533fce5aa9f6894122010eff17d935b9b2a`, clean local main admission in `ios/Reports/CLP003S298/candidate-source.json`; later evidence-only commits do not replace the installed app revision.

## Changes

- Reproject progressive silence inside media with the same surviving source-frame slices as captions during clip edits. Trimmed-out silence is removed; silence outside every clip retains its timeline meaning.
- Coalesce touching pieces from one source silence without spanning a real timeline hole or caption. Preserve the original silence identity when it remains one row.
- Preserve explicit pre-edit silence in source-structured clip Undo snapshots. Undo and Redo restore the clip and silence/caption timings together.
- Media, queue results, public APIs, project format and smart-cut encoder settings are unchanged.

## Evidence status

- Recording supplied by owner:33.762s, created2026-10-02T16:27:19Z. Actual0075 editing project was copied read-only from the iPad:29.97fps,1039frames, cuts239/410, explicit silence0..<525 and1007..<1039.
- Recording-minute logs are absent from the current automation/input logs. The newest local iCloud package is October1 and device packaged-log listing failed. No missing log is interpreted as absence of error; new physical observations and logs are recorded separately below.
- Pre-fix discriminating run:baseline.xcresult5 executed,1 passed,4 failed,0 skipped. Failures retain obsolete silence bounds and omit silence from Undo; outside-media silence control passes.
- Fixed source:focused-r1.xcresult11 exact selectors executed/passed,0 failed/skipped/missing,exit0 and minimum11 zero-execution gate PASS. Covers leading/trailing trim, source-silence removal/coalescing, prefix deletion, real timeline holes, captions, VAD and source-structure Undo/Redo. Functional source/test hashes are recorded in focused-verdict.json.
- New checkpoint:release-checkpoint.xcresult exact versionMatchesCurrentReleaseCheckpoint()1/1 PASS,0 failed/skipped; functional hashes match the focused run. Documentation/version validation and git diff --check PASS. Device build/sign/install PASS; actual iPad Help version/build/full SHA match267 and ed21e533f. Physical leading83/20 and trailing40 frame reductions, silence bounds/removal and Undo/Redo PASS; saved native frames/IDs independently agree. No gate is inherited from266.
- Unchanged smart-cut encoder evidence remains scoped to266 in ios/Reports/LLC003S297/:76 synthetic outputs and3 independently measured physical outputs. Whole GOP video is copied; arbitrary-cut boundaries remain lossy and audio is decoded PCM rather than source AAC packet copy.
- Existing OPEN gates remain:queue error details/short viewport/large fonts, representative camera MP4/pre-existing Photos/external saved bytes, listening/touch/performance/memory/thermal/background expiration, AUDI_A6, prior editor gates and21-child collection design. This trim fix does not close them.
- Physical command hosts: first exact1/0/1/0 is a preserved XCUI offscreen-hittability harness failure; revised access completes exact RemoteControlUITests/testRemoteControlSession()1/1/0/0, exit0, zero gate PASS. Product assertions are supported separately by screenshots, actual logs and native sidecar readback in CLP003S298/summary.md.
- Preservation: original0075 native34 file hashes and queue152,733 bytes/SHA59fbaa2405137556efbeeedd7e104ac30e0744a7c34aa8b2b00e0e00f34e295e match. Current queue stopped,0 visible/20 archived. Raw external LRF SHA remains unproved after file-service lookup failure; Files picker provided actual playback. Normal launch after clearing fixture environment succeeds.
- Trim OPEN:physical extension/cancel, concurrent queue editing, frame latency/touch/performance/memory/thermal. Original recording-minute log, old black preview and header mismatch remain unproved.
- App Store state:267 not uploaded. Help,iPhone,push and TestFlight remain deferred.
