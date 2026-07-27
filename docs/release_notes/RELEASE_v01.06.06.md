# Taption 01.06.06 (638)

- Release app version: `01.06.06`
- Document version: `01.06.06-ios`
- App build number: `638`

## Clip trim endcap controls

- The first clip's leading trim arrow and the final clip's trailing trim arrow
  are no longer clipped at the project content boundary.
- Both endcap controls retain their complete 52pt touch surface and keep the
  exact project-frame boundary as their trim anchor.
- The clip strip permits endcap overflow, and the bounded retained GPU window
  includes a 26pt gutter only where it meets the project start/end.

## Validation

- The final clip-strip, retained-window and version regression selection passed
  `95/95`.
- Version validation and the generic iOS build passed.
- The connected iPad install, launch and installed-app readback passed as
  `01.06.06 (638)`.
- Direct screen-pixel and physical-touch confirmation on the representative
  subtitle project remains pending; build/install/readback alone are not
  treated as interaction proof.
