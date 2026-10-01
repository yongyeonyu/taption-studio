# Taption 00.02.54 (258)

- Release app version: `00.02.54`
- Document version: `00.02.54-ios`
- App build number: `258`
- Delivery request: `IPD001V281`; owner reconnected the iPad and resumed the authorized physical verification. Previous main commit authorization persists. This is a development-device candidate; no new TestFlight upload in this cycle.
- Candidate source: clean main revision recorded in `ios/Reports/IPD001V281/candidate-source.json` and embedded build provenance. The prior distributed source is 257 (`7f26abc33a5eaeed8bb97d178b3a3eea8e2b056b`).

## Changes

- Present one iPhone queue panel across Home/editor layouts using the existing layout policy. Reserve the footer touch height and exclude measured transport bounds; preserve queue work, settings and persistence owners.
- Keep the file/queue source menu bottom-leading with a bounded vertical scroll viewport. Preserve shared theme controls, cancellation and source callbacks; use the common dismissal overlay.
- Carry forward the reviewed queue/STT/checkpoint fixes from 257. This candidate does not claim to fix every remaining input-area issue.

## Evidence status

- Pre-cut simulator evidence for the unchanged UI source: exact device/selector pairs 3 matched/PASS, missing 0 in `ios/Reports/SEQ001V278/final-selector-readback.json`: iPhone queue layout/rotation/collapse, iPhone source menu, iPad landscape source menu. These use owned synthetic UI fixtures, not twenty real LRF processing results.
- The r9 aggregate retains one failed menu test; only its queue selector is reused. r10 probes the visible upper File button region; r12 uses blank-timeline outside dismissal. iPhone File center hit (UIX001V279) and iPad video-area outside dismissal (UIX001V280) remain OPEN.
- Candidate version checkpoint, signed device build, install/launch/version/SHA readback and actual queue observation: pending this cycle. Record each independently under `ios/Reports/IPD001V281/` and the candidate handoff.
- OPEN: actual twenty-LRF retry, checkpoint failures, 0085 speech/language, output duration/FPS/alpha/hash and external delivery/source preservation; queue rotation/transport/theme matrix, keyboard/playback, background interruption, memory/thermal and physical motion/performance. Preserve all existing OPEN gates.
- App Store state: the prior distributed TestFlight remains 257; 258 is not uploaded or processed by App Store Connect.
