# Taption 00.00.46 (47)

- Release app version: `00.00.46`
- Document version: `00.00.46-ios`
- App build number: `47`
- Engine contract: `01.06.00`

This candidate keeps the waveform, subtitle segments, and cut overlays on one
synchronous drag projection in both normal and edit mode. It also restores the
cut-analysis precision contract so higher temporal precision does not weaken
visual cut acceptance.

## Changed

- A paused drag presents the already-resident waveform Canvas that shares the
  same Core Animation translation as subtitle and clip lanes. The asynchronous
  Metal scene returns only after its latest drawable is presented.
- The retained drag waveform is prepared on the device-pixel grid with the same
  centered column-width model as the idle Metal waveform, preventing the
  coarse-during-drag and fine-after-release resolution switch.
- The Metal-only predictive offset is disabled on the shipping Canvas handoff
  path. It remains available behind the existing diagnostic Metal override.
- Clip Analysis precision now changes temporal sampling without lowering the
  tuned visual acceptance threshold. At precision +10, non-maximum suppression
  retains a conservative 0.25-second minimum instead of 0.1 second.
- Every refined cut candidate is verified before it is published or split into
  the timeline. Rejected and pending candidates are logged but no longer shown
  as confirmed cut boundaries.
- Completion diagnostics now separate candidate, confirmed, rejected, and
  refine-pending counts so a device log can explain the final boundary set.

## Evidence status

- Waveform projection, retained resolution, cut detector, and clip-analysis
  focused suites passed 117 of 117 on the iPad Pro simulator.
- Present-until-replaced, page translation, refill direction, retained-window,
  and Metal-scene waveform contracts passed an additional 111 of 111.
- Patch whitespace and release-version consistency checks passed.
- The 00.00.46 (47) generic iOS Debug candidate built and signed successfully.
- Connected-iPad install, installed bundle readback, and physical drag
  observation remain separate delivery gates.
