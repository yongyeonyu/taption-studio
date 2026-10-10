# Taption 00.03.03 (307)

- Release app version: `00.03.03`
- Document version: `00.03.03-ios`
- App build number: `307`
- Request: `CUT010E377`; caption-connection extension explicitly approved by the owner.
- Candidate source: `d8453c9b46d38291472c1fff886a7c467cc34a60`. Later documentation commits are not the installed source.
- Delivery scope: main commit/push, connected iPad installation and physical verification. No TestFlight upload.

## Changes

- Keep the original media end when rebuilding a clip after a cut. Preserve frame positions, source FPS and instance lineage.
- Reconnect stored Photos caption domains and edit overlays after frame-based restoration. Prefer exact fingerprints; accept a unique duration-rounding match only for the same Photos identifier, frame count and FPS. Retain schema, grid and payload-hash validation and the original stored fingerprint.
- Use the resolved caption fingerprint consistently for projection, edit write-back and pending-recognition coverage. Keep the project format, waveform fingerprint policy and sealed cut engine unchanged.
- Retain the prior candidate's transient-illumination rejection, measured phase progress and experimental 4096-frame analysis path. The automatic default path is unchanged.

## Evidence status

- Source/build: clean candidate committed and pushed to main. Canonical Xcode 27 device build, signing and embedded source provenance passed. The preserved normal app contains no test PlugIns.
- Focused regression: the defect reproduced in Simulator r5. Follow-up r6 exact 6/6 and r7 exact 12/12 passed; manifest-grid checks r8 exact 2/2 and final rounding-boundary checks r9 exact 3/3 passed. Final source hashes match the freeze.
- iPad 307: native exact 4/4 and two UI command sessions exact 1/1 each passed. Help displayed the full candidate SHA and version/build. Console AVAudioSession main-thread warnings remain recorded separately.
- Physical caption behavior: the saved 231-clip verification project restored all 490 raw captions. Add produced 491; Undo restored 490. With auto snap ON, 8 captions changed at 10 edges, including the controlled 2963-to-2960-frame pair. Text, order, source FPS, 107669 frames and all 230 cuts were preserved. Save, bundle-targeted cold relaunch and reopen preserved exact caption/clip semantics. The original raw-caption payload remained byte-identical.
- Preservation: the original 177 project files and both 57/78-item queues retained byte sizes and SHA256 hashes. Editor settings and auto snap were restored to their initial semantic values; recent-project and companion-folder records include the verification copies. Normal app PID 3428 survived UI-runner exit.
- Full-video analysis evidence is from unchanged analysis code in 306: first display 181.399s versus 4723.954s, total 5771.218s versus 5370.129s, final 230 cuts equal to the prior reference and no pulse at frame 79733. This is not a claim of a second full run on 307.
- Exact selectors, artifacts and physical verdicts are in `ios/Reports/CUT010E377/`; the current candidate cycle is `handoff/00.03.03-307-20261010T135601Z/`.

## Candidate-specific unproved gates

- Keep bounded analysis experimental. Same-candidate 306 ABBA improved first results by 49.51% but increased total time by 11.34%; the full-video comparison spans 304 and 306.
- File-transfer failure and log rotation removed individual window-cost records 15–18. Aggregate completion of 27 windows and all final 230 cut events were recovered. Memory maxima are collected samples, not continuous peaks or energy measurements.
- The unavailable 159291-frame original remains OPEN. A 107669-frame video does not close that gate. Actual Whisper cold/warm cost and listening checks remain separate.
- No TestFlight processing, Internal visibility or client installation is implied.
