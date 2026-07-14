# RELEASE v01.02.43

Release app version: `01.02.43`
Document version: `01.02.43-ios`
App build number: `275`

## Changes

- Keeps the measured stable-silence UUID allocation removal and timeline-row capacity reservation from `01.02.41`.
- Keeps the triangle-zoom interaction and cold-cache substage DEBUG instrumentation.
- Drops the unproven `01.02.42` frame-index offset-map experiment after its physical-device result exceeded the 2% regression gate.

## Validation

- Connected-iPad 30-minute / 1,000-subtitle cold p95: `12.120ms → 9.542ms` (`21.3%` improvement), with remaining work to reach `8.33ms`.
- Triangle-zoom length adjustment, segment drag, edit entry/text input, and edit-mode drag/length adjustment all remain within the 120Hz frame budget.
- D1 supported edit full rebuild counts remain `0`; unsupported fallback rebuild remains `1` as intended.
- Focused timeline rows, sorted-hint, playback sync, subtitle indexing, and timeline-cache splice tests PASS.
- The accepted-row `01.02.43` device install predates the final integration of
  nine unrelated `main` performance commits. The exact integrated source passed
  focused and generic Debug/Release gates but was not reinstalled under the same
  version; the next physical install is `01.02.44 (276)` or later.
