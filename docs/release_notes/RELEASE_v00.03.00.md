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
- Installation preservation: all2248 existing files/611122635 bytes were identical, including57/78 queues (preservation-304-verdict.json). After physical editing, all original project137 files and queue1961 files remained identical; only the test-created _2 project and three expected preference keys changed. Original recent/permission entries were retained (preservation-ui-304-verdict.json).
- Physical iPad proof completed after owner authentication. Help directly displayed00.03.00/304/full source SHA. On a separate29:56 project copy, OFF→ON applied270 caption edges against230 existing cuts. One Undo restored original timing; Redo restored alignment; save and cold relaunch/reopen retained the aligned captions and real video. All490 real caption identities/text/speakers, source60000/1001fps and231 clip records were preserved (physical-snap-verdict-304.json).
- UI evidence: ui-r2 failed with signal kill, cause undetermined; app log and passive screenshot prove the completed toggle. The resumed exact RemoteControlUITests/testRemoteControlSession() passed1/1 in ui-r3 with all five command receipts successful. A malformed prepared fixture was restored byte-for-byte before the successful physical test; no app source repair was needed.
- The sealed normal304 app was restored after UI testing; install, launch, registry, a new runtime app_launched event and rendered Home screen were confirmed. DEV010I374 andSNP010L373 are complete; handoff/.last_tested_sha records the installed candidate. Reports/DEV010I374/delivery-verdict-304.json separates every gate.

- Additional iPad cost evidence: exact2/2 tests passed on the same304 candidate. Four8704-frame synthetic runs retained all authored cuts.4096 took92.90/93.08s overall and42.41/42.43s to first cut;8192 took88.09/88.37s overall and80.79/81.08s to first cut. Retain default4096. Sampled peak RSS was456.9–476.8MiB and all end thermal states were nominal; real4K, startup thermal and energy are not proved. Reports/CUT010L369/physical-304/ipad-ab-verdict.json.
- After these tests, the sealed normal304 was restored with fresh launch/registry/Home proof. All157 existing project files and1961 queue files, including57/78 queues, were unchanged; recent/access preferences only gained the separate test-copy entries (preservation-verdict.json).

- Owner-selected29:56 4K/59.94fps Photos video: full manual+10 analysis completed in89m30s with231 cuts/232 clips. All prior230 boundaries were retained. A separate _3 project saved/reopened with exact FPS/frame coverage and all232 Photos clips restored; protected projects and57/78 queues remained unchanged. Exact UI transport1/1 passed; the normal304 was restored. Reports/CUT010L369/photos-30m-304/result.md.
- Performance and quality remain open: first cut took78m44s; preparation75m11s included74m08s of features, and recovery took10m29s. The extra79733-frame boundary appears to be exposure flicker in adjacent device frames and requires CUT010F376 review. The107669-frame input exercises the whole-cache path, not the greater-than120000-frame path. Resource event observations are not continuous peak or energy proof.

## Candidate-specific unproved gates

- The original44-minute159291-frame project loaded, but its referenced Photos asset was not found despite granted access. Full cut analysis was not started; the owner was asked for its current location. Whisper cold/warm model inference, real-media thermal/energy improvement and listening quality retain their independent gates in temp.md.
- No TestFlight processing, Internal visibility or client install is implied.
