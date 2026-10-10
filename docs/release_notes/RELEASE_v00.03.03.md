# Taption 00.03.03 (307)

- Release app version: `00.03.03`
- Document version: `00.03.03-ios`
- App build number: `307`
- Request: `CUT010E377`; caption-connection extension explicitly approved by the owner.
- Candidate source: recorded after commit in `ios/Reports/CUT010E377/candidate-307.json` and embedded build provenance.
- Delivery scope: main commit/push, connected iPad installation and physical verification. No TestFlight upload.

## Changes

- Keep the original media end when the app rebuilds a clip after a cut. Frame positions, source FPS and instance lineage remain unchanged.
- Reconnect stored Photos caption domains and edit overlays after frame-based project restoration. Prefer exact fingerprints; accept a unique duration-rounding match only for the same Photos identifier, frame count and FPS. Preserve schema, grid and payload-hash validation, and keep the original stored fingerprint.
- Use the resolved caption fingerprint consistently for projection, edit write-back and pending-recognition coverage. Do not change the project format, waveform fingerprint policy or sealed cut engine.

## Evidence status

- The defect reproduced on 306: adding a subtitle after progressive cuts reduced the visible 490-caption document to one; Undo reduced it to zero while all 490 raw entries remained stored. The owner confirmed these actions. Simulator r5 reproduced two source fingerprints after a fractional-tail cut.
- Simulator follow-up: r6 exact6/6 and r7 exact12/12 PASS. Manifest-grid validation passed r8 exact2/2; final fractional-millisecond boundary checks passed r9 exact3/3. Exact selectors, source freezes and xcresults are in Reports/CUT010E377. Unchanged cases are reused.
- Prior 306 full-video cut evidence: 107669 frames, precision+10, 4096-frame windows, 230 final cuts exactly matching the previous reference. False pulse79733 is absent. First display181.399s versus4723.954s; total5771.218s versus5370.129s. These are 306 observations of the unchanged analysis path, not a 307 full-run claim.
- Prior 306 preservation: existing177 project files and the two57/78 queues retained byte sizes and SHA256 hashes. The verification copy was saved separately with231 clips and an intact490-entry raw caption domain; its visible-caption failure remains recorded.
- Candidate307 build, signing, install/readback, physical caption restoration/edit/Undo, auto snap, save/cold reopen and final preservation are OPEN until individually observed.

## Candidate-specific unproved gates

- Keep bounded analysis experimental. The controlled same-candidate306 ABBA improved first results by49.51% but increased total time by11.34%; the full-video comparison spans304 and306.
- Long-run file-transfer failure and log rotation removed window-cost records15–18. Aggregate27-window completion and final230 cut events were recovered. Memory maxima describe collected samples, not continuous peaks or energy.
- The unavailable159291-frame original remains OPEN. A107669-frame video does not close that gate.
- No TestFlight processing, Internal visibility or client installation is implied.
