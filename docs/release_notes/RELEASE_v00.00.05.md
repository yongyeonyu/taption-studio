# Taption 00.00.05 (6)

- Release app version: `00.00.05`
- Document version: `00.00.05-ios`
- App build number: `6`

This candidate applies the app-wide 240 Hz synchronous-work contract and the
single-owner subtitle edit-mode transition contract on top of the Taption
Studio interaction corrections in `00.00.04 (5)`.

## Fixed

- Synchronous UI work now uses one `4.167 ms` acceptance budget while visible
  presentation remains a separate `8.333 ms` p95 target on 120 Hz iPad Pro.
- App-wide interaction instrumentation covers tap, drag, scrub, pinch, trim,
  keyboard, edit transition, menu, navigation and playback without formatting
  or file I/O on the input hot path.
- Subtitle normal/editing state now has one main-actor transition store. Pencil,
  F2 and subtitle-text taps use the declared entry/retarget rules, while only a
  pencil toggle or a responder-confirmed software-keyboard Hide token may end
  editing.
- Software-keyboard will/did-hide notifications update layout diagnostics only;
  they no longer infer edit intent. A classified Hide token survives responder
  remount and is consumed once without a second Canvas-side classification.
- Timeline canvases share one display refresh coordinator, coalesce equal dirty
  generations, settle a paused mutation synchronously and stop ticking when the
  scene is static. Playback retains maximum physical refresh pacing.
- Metal waveform presentation telemetry uses the drawable's actual presented
  time when available, with callback time only as an explicit fallback.
- Hardware performance tier is retained independently from thermal, low-power
  and memory pressure. Stress applies immediately and recovery is staged after
  sustained nominal operation.
- Background analysis uses six workers on an idle eight-core high-tier device,
  at most two during playback, and yields at checkpoints during direct gesture
  interaction. Cache policy exposes concrete 25/10/2-percent live byte caps.
- Coalesced touch samples are consumed in timestamp order. Predicted touches
  remain preview-only and do not enter measured or committed input truth.
- Recent-project frame sidecars now prepare the exact timeline cache and
  retained presentation snapshot off the main actor. Project apply publishes
  that prepared generation without an immediate whole-document rebuild.
- Subtitle segment layers are materialized only for the visible window. A
  1,304-subtitle project no longer creates 1,304 layer trees or projects every
  segment on each input update.

## Evidence status

- Source and version validation: PASS for `00.00.05 (6)`.
- Focused simulator tests: PASS, 606 passed and 0 failed. The retained subtitle
  surface proxy processed 240 samples at p95 `0.02158 ms` and max `0.04729 ms`.
  The exact 1,304-subtitle bulk commit kept 5 resident nodes and completed
  surface/publish work in `1.27346/1.29688 ms`.
- Serialized connected-device build: PASS.
- Connected-device install and bundle readback: PASS for `com.taption.app`,
  version `00.00.05`, build `6` on the connected iPad Pro 12.9-inch (6th
  generation).
- Physical-device interaction and performance observation: pending owner run;
  the fresh post-install log contains launch/idle only, so install, readback and
  launch do not constitute a behavioral PASS.
