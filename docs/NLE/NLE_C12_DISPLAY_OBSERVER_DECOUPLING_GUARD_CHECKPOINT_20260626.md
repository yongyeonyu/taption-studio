# NLE C12 Display / Observer Decoupling Guard Checkpoint - 2026-06-26

## Summary

This checkpoint strengthens the real-device timeline analyzer around the core
NLE playback contract:

- AVPlayer and its periodic observer follow the source video frame rate.
- The timeline visual layer may still run at the device maximum display cadence
  such as 120Hz on iPad Pro.
- CPU improvements must not come from lowering the visible display cadence.

## Change

Added `--require-display-observer-decoupled` to
`ios/Scripts/analyze_device_timeline_log.py`.

When the display cadence is higher than the source frame rate, the analyzer now
requires:

- `display_fps` / `display_hz` evidence above `observer_fps`;
- `observer_fps` no higher than `source_fps` within tolerance.

When the source itself is 120fps and the display is 120Hz, the analyzer allows
`observer_fps == display_fps == source_fps`.

## Validation

- Python compile:
  `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py`
- Focused analyzer tests:
  `python3 ios/Scripts/test_analyze_device_timeline_log.py`

## Proof Boundary

This checkpoint is still a proof guard, not real-device proof. It ensures the
next iPad log cannot claim 120Hz smoothness while secretly using display-rate
AVPlayer observer ticks for 30fps media, and cannot claim performance by lowering
the visible display cadence.
