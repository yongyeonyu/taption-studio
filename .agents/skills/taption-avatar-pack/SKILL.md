---
name: taption-avatar-pack
description: Generate, normalize, inspect, or repair full, partial, or static Taption avatar packs from an uploaded human, animal, or character reference, producing app-ready 5x5 PNG sheets with stable identity and geometry.
---

# Create Taption avatar packs

## Load the contract

Read `references/avatar.md` completely before asking questions, generating an
image, normalizing a sheet or reporting a result. Treat it as the canonical tile
map, style menu, geometry contract, filename contract and acceptance checklist.

Do not change Taption application source, UI, bundled packs or project data while
fulfilling an image-generation request unless the user separately asks for that
change. Do not add generated sheets to the repository unless explicitly asked.

## Establish the request

- Inspect every attached reference at original detail before generating.
- If no usable reference is attached, ask the user to attach one.
- Ask for the avatar name when it is absent.
- Ask for the visual style when it is absent. Recommend
  `Original lock / expression only` first, then two reference-appropriate
  alternatives from the contract.
- Do not repeat a question the user has already answered.
- Infer face-only versus full-body from the source. Ask only if the source or the
  requested crop makes the stable anchor genuinely ambiguous.
- Convert requests for a named living artist or protected franchise into broad,
  non-infringing visual traits as defined by the contract.

## Generate and normalize

- Establish one neutral master identity and geometry anchor before producing
  variants.
- Unless the user explicitly requests a static or partial pack, generate the
  complete Talking and Expression pair as separate 25-tile jobs while using the
  same neutral master.
- For a static pack, place the only avatar in Talking tile 1 and leave tiles
  2-25 fully transparent. The Expression sheet is optional.
- For a partial motion or expression pack, keep every unused cell fully
  transparent. Talking tile 1 remains mandatory.
- Use the image-generation tool with the attached reference for all rendered
  artwork.
- Follow the exact tile maps in `references/avatar.md`; never substitute a second
  expression sheet for the Talking sheet.
- Normalize each production result to a genuine transparent 1800x1800 PNG with a
  strict 5x5 layout and 360x360 logical cells.
- Keep production files free of grids, circles, numbers, labels, checkerboards or
  guide pixels. Create guided previews only as separate QA artifacts.
- The existing face-sheet normalizer may be used when its assumptions fit:

```bash
xcrun swift ios/Scripts/normalize_avatar_imagegen_sheet.swift RAW OUTPUT QA_PREVIEW
```

  Never accept its output without running the contract checks, and do not use a
  face-only anchor for a full-body pack.

## Validate and deliver

- Check every populated cell and every provided sheet against the applicable
  acceptance items in `references/avatar.md`.
- Repair or regenerate a failed tile or sheet before calling the pack app-ready.
- Deliver Talking sheets as PNG files for in-app import (the app's `Avatars` root now lives
  in Application Support, not in Files); deliver a same-named Expression
  PNG only when it has populated cells. Include guided QA previews separately
  when they help the user inspect centering.
- Show every delivered final sheet in the response and report the avatar name,
  chosen style, dimensions, transparency, populated tile numbers, resulting
  Fixed/Talking availability, safe-area result and identity/geometry result.
- If any required check remains unproved, state that clearly and do not label the
  result app-ready.
