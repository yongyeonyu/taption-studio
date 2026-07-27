# Taption 01.06.02 (634)

- Release app version: `01.06.02`
- Document version: `01.06.02-ios`
- App build number: `634`

## Proven retained full-surface default

- Promotes the retained full-surface timeline presentation to the default only
  after build 633 paired physical pixels proved the exact project frame across
  the time/frame widget, ruler, waveform, clips, subtitle blocks/text, active
  editor, selection and highlights during an in-progress drag.
- Keeps ordinary input movement on the shared retained CALayer transform and
  refreshes hosted content only for a changed materialization identity such as
  a subtitle/clip boundary, edit selection, resident-window anchor or release.
- Preserves the standard SwiftUI fallback behind
  `AISS_NLE_RETAINED_CONTENT_PROVEN=0` for regression diagnosis.
- Carries forward exact changed release-frame publication to all lightweight
  leaf surfaces.

## Build 633 physical evidence

- Actual project: 643 subtitles, 2 clips, 28:12 at 60 fps.
- Paired pixels aligned frame `50045` before the drag and frame `50778` during
  the open drag across every visible timeline/editor surface.
- Five zoom lanes passed with request p95 `0.34–0.69 ms`, input-to-display p95
  `4.51–7.63 ms`, maximum `6.55–7.72 ms`, zero dropped intervals, zero blank
  active subtitles and exact clip coverage.
- Release decoder completion stayed within `1.70–3.87 ms` in all five lanes.

## Validation

- Focused simulator tests passed `142/142`; the generic iOS build passed.
- Connected-iPad install and readback both report `01.06.02 (634)`.
- Two environment-free actual-project runs passed all five drag lanes with
  zero timeline body evaluations, zero blank active subtitles, exact clip
  coverage and synchronous input p95 `0.35–0.79 ms` (maximum
  `1.14–2.12 ms`) inside the `4.167 ms` 240 Hz work budget.
- The first environment-free paired capture hashes match build 633:
  frame `50045` is
  `96313a5d8a6158481b6f5bf2c404ef002f66eb79ffe703f9e16d20dd926ac76f`
  and in-progress frame `50778` is
  `e26ba702fbe5ce8d3b9075a25562debfdefa6a38ea300bc09707d778d2889cd0`.
- Remaining gates are recorded separately: each 0% run contained one
  `14.41–14.47 ms` display interval, each 100% release issued a new terminal
  decode that completed at `226.31–228.49 ms`, and the automated gesture scope
  is model-route equivalent rather than direct physical touch injection.
