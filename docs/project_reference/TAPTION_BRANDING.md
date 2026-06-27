# Taption Branding

## Purpose

This document records the current `Taption` rename decision, the owner files
that carry the public product name, and the current live icon decision.

`Taption` means `touch + caption`.

## Current Rename Owners

- App display name: `ios/taption.xcodeproj/project.pbxproj`
- App-visible title copy: `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`
- App Store name and public copy: `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`
- Permission copy: `ios/Taption/Core/Common/Privacy/PrivacyPermissionCopy.swift`
- Asset catalog owner: `ios/Taption/Assets.xcassets/AppIcon.appiconset`
- Branding doc owner: this document

## Current Asset-Catalog Decision

The live app icon uses the selected A direction from the late-June icon pass:
a flat 2D stack of three separated capsule caption lanes on a dark blue-black
background. The capsules have fluorescent green, violet, and yellow fills with
solid darker outlines. The earlier tail/3D/gloss treatments are not part of the
current live decision.

Current live files:

- `ios/Taption/Assets.xcassets/AppIcon.appiconset/AppIcon.png`
- `ios/Taption/Assets.xcassets/AppIcon.appiconset/AppIcon-dark.png`
- `ios/Taption/Assets.xcassets/AppIcon.appiconset/AppIcon-tinted.png`

Current live visual contract:

- dark, almost-black background with a subtle blue gradient
- no text wordmark inside the app icon
- three flat 2D capsule lanes
- no tail shape
- capsules are separated enough not to overlap
- capsule fills use fluorescent green, violet, and yellow
- capsule outlines are darker solid strokes
- no 3D extrusion on capsule bodies

Rendered proof for the selected direction:

- `ios/Reports/Snapshots/Branding/taption_icon_proposal_clean_stack_no_tail.png`
- `ios/Reports/Snapshots/Branding/taption_icon_proposals_no_tail_contact_sheet.png`

## Historical Candidates

Earlier candidates are preserved only as exploration artifacts under
`ios/Reports/Snapshots/Branding/`. They are not live product truth.

Historical directions included:

- wordmark-only icons
- arrow / timeline-control monograms
- stacked `T` title treatments
- finger / tap emblems
- 3D wordmark and glossy capsule experiments
- no-tail alternatives: clean stack, playhead stack, caption cards

## Maintenance Rule

When the owner chooses a new app icon direction:

1. update the three asset catalog PNG files
2. update this document's Current Asset-Catalog Decision
3. keep rejected previews in `ios/Reports/Snapshots/Branding/` only as reference
4. do not treat generated proposal files as live truth unless they were copied into `AppIcon.appiconset`
