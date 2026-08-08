# Taption 00.00.54 (55)

- Release app version: `00.00.54`
- Document version: `00.00.54-ios`
- App build number: `55`
- TestFlight build number: `55`
- Engine contract: `01.07.00`

## Changes

- Kept retained timeline-lane translation synchronization at exactly `0pt` through the package-owned page/host placement contract.
- Removed the previous gesture-direction prediction from shipping retained-page placement after build-54 iPad evidence showed that an 8:1 page left by one drag exposed the waveform during an immediate reverse drag.
- Kept the same adaptive 4–10 viewport allocation but split it symmetrically, so a 10-viewport page has 4.5 viewports of runway in either direction without changing memory capacity or raster resolution.
- Continued sampling the single canvas motion tracker only for the interaction/settle capacity hold; its previous-gesture direction can no longer move or clip shipping pixels.
- Added the measured 1,366pt iPad reversal geometry as a package regression test.

## Evidence status

- `TaptionCoreEngine` passed 84/84, including the measured physical-reversal coverage regression.
- The focused app direction/retained-page contract passed 23/23 on the iPad simulator.
- The exact normal/edit fast-reversal UI test passed 1/1 across six gestures and 28 active waveform presentation samples. Leading/trailing frame delta, Metal correction, tracker origin delta and active lane frame/offset spans were all exactly zero.
- Every active sample used `retained_swiftui_page` with stationary symmetric placement. The worst residual edge was 0.431pt, below one physical pixel at the simulator's 2x scale; no active sample used Metal or a stale transform.
- Build 54 was installed and read back on the connected iPad before this change. Its real 100% zoom reversal reproduced the rejected behavior: retained-page coverage fell to 0.20388 and the trailing presented-frame delta reached 17 frames while lane input synchronization itself remained `0pt`.
- Build 55 physical-device build, install/readback and normal/edit interaction proof remain separate pending gates.
