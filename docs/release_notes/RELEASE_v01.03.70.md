# Taption 01.03.70 (402)

- Release app version: `01.03.70`
- Document version: `01.03.70-ios`
- App build number: `402`

## Scope

- Add launch-gated signpost and structured logs to the timeline pan path from UIKit touch delivery through viewport layout and subtitle materialization.
- Retain a direction-biased movement window that always contains the visible viewport while reducing row-window churn during drag.
- Preserve all existing timeline zoom thresholds, pan sensitivity, frame mapping, editing availability, layout and UI/UX behavior.
- Add a connected-iPad A/B benchmark covering 0% through 100% zoom in 10% steps with 240 pan ticks per step on the 30-minute / 1,000-subtitle fixture.

## Performance acceptance

- Exactly 11 zoom samples and 1,000 real subtitles must be measured.
- The candidate window must contain every visible frame at every sample.
- Candidate materialization-window changes must be lower than the exact-visible baseline.
- Focused viewport/render-window tests, generic iOS build, connected-iPad benchmark, install/launch and version readback remain separate proof surfaces.
