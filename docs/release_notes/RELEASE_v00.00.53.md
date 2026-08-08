# Taption 00.00.53 (54)

- Release app version: `00.00.53`
- Document version: `00.00.53-ios`
- App build number: `54`
- TestFlight build number: `54`
- Engine contract: `01.07.00`

## Changes

- Locked retained timeline-lane translation synchronization to exactly `0pt`; any nonzero drift now fails the contract.
- Moved the UI-free retained-page window and exact page/host placement into `TaptionCoreEngine`; the package contract has no prediction input and always returns `0pt` correction.
- Made one timeline-canvas tracker resolve the immutable page window, capacity, direction, owner, and total-frame identity consumed by both waveform pixels and their retained host.
- Kept the high-resolution retained waveform page as the shipping owner before, during, and after drag; asynchronous Metal presentation is now opt-in diagnostics and cannot move shipping pixels.
- Added bounded reconstructible telemetry for the visible and presented frame spans, placed and pending page geometry, final layer transform, pixel owner, and tracker identity.

## Evidence status

- `TaptionCoreEngine` tests passed 83/83, including public and binary-consumer API coverage for the new exact placement contract.
- Focused waveform presentation tests passed 48/48 on the iPad simulator.
- The 30-second H.264/AAC fixture loaded 2,880 real waveform peaks across eight cache levels with exact coverage through frame 893.
- Fast rapid-reversal trackpad validation passed in normal and edit mode across six gestures. All 28 active presentation samples used `retained_swiftui_page`; leading/trailing frame delta, Metal correction, tracker origin/width delta, and active lane frame/coordinate spans were all exactly zero. No presenting-to-blank transition or uncovered retained window was recorded.
- Before/mid-drag/after screenshots remained visible in both modes; the maximum subpixel edge remainder was 0.353pt (less than one 2x simulator pixel), with no full pixel uncovered.
- Physical-device runtime behavior remains a separate delivery gate.
