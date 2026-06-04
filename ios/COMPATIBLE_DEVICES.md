# Compatible Devices

Last updated: `2026-06-01`

## Current app target
- Platform target: `iOS / iPadOS 18.0`
- Device families: `iPhone + iPad`
- Current rule: if a future feature or SDK change removes support for any device below, update this file and mention the drop in the release summary before shipping.

## Runtime resource policy
- Taption uses `DeviceResourceManager` to auto-tune preview resolution, waveform density, and deferred loading based on device memory, CPU, low-power mode, and thermal state.
- Current feature set does **not** intentionally block any iOS 18 / iPadOS 18 compatible device.
- Older supported devices may run with lower preview resolution or lighter waveform density, but they remain in the supported list.

## Supported iPhone models
- iPhone XR
- iPhone XS
- iPhone XS Max
- iPhone 11
- iPhone 11 Pro
- iPhone 11 Pro Max
- iPhone 12
- iPhone 12 mini
- iPhone 12 Pro
- iPhone 12 Pro Max
- iPhone 13
- iPhone 13 mini
- iPhone 13 Pro
- iPhone 13 Pro Max
- iPhone 14
- iPhone 14 Plus
- iPhone 14 Pro
- iPhone 14 Pro Max
- iPhone 15
- iPhone 15 Plus
- iPhone 15 Pro
- iPhone 15 Pro Max
- iPhone 16
- iPhone 16 Plus
- iPhone 16 Pro
- iPhone 16 Pro Max
- iPhone 16e
- iPhone SE (2nd generation)
- iPhone SE (3rd generation)

## Supported iPad models
- iPad Pro (M4)
- iPad Pro 12.9-inch (3rd generation and later)
- iPad Pro 11-inch (1st generation and later)
- iPad Air (M2)
- iPad Air (3rd generation and later)
- iPad (7th generation and later)
- iPad mini (5th generation and later)

## Release rule
- Every release that changes `deployment target`, `SDK requirements`, `GoogleMobileAds`, `AVFoundation export`, `Speech`, or `GPU-heavy rendering` must re-check this file.
- If a feature becomes unsupported on part of the current list, do not silently ship it. Update this file, update `AGENTS.md`, and call out the dropped devices in the release notes.
