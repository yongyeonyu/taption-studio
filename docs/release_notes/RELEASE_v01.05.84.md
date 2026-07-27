# Taption 01.05.84 (616)

- Release app version: `01.05.84`
- Document version: `01.05.84-ios`
- App build number: `616`

## Cold first-input materialization reanchor

- Reanchors the bounded subtitle and clip materialization window when an idle
  release or seek commits its exact visible frame.
- Prevents the first changed input after a zoom change from repairing a stale
  previous-lane anchor with two cold `TimelineViewportCanvas` evaluations.
- Keeps live-interaction anchors bounded by the existing retained-window
  refresh policy while preserving exact AVPlayer seek and synchronized visible
  timeline behavior.
- Retains the 615 phase-attribution diagnostics so the physical benchmark
  reports gesture-arm work separately from first-input body and layer work.
