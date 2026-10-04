# Taption 00.02.74 (278)

- Release app version: `00.02.74`
- Document version: `00.02.74-ios`
- App build number: `278`
- Request: `QUE004R316` / `QUE004S315` / `COR004V314` / `COR004F310` / `ALL004E311` continuation.
- Candidate source: recorded after source freeze and main commit in `ios/Reports/COR004V314/candidate-278-source.json`. Later evidence-only commits are separate from installed source.

## Changes

- Compare persisted file source fingerprints with prefix-only /var versus /private/var equivalence for resume and cut output. Keep filename, other paths, size, timestamp and Photos identity checks exact; log expected/current fingerprints to distinguish alias changes from genuine source changes.

- Hash the complete native/output proof set when publishing immutable collection checkpoints. Byte-identical FCPXML no longer makes a later frame/cache save generation collide with the previous checkpoint.
- Recover fully verified legacy checkpoint paths and reuse unchanged legacy bundles without duplicating large retained MOVs. Preserve previous parent publications and checkpoint bytes on corruption or unrelated collisions.
- Preserve the missing required file's path and underlying error even when early path containment fails. Existing escaping symlinks retain the invalidSnapshot rejection contract.
- Preserve original media, recognition originals, main Auto Caption settings, public project schema and editing/export meanings.

## Evidence status

- Actual276 validation copy: 0075 LRF34.67s, one isolated queue item, main Large Multilingual/VAD/cut-analysis settings. Real Resume→Pause/analysis progression occurred. VAD and Auto Caption produced8 Korean original cues and a proof-matching recognition baseline. The next save failed: identical FCPXML with changed frame/cache/waveform sidecars reused a previous immutable directory. Screen failure is not completion; stale running/analyzing JSON is not a live run.
- Focused pre-cut tests: r1 total39/passed38/failed1/skipped0, collection9/9 passed; required-manifest path diagnostics failed. r2 total16/passed15/failed1/skipped0 exposed the existing escaping-symlink error-type contract. Final r3 total16/passed16/failed0/skipped0; every requested selector and frozen source hash matched, zero-execution gate passed. Evidence is `ios/Reports/COR004V314/focused-r3-verdict.json` and xcresult. These runs precede the277 version cut.
- Preservation before candidate: original queue marker, stopped23/archived20 queue JSON and738 real correction observations/10 prior dismissals are byte-identical after isolated276 validation. Original media was copied, not moved/deleted; independent Downloads source hash remains unproved. Reports/COR004V314/original-preservation-after-failure.json records exact hashes.
- Candidate277 source is `f0747bb4288db2f9b9ed132938b19dcedacdcb54`, normally committed/pushed on main. Static version/doc checks, exact version checkpoint1/1 with zero gate, clean canonical Debug build, signing, install/launch and actual iPad version/full-SHA readback passed. Expanded compiler Swift5/sandbox/Lifetimes/regex/indexNO settings matched. GitHub branch protected=false; effective rules API returned403, so its details are unavailable. Visible check/status lists are empty, not CI PASS.
- Same-input277 resume failed before analysis with sourceChanged. The copied source is still32392801 bytes and its modification time exactly1781846660.0, matching the saved fingerprint. No active Pause control was observed; this is not proof that recognition ran. The possible /var versus /private/var fingerprint alias is being diagnosed under QUE004R316; changed source will use a later candidate. Preserve the actual failure and existing recognition/collection artifacts. Same-input completion remains OPEN.
- Candidate278: final source-owner focused7/7 passed with exact selectors, frozen hashes and zero gate before this version cut. Candidate checkpoint/build/signing/install/full-SHA readback and actual raw-fingerprint validation/completion remain pending until recorded.
- NOT_RUN278: archive/export/upload/ASC/Internal/TestFlight delivery. Previous275 distribution evidence remains in test.md; it does not prove277 behavior.
- OPEN: genuine edit→suggestion/current rule application/Undo, original save/reopen, AI correction quality, multi-child switches, full queue/output/source bytes, lossless A/V, memory/thermal/background/performance and owner editing/listening.
- Deferred by owner: help/iPhone and unavailable original21 camera MP4. Preserve existing OPEN gates and prior failure evidence.
