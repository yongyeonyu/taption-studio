# Taption Branding

## Purpose

This document records the current `Taption` rename decision, the owner files
that carry the public product name, the earlier icon candidate set, and the
current live icon decision.

`Taption` means `touch + caption`.

## Current rename owners

- App display name: `taption.xcodeproj/project.pbxproj`
- App-visible title copy: `Taption/Core/Utilities/AppUIStrings.swift`
- App Store name and public copy: `Taption/Core/AppStore/AppStoreProductPageCopy.swift`
- Permission copy: `Taption/Core/Privacy/PrivacyPermissionCopy.swift`
- Existing asset catalog owner: `Taption/Assets.xcassets/AppIcon.appiconset`
- Branding doc owner: this document

## Palette

- Background: `#05070C`
- Border glow: `#0A2B38`
- Fluorescent blue: `#16D8FF`
- Bright aqua: `#67F0FF`
- Soft white: `#EAF7FF`
- Accent violet: `#C86BFF`

The current candidate set stays close to the existing black + fluorescent-blue
editor identity so the icon still feels native to the app UI.

## Candidate set

| ID | Direction | Notes |
|---|---|---|
| 01 | Simple wordmark | Clean `Taption` wordmark inside the app-icon frame. |
| 02 | Arrow `T` | `"<- T ->"` timeline-control monogram. Best match for the current touch editing UX. |
| 03 | Stacked `T` title | `tap / i / on` arranged around a large `T`. |
| 04 | Split-title `T` | Long vertical `T` stem with `ap` / `ion` split across two rows. |
| 05 | Finger + `T` emblem | Stylized tap/finger gesture over a `T` monogram. |

Rendered previews live under `Reports/Snapshots/Branding/`.

## Current recommendation

Candidate `02` is the strongest default if the owner wants a single icon
quickly. It keeps the existing timeline/trim identity, reads well at small
sizes, and does not depend on long text remaining legible.

Candidate `01` is the safest wordmark-only option if the owner wants the name
itself to be the brand signal.

## Current asset-catalog decision

The live asset-catalog owner remains `AppIcon.appiconset`, and it now carries
the final reference-based wordmark direction rather than the earlier Arrow `T`
candidate.

Current live files:

- `Taption/Assets.xcassets/AppIcon.appiconset/AppIcon.png`
- `Taption/Assets.xcassets/AppIcon.appiconset/AppIcon-dark.png`
- `Taption/Assets.xcassets/AppIcon.appiconset/AppIcon-tinted.png`

The applied icon keeps:

- a black rounded-square base
- centered `Taption` wordmark
- softened rounded lettering
- cyan/blue text on black
- subtle 3D gloss/shadow depth instead of a flat mark

Rendered proof for the applied direction lives at
`Reports/Snapshots/Branding/taption_icon_final_wordmark_3d.png`.

The earlier candidate exploration is preserved as historical branding context in
this document and older reports, but the live repo owner is now the final
wordmark-based app icon direction rather than a maintained local SVG candidate
set.
