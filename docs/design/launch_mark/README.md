# F1 — Taption Launch Mark

Static launch screen driven by the `UILaunchScreen` Info.plist dictionary
(no storyboard). The mark is a **true vector PDF** (axial-shading gradients +
embedded font subset, zero raster) so it stays crisp at every scale.

## What ships

| Piece | Location |
|---|---|
| Launch mark (vector PDF) | `ios/Taption/Assets.xcassets/LaunchMark.imageset/LaunchMark.pdf` |
| Launch background color | `ios/Taption/Assets.xcassets/LaunchBackground.colorset` (`#08080D`, matches the app-icon field) |
| Plist wiring | `ios/Taption/Info.plist` → `UILaunchScreen` → `UIImageName=LaunchMark`, `UIColorName=LaunchBackground` |
| Guard test | `ios/TaptionTests/Core/LaunchScreenConfigurationTests.swift` |

## Design

Reuses the app-icon motif: three staggered gradient capsule bars (the
subtitle-line metaphor) —

- warm  `#EE4C3E → #F5872E → #F7CE4A`
- green  `#3DBE6E → #37C9A2 → #24C9F5`
- blue   `#4E7BF0 → #A24BE0`

with the "Taption" wordmark set in **SF Pro Rounded Bold** (weight axis 680),
whose rounded terminals echo the capsule shapes. Off-white `#F2F4F5` text.

Preview: `LaunchMark_preview.png` (rendered at 3× on the launch background).

## Regenerating

The PDF is produced deterministically by a CoreGraphics/CoreText script
(kept out of the compiled source tree). To tweak geometry, colors, or the
wordmark and re-emit both the PDF and preview:

```sh
swift docs/design/launch_mark/GenerateLaunchMark.swift <output-dir>
cp <output-dir>/LaunchMark.pdf ios/Taption/Assets.xcassets/LaunchMark.imageset/LaunchMark.pdf
cp <output-dir>/LaunchMark_preview.png docs/design/launch_mark/LaunchMark_preview.png
```

> Note: if C1's dark-gray base theme lands, consider re-tuning
> `LaunchBackground` from `#08080D` toward the confirmed base tone so the
> launch → first-frame transition is seamless. Kept near-black here to match
> the shipping app-icon field and stay independent of the C1 color gate.
