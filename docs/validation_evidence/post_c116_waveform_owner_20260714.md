# Post-C116 waveform owner closeout — 2026-07-14

## Conclusion

The residual STT-prewarm heartbeat owner was the root editor's SwiftUI
invalidation fan-out when large partial/final waveform values were replaced on
`ContentViewModel`. It was not the short main-actor assignment body, subtitle
fan-out, or Core ML model preparation.

The fix keeps the existing visible-range/LOD waveform renderer and off-main cache
preparation, but moves `peaks/cache/loadState` into one leaf-owned observable
store. Each partial/final snapshot now produces one leaf publish and no root
model publish. The app continues to request the device maximum `120Hz`.

## Attribution chain

All runs use the same 1,800-second media class and 1,000-caption fixture.

| Stage | Session | heartbeat p95 | heartbeat max | Interpretation |
|---|---|---:|---:|---|
| original attribution | `7641F572-393C-4399-BBA2-A1010F0B0D0B` | 116.77 ms | 122.10 ms | first large partial waveform coincides with stall |
| off-main cache prep | `22660673-CF54-4D35-9539-11CA75C90106` | 58.21 ms | 97.13 ms | cache preparation was a real owner |
| utility extraction | `610C86CA-68D6-4A04-801C-A1AD0D50CAC8` | 57.96 ms | 95.94 ms | loader/Core ML priority change gives no material gain |
| leaf-store candidate | `43533B74-C389-4209-BB85-A1B2EB82B70A` | 45.24 ms | 74.77 ms | root invalidation isolation clears the strict p95 gate |

In the final P1 run, partial waveform apply bodies were `0.03...0.04 ms` and
final apply was `0.06 ms`. The blank-state prewarm closes existing subtitles
before recognition, excluding subtitle-row fan-out from that correlation window.
The remaining improvement therefore comes from stopping the large waveform
publish from invalidating sibling editor surfaces.

## Dense playback

Session `C9016AF0-91D5-4876-B1AF-3E6EF9854788` loaded exactly 1,000 subtitles.
After waveform completion, six samples reported CPU p50/p95/max
`40.4/59.6/59.6%`, below the C116 text-visible baseline of about `93.5%` p95.
Display and observer minimum remained `120Hz`, dropped frames were `0`, RSS was
`167.80...171.95 MB`, and memory pressure stayed `normal`.

The early high CPU samples were concurrent with extraction and ended when the
final waveform arrived at `20.622 s`; they are retained rather than hidden in the
raw automation log.

## P2 and P3 verification

- P2 session `F131F996-30C8-4E63-B327-7F786A6FF6BD`: current-device
  `clip_delete` composition build `8 ms`, total asynchronous wall time `55 ms`,
  main-actor apply `2 ms`, player apply `2 ms`, seek apply `0 ms`, status `ok`.
  The wall time is not presented as frame latency because the build is detached.
- P3 sessions `43533B74-C389-4209-BB85-A1B2EB82B70A` and
  `C9016AF0-91D5-4876-B1AF-3E6EF9854788`: cut scan readiness source is `partial`
  and post-partial delay is `14 ms` and `7 ms`. Final waveform arrives at
  `23.746 s` and `20.622 s`, respectively.

## Tests and artifacts

- Connected-iPad waveform leaf isolation plus partial/final/readiness tests:
  `5 PASS`.
- Connected-iPad NLE composition plus frame-grid tests: `8 PASS`.
- Generic iOS and Release builds: PASS.
- Release install/launch/readback: `01.02.31 (263)` PASS.
- P1: `ios/Reports/BetaDeviceTest/01.02.30-262-p1-waveform-leaf-after-30m-1000/`
- P2: `ios/Reports/BetaDeviceTest/01.02.30-262-p2-composition-detached-30m-1000/`
- dense/P3: `ios/Reports/BetaDeviceTest/01.02.30-262-dense-playback-30m-1000/`

No new signposts were added. The existing app-log fields and retained signpost
owners were used as directed. The optional full retained CALayer/Metal
replacement remains a separate exploratory queue item; no overlay coexistence
prototype was added to main.
