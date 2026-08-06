# Taption 00.00.47 (48)

- Release app version: `00.00.47`
- Document version: `00.00.47-ios`
- App build number: `48`
- Engine contract: `01.06.00`

This candidate removes the waveform renderer hand-off that regressed drag
visibility and visual weight in 00.00.46 (47), while retaining the immediate
Metal latency compensation that keeps the waveform aligned with subtitle and
clip lanes.

## Changed

- Shipping drag, scrub, trim, and pinch keep one Metal waveform pixel owner;
  the retained Canvas hand-off is disabled unless an explicit diagnostic
  override enables it.
- Metal drag prediction now uses the drawable's measured presentation latency
  instead of assuming every frame appears after exactly one refresh.
- Presentation latency is measured from the drawable's compositor timestamp,
  not the later callback wake-up time, and is bounded to three refresh
  intervals before it can affect the visible correction.
- The existing high-resolution retained Canvas remains unchanged for genuine
  fallback use; no subtitle, cut-analysis, or other editor behavior changed.

## Evidence status

- Waveform projection, present-until-replaced, Metal presentation, and visible
  region focused suites passed 90 of 90 on the iPad Pro simulator.
- Patch whitespace and release-version consistency checks passed.
- Generic iOS device build, connected-iPad install/readback, fresh device log,
  and physical drag observation remain separate delivery gates.
