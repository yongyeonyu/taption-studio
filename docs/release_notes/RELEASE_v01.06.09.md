# Taption 01.06.09 (641)

- Release app version: `01.06.09`
- Document version: `01.06.09-ios`
- App build number: `641`

## Fixed live two-finger timeline zoom

- Every pinch input frame now applies one fixed-center retained `CALayer`
  transform to the ruler, waveform, clip and subtitle surfaces from the same
  project frame and zoom scale.
- Pinch input no longer publishes a full SwiftUI timeline layout on every
  sample. The exact model scale and crisp retained surfaces materialize once
  when the gesture ends.
- Playback is no longer paused by pinch. The video preview, active subtitle
  editor, selection, highlights and global overview continue following the
  same advancing project frame while zoom is in flight.
- Clip cut-boundary delete controls are retained dynamic overlays with stable
  hit targets and inverse scale compensation, preventing the `x` from
  stretching or leaving animation ghosts.
- `timeline_pinch_gpu_transform_budget` records every completed gesture's
  input count, mean and maximum layer-apply time, 240Hz overruns, retained
  surface agreement, overlay count and final materialization latency.

## Validation

- Focused zoom and retained-render tests passed `127/127`.
- Version validation, generic iOS build, connected-iPad install/readback and
  direct paused/playing pinch log evidence are recorded separately.
