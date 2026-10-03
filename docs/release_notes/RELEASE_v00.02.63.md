# Taption 00.02.63 (267)

- Release app version: `00.02.63`
- Document version: `00.02.63-ios`
- App build number: `267`
- Delivery request: `CLP003S298`; local main commit and iPad development install under existing `ALL002E290` approval. Help, iPhone, push and TestFlight remain deferred.
- Source: frozen candidate SHA and clean admission will be recorded before device build in `ios/Reports/CLP003S298/candidate-source.json`.

## Changes

- Reproject progressive silence inside media with the same surviving source-frame slices as captions during clip edits. Trimmed-out silence is removed; silence outside every clip retains its timeline meaning.
- Coalesce touching pieces from one source silence without spanning a real timeline hole or caption. Preserve the original silence identity when it remains one row.
- Preserve explicit pre-edit silence in source-structured clip Undo snapshots. Undo and Redo restore the clip and silence/caption timings together.
- Media, queue results, public APIs, project format and smart-cut encoder settings are unchanged.

## Evidence status

- Recording supplied by owner:33.762s, created2026-10-02T16:27:19Z. Actual0075 editing project was copied read-only from the iPad:29.97fps,1039frames, cuts239/410, explicit silence0..<525 and1007..<1039.
- Recording-minute logs are absent from the current automation/input logs. The newest local iCloud package is October1 and device packaged-log listing failed. No missing log is interpreted as absence of error; new physical reproduction remains a separate gate.
- Pre-fix discriminating run:baseline.xcresult5 executed,1 passed,4 failed,0 skipped. Failures retain obsolete silence bounds and omit silence from Undo; outside-media silence control passes.
- Fixed source:focused-r1.xcresult11 exact selectors executed/passed,0 failed/skipped/missing,exit0 and minimum11 zero-execution gate PASS. Covers leading/trailing trim, source-silence removal/coalescing, prefix deletion, real timeline holes, captions, VAD and source-structure Undo/Redo. Functional source/test hashes are recorded in focused-verdict.json.
- New checkpoint:release-checkpoint.xcresult exact versionMatchesCurrentReleaseCheckpoint()1/1 PASS,0 failed/skipped; functional hashes match the focused run. Documentation/version validation and git diff --check PASS. Device build/sign/install/readback and representative physical drag/Undo remain pending for267. Do not inherit these gates from266.
- Unchanged smart-cut encoder evidence remains scoped to266 in ios/Reports/LLC003S297/:76 synthetic outputs and3 independently measured physical outputs. Whole GOP video is copied; arbitrary-cut boundaries remain lossy and audio is decoded PCM rather than source AAC packet copy.
- Existing OPEN gates remain:queue error details/short viewport/large fonts, representative camera MP4/pre-existing Photos/external saved bytes, listening/touch/performance/memory/thermal/background expiration, AUDI_A6, prior editor gates and21-child collection design. This trim fix does not close them.
- App Store state:267 not uploaded. Help,iPhone,push and TestFlight remain deferred.
