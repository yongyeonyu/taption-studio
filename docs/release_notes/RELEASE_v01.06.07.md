# Taption 01.06.07 (639)

- Release app version: `01.06.07`
- Document version: `01.06.07-ios`
- App build number: `639`

## Clip trim endcap controls

- The first leading arrow places its arrow tip on project frame `0` while
  moving the complete arrow and 52pt touch surface inward.
- The final trailing arrow applies the symmetric inward placement while its tip
  remains on the exact final project frame.
- The UIKit scrub pass-through columns consume the same inset centers as the
  SwiftUI handles, so visible endcap controls retain the complete physical
  touch target.
- Interior clip boundaries keep their existing centered arrow geometry, and
  the bounded four-viewport retained GPU window is unchanged.

## Validation

- The final clip-strip, retained-window and version regression selection passed
  `95/95`.
- Version validation and the generic iOS build passed.
- The connected iPad install, launch and installed-app readback passed as
  `01.06.07 (639)`.
- Direct screen-pixel and physical-touch confirmation on the representative
  subtitle project remains pending; build/install/readback alone are not
  treated as interaction proof.
