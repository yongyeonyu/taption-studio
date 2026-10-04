# Taption 00.02.75 (279)

- Release app version: `00.02.75`
- Document version: `00.02.75-ios`
- App build number: `279`
- Request: `COR004D317` / `QUE004R316` / `QUE004S315` / `COR004V314` / `COR004F310` / `ALL004E311` continuation.
- Candidate source: recorded after source freeze and main commit in `ios/Reports/COR004D317/candidate-279-source.json`. Later evidence-only commits are separate from installed source.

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
- Candidate278: focused7/7, exact version checkpoint1/1, canonical build/sign/install/full-SHA readback and actual alias-only retry/completion are verified below. They are prior-candidate evidence, distinct from279.
- NOT_RUN278: archive/export/upload/ASC/Internal/TestFlight delivery. Previous275 distribution evidence remains in test.md; it does not prove277 behavior.
- OPEN: genuine edit→suggestion/current rule application/Undo, original save/reopen, AI correction quality, multi-child switches, full queue/output/source bytes, lossless A/V, memory/thermal/background/performance and owner editing/listening.
- Deferred by owner: help/iPhone and unavailable original21 camera MP4. Preserve existing OPEN gates and prior failure evidence.

## Continuation evidence

- Candidate278 (source0e299d7233a8d72633e637671209fb0126f302c5): actual one-item0075 QA-copy retry, active Pause, completed queue, 16 native proofs, SRT/MOV hashes, 34 retained old immutable files and decoded alpha verified. Raw fingerprints differ only by /var versus /private/var, with equal size/time. Same frozen settings as277. Evidence: `ios/Reports/COR004V314/runtime-278-verdict.json`.
- Actual recognition baseline6 cues remained byte identical after a one-word edit/save and app relaunch/card reopen. SRT timing stayed identical and one original cue observation remained unique through edit/Undo/Redo/reopen. Ordinary text Undo was checked after separately undoing Return/newline; current-rule application Undo remains OPEN. Original stopped23/archive20 queue, marker and correction data were restored byte identical.
- MOV is an intentional sparse VFR output (9 decoded samples, duration34.668333s versus source34.667967s). Native decoded alpha is proven. Fixed source-FPS/frame-count, original external Downloads/Photos, full20/21-input/long-film/listening/thermal/memory/240Hz/120Hz gates remain OPEN.
- COR004D317: accepted recommendation draft previously persisted hidden keys before parent save, leaving no saved rule after Cancel. The editor now keeps accepted drafts locally and hides only saved acceptances after a successful parent commit. Cancel, removed draft and failed save preserve observation evidence.
- Source-owner r1 total14/passed8/failed6/skipped0: four seed-setup failures used automatic candidates instead of one-edit manual recommendations; two file-contract tests cannot read Mac repository paths on iPad. r2 reran only the corrected four exact selectors:4/4 PASS, source hashes and zero gate matched. The unchanged eight runtime passes are reused; the two Mac file-contract Swift selectors are not claimed as physical PASS.
- Candidate279 checkpoint, canonical build/sign/install/full-SHA and physical Cancel/readback remain pending until recorded in `ios/Reports/COR004D317/`. Archive/upload/ASC/Internal/TestFlight279 are NOT_RUN; previous275 delivery evidence remains separate.
