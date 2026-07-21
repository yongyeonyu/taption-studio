# Taption 01.03.90 (422)

- Release app version: `01.03.90`
- Document version: `01.03.90-ios`
- App build number: `422`
- Bundle identifier: `com.taption.app`

## Scope

- Diagnostic (temporary): the timeline scrub touch overlay now logs `nle_scrub_touch_captured_diag` on each touch it captures — the captured point, the overlay bounds, and the current clip-trim scrub-exclusion rects — so a device trim-arrow-drag that scrubs instead of trimming reveals exactly where the touch lands versus the exclusion columns (empty rects = guard failure; present-but-offset = geometry). To be removed once the clip-trim exclusion geometry is corrected.
- Carries 01.03.89 (421) waveform parallel cold decode + 01.03.88 (420) clip-trim exclusion-rect changes.

## Verification

- Simulator BUILD SUCCEEDED (iPad Pro 11-inch, Debug); version checkpoint 1/1 PASS.
- Owner: drag a clip edge arrow 3–4 times (it will still scrub, not trim — that is expected for this diagnostic build) so the log captures the touch-vs-rects geometry.
