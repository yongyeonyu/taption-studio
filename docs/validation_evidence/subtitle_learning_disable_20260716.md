# Subtitle Learning release UI disable — 2026-07-16

Owner-approved fast-track request `3604e38b6` was adapted to the current main
file layout. `SubtitleLearningFeature.isEnabled == false` gates both the System
settings entry point and the sheet presentation binding; the learning core and
views are not deleted. A tripwire test keeps the release state explicit.

Validation:

- M5 simulator tripwire: `1/1 PASS`.
- Generic iOS build-for-testing: PASS.
- Connected iPad `01.02.72 (304)` Debug install/launch/readback: PASS.
- Connected-iPad Settings → System hidden-entry UI test: `1/1 PASS`.
- The runner reported a CoreDevice auxiliary diagnostics collection warning after
  the test; the test result itself is PASS.
