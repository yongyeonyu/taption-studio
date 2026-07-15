# RELEASE v01.02.51

Release app version: `01.02.51`
Document version: `01.02.51-ios`
App build number: `283`

## Changes

- Adds a structured Tier-B editing-latency harness for the 30-minute / 1,000-subtitle / 300-clip device lane.
- Records event-to-next-display latency, frame stalls, reactive body evaluations and main-hop allocation ratios without changing editing behavior.
- Extends the existing Tier-A interaction computation proof with case-addressable latency records.
- Covers all 35 matrix cases, including project load, navigation, playback, scrub, structural edits, text editing, selection, waveform readiness and sustained-resource macros.
- Adds a deterministic analyzer that validates case completeness and emits build-comparable TSV and JSON summaries.

## Validation

- Connected-iPad matrix emitted `35/35` unique cases; analyzer result is `PASS 0 / OPEN 35`, including 24 Tier-A-pass/Tier-B-drop felt-lag signals.
- Physical focused tests `18/18 PASS`, analyzer tests `2/2 PASS`, generic Debug/Release and `git diff --check` PASS.
- STEP1 scrub publishes and gap-add D1 rebuild remain open performance findings; this release adds measurement and does not claim those regressions fixed.
- Physical XCUI gesture attempts were blocked before test execution by iPad UI automation-mode enablement timeouts.
- True finger-to-emitted-light latency remains a manual high-speed-camera proof boundary; the automated Tier-B metric is an event-to-next-`CADisplayLink` proxy.
- No TestFlight upload is claimed.
