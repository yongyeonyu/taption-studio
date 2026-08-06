# Taption 00.00.48 (49)

- Release app version: `00.00.48`
- Document version: `00.00.48-ios`
- App build number: `49`
- Engine contract: `01.06.00`

This candidate corrects the remaining physical-device waveform drag lag by
using the live Metal drawable presentation-generation distance when projecting
the waveform during a drag. Subtitle and clip lanes continue to use the
canonical timeline packet.

## Changed

- Metal drag prediction now includes the current submitted-versus-presented
  generation lag, bounded to three display refreshes.
- Render-budget telemetry records `presented_generation_lag` so a device log
  can distinguish drawable backpressure from input or timeline motion.
- Added focused coverage for live lag-based prediction and telemetry reporting.

## Evidence status

- Waveform projection, present-until-replaced, Metal presentation, visible
  region, and GPU lag focused suites passed 93 of 93 in the iPad Pro simulator.
- Patch whitespace and release-version consistency checks are required for the
  candidate and will be recorded with the build evidence.
- Connected-iPad build, install/readback, fresh device log, and physical drag
  observation remain separate delivery gates.
