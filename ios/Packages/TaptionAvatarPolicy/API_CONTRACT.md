# TaptionAvatarPolicy API contract

`TaptionAvatarPolicy` is the UI-free source package for Taption avatar-pack
identity, sheet geometry, populated-tile inspection and render-token contracts.
Its first public contract is `01.00.00`.

The package may use Foundation value types only. It must not import UIKit,
SwiftUI, AppKit, CoreGraphics, ImageIO, AVFoundation or the Taption application.
PNG decoding, file coordination, project persistence, subtitle integration,
rasterization and UI publication remain owned by the app.

## Public API

- `SpeakerAvatarPackKind`, `SpeakerAvatarTileSelection` and
  `SpeakerAvatarPackCapabilities`: full, partial and representative-only pack
  capabilities.
- `SpeakerAvatarPlaybackMode` and `SpeakerAvatarCharacterReference`: stable
  project-facing identity and mode values.
- `SpeakerAvatarFrameToken` and `SpeakerAvatarTransitionToken`: deterministic
  preview/export render-token contracts.
- `SpeakerAvatarStableHash`: stable seed mixing used by the app-facing frame
  resolver.
- `SpeakerAvatarSheetPolicy`: exact 1800 x 1800, 5 x 5, 360 px tile geometry
  and alpha-only occupied/safe-area inspection.

The app reaches these types through
`Taption/Core/Common/Models/SpeakerAvatarPerformance.swift`. PNG decoding stays
in `SpeakerAvatarPackStore.swift`, which passes decoded alpha bytes into the
package policy.
