# Taption 00.03.01 (305)

- Release app version: `00.03.01`
- Document version: `00.03.01-ios`
- App build number: `305`
- Request: `CUT010E377`, `CUT010F376`, `OPT010C370`, `CUT010L369`.
- Source: clean main candidate identified by Reports/CUT010E377/candidate-305.json after commit. Later documentation commits remain separate.
- Delivery: owner-approved main commit/push and connected iPad validation. No TestFlight upload.

## Changes

- Reject a one-frame illumination pulse that returns to the same spatial image before the app's hard-cut/recovery fallback can promote it. Preserve persistent hard cuts and gradual-transition decisions.
- Add opt-in `AISS_CUT_WINDOW_MODE=bounded` to compare shorter sources on existing 4096-frame windows. Shipping automatic routing, sealed engine, source FPS and project formats remain unchanged.
- Present preparation, analysis and additional-check stages with observed frame counts and live elapsed time. Do not label weighted phase estimates as measured overall percentages or show a completed window as a completed job.

## Evidence status

- Simulator: focused first pass exact11/11 and final presentation pass exact2/2 PASS, failed/skipped/missing0. Evidence: Reports/CUT010E377/selector-verdict-r1.json and selector-verdict-r2.json. Unchanged first-pass cases are reused.
- Localization/generated-resource agreement, documentation and diff checks passed before the candidate cut.
- Existing304 physical inspection: frames79732/79733/79734 and continuous playback identify a one-frame light pulse. This establishes the reproduction, not the305 fix.
- New candidate physical install/SHA, native real-region regression, reversed-order A/B, 29:56 full analysis, auto snap/save/reopen and preservation remain OPEN until recorded separately.
- Original159291-frame Photos source remains unavailable; the107669-frame substitute does not close that original-media gate.
- Runtime media-decoder warnings from Simulator are preserved; focused test success is not a no-warning claim.

## Candidate-specific unproved gates

- Adopt no faster default without real-input cut differences and resource evidence. No new user-facing mode is introduced.
- Physical cancellation/background/concurrent-edit observations, thermal/energy and iPhone behavior are separate gates.
- No App Store/TestFlight processing, group visibility or client install is implied.
