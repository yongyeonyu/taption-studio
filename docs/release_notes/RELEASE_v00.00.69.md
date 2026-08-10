# Taption 00.00.69 (70)

- Release app version: `00.00.69`
- Document version: `00.00.69-ios`
- App build number: `70`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Avatar policy package: `TaptionAvatarPolicy 01.00.00`

## Changes

- Kept the clip-boundary delete control anchored to its canonical seam while
  slowly scrubbing across the boundary. The playhead-priority visual copy now
  appears only on an exact frame match, while the wider touch-routing exclusion
  remains unchanged.

## Evidence status

- The clip-boundary owner and version-checkpoint simulator lane passed `39/39`
  with no failures or skips, and the xcresult zero-execution gate confirmed all
  39 tests ran.
- Version agreement passed. The signed device build, installation and installed
  version/source readback are required for this candidate.
- Physical iPad verification must slowly scrub across a real multi-clip seam
  and confirm that the delete control stays anchored to the seam. Installation
  and launch alone do not prove that interaction.
