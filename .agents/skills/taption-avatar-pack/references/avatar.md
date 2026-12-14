# Taption avatar pack generation rules

This is the canonical production contract for turning one uploaded human,
animal or character reference into a Taption Avatar Pack. A complete generated
pack is exactly two distinct production images:

- Talking: 25 speech-motion tiles.
- Expression: 25 emotion and situation tiles.

The two sheets together contain 50 usable images. Do not deliver two copies or
near-copies of the same expression sheet.

The app also accepts intentionally incomplete packs:

- **Static**: Talking tile 1 only; tiles 2-25 are transparent. Expression is
  optional. Taption registers the avatar but disables Talking/automatic mode.
- **Partial motion**: Talking tile 1 plus any populated subset of tiles 2-25.
  Taption enables Talking/automatic mode and uses only populated Talking tiles.
- **Partial expression**: Expression may contain any populated subset of its 25
  cells. Taption shows only those populated expressions.

Talking tile 1 is mandatory in every accepted pack. An Expression PNG by itself
does not register an avatar. Blank cells must be genuinely transparent; do not
fill them with placeholder art, guides or a white background. Unless the user
explicitly requests static or partial output, create the complete 25+25 pack.

## 1. Required questions

Before generation, obtain these two answers if the user has not already supplied
them:

1. **Avatar name**: free-form. This becomes the visible avatar name and both PNG
   filenames.
2. **Visual style**: offer a short recommendation based on the reference, with
   `Original lock / expression only` first unless the user has already requested
   a transformation.

Do not ask again when the answer is already present in the conversation. Infer
face-only or full-body from the reference unless the intended crop is genuinely
ambiguous.

## 2. Style catalog

The generation workflow can offer these styles. When the user is unsure, inspect
the reference and recommend the three best fits rather than presenting the whole
catalog as a blocking questionnaire.

| Code | Style | Contract |
|---|---|---|
| A | Original lock / expression only | Preserve the source or approved neutral master shape, linework, colors and proportions; change only expression and the permitted small motions. |
| B | Cute chibi sticker | Large readable features, compact proportions, clean sticker outline. |
| C | Clean 2D flat | Simple shapes, restrained palette, uniform clean outline. |
| D | Cel animation | Crisp animation cels, controlled shading, consistent model sheet. |
| E | Anime or manga | Stylized eyes and linework while keeping identity-defining geometry. |
| F | Webtoon | Clean digital line, soft color, readable mobile-scale expressions. |
| G | Retro textbook cartoon | Friendly mid-century educational-cartoon simplicity without copying a specific character. |
| H | Satirical TV cartoon | Bold outline, flat color and compact sitcom caricature without copying a named franchise, character design or signature palette. |
| I | Caricature | Selective feature emphasis while retaining recognizability and the locked outer contour. |
| J | Pixel art | Deliberate pixel grid, limited palette, no accidental anti-aliased style drift. |
| K | 3D toy or clay | Consistent miniature material, camera, lighting and proportions. |
| L | Mascot or logo | Iconic silhouette, minimal detail, strong small-size readability. |
| M | Picture-book | Soft illustrative texture and warm simplified forms. |
| N | Hand-drawn marker doodle | Organic line variation faithful to a supplied drawing. |
| O | Geometric or low-poly | Simplified planar forms with a stable silhouette. |
| P | Paper-cut or collage | Layered paper shapes with consistent edge and shadow treatment. |

If the user names a living artist, a franchise or a protected character style,
do not copy it directly. Translate the request into broad traits such as line
weight, shape simplicity, shading, palette density and mood, explain the safe
translation briefly, and continue with the user's subject and identity.

### Original-lock behavior

`Original lock / expression only` is the default for a cherished drawing, logo,
existing mascot or a human whose identity must remain exact.

- Use the uploaded reference itself, or one approved neutral conversion, as the
  immutable geometry master.
- Preserve outer contour, internal color regions, line weight, proportions,
  clothing and fixed accessories.
- Animate mainly eyebrows, eyelids, pupils and mouth.
- For animals, ears and whiskers may move only slightly.
- For humans, only loose bang or hair-tip motion is allowed; the hairline and
  hairstyle remain fixed.
- Decorative effects may overlap the subject, but must never make the subject
  smaller or move its anchor.

## 3. Production sheet geometry

Every provided production sheet must satisfy all of these rules:

- Format: one-frame PNG with a real alpha channel.
- Canvas: exactly 1800x1800 pixels.
- Layout: exact 5x5 logical grid.
- Cell: exactly 360x360 pixels.
- Tile order: left to right, then top to bottom, numbered 1 through 25 only in
  documentation. Never render numbers into production art.
- Tile center: `(180, 180)` in cell-local pixel coordinates.
- Artwork safe area: all pixels with alpha greater than 4 must remain inside the
  circle centered at `(180, 180)` with radius 174 pixels. This leaves a transparent
  safety margin and prevents clipping in both round and square avatar modes.
- Background: fully transparent. A white background or visible checkerboard is
  not transparency.
- Production output contains no grid, circle, border, number, label, caption or
  guide mark.

The app's downloadable inspection guide is
`Avatars/Templates/Taption-Avatar-Guide.png`. The same folder also contains
`Talking-Template.png` and `Expression-Template.png`. Each contains a 1-pixel 50% gray cell
grid and a circle guide in every cell. Use it only as a QA overlay or generation
reference; never merge it into either production PNG.

### Face-only anchor

- Derive a stable face/head contour from the neutral master. Exclude whiskers,
  pointed ear tips, hair flyaways and floating decorative effects from the center
  calculation.
- Place that stable contour center at `(180, 180)` in every tile.
- Keep the neutral face scale unchanged across all 50 tiles.
- Do not crop the forehead, ears, cheeks, jaw, chin or first-row lower face.
- Ears, whiskers and effects may move without causing re-centering or rescaling.

### Full-body anchor

- Establish the neutral master's torso/primary-subject visual anchor and place it
  at `(180, 180)`.
- Reuse the same anchor, camera, scale, body proportions and baseline in all 50
  tiles. Moving limbs must not trigger automatic re-centering.
- Keep the complete primary character inside the radius-174 safe circle.
- If a pose cannot fit, reduce the gesture amplitude, not the character's base
  scale. Do not alternate between face-only and full-body framing.

### Decorative effects

- Prefer placing hearts, `Zzz`, punctuation, tears, sweat, sparkles, anger marks,
  heat waves and snowflakes over transparent space or partly over the subject.
- Never shrink or offset the subject to make room for an effect.
- Clip any remaining effect at the cell boundary and keep all visible production
  pixels inside the radius-174 safe circle.
- Effects must not leak into adjacent cells.
- Use meaningful color for effects: blue tears/sweat/cold, warm red or orange
  anger/heat, pink or red hearts/blush, yellow sparkles, and a coherent pack
  palette for punctuation and celebration.

## 4. Identity and motion by source type

### Human photograph or portrait

Preserve recognizability across all 50 tiles:

- Face outline, jaw, cheeks and facial proportions.
- Skin tone, hairline, hairstyle and hair color.
- Eye spacing, nose placement and identity-defining features.
- Glasses, moles, facial hair, earrings and other fixed accessories.
- Clothing, neck, shoulders and body position when present.

Permitted animation:

- Eyebrows: small raises, lowers and asymmetry appropriate to expression.
- Eyes: blink, left wink, right wink and modest changes in eye shape.
- Pupils: center, slightly left and slightly right; avoid restless or extreme gaze.
- Mouth: closed, small open, medium open, wide open and rounded speech shapes.
- Hair: slight loose-bang or tip motion only. Hair roots, hairline, part and overall
  silhouette stay fixed.

Do not reshape the jaw to match the mouth, change hairstyle, move glasses, add or
remove teeth or tongue unpredictably, change eye count, or alter identity between
tiles.

### Animal

- Lock the species, head/face contour, markings, fur-color regions, ear placement
  and characteristic features.
- Move eyebrows, eyelids, pupils and mouth for readable speech and emotion.
- Ears and whiskers may move subtly and smoothly; they must not jump, multiply,
  break, double the contour or change face scale.
- Preserve sex or requested feminine/masculine cues without stereotyping or
  changing the base anatomy.

### Existing drawing, mascot or abstract character

- Treat the supplied linework, silhouette, color blocks and proportions as the
  identity master.
- If the character lacks a human feature, adapt the semantic expression using its
  existing visual language instead of adding an unrelated face.
- Keep logos and signature marks consistent unless the user asks to remove them.

## 5. Talking sheet: exact 25-tile map

The Talking sheet is a combinatorial speech set, not an emotion sheet. It uses
five controlled eye/gaze states by five mouth phases. `Left` and `right` refer to
the avatar's anatomical side; the avatar's left eye appears on the viewer's right.

| Row | Eye/gaze state | Tile columns 1-5 |
|---|---|---|
| 1, tiles 1-5 | Center gaze, relaxed open eyes | closed, small open, medium open, wide open, rounded |
| 2, tiles 6-10 | Slight left gaze | closed, small open, medium open, wide open, rounded |
| 3, tiles 11-15 | Slight right gaze | closed, small open, medium open, wide open, rounded |
| 4, tiles 16-20 | Left wink | closed, small open, medium open, wide open, rounded |
| 5, tiles 21-25 | Right wink | closed, small open, medium open, wide open, rounded |

Talking tile 1 is the representative avatar: a relaxed, lightly speaking-ready
pose with the mouth closed. All 25 combinations must be visually distinct.

Continuity rules:

- Design each row so adjacent mouth phases form a smooth progression and can be
  played forward or backward without a scale or contour pop.
- Keep gaze displacement subtle and consistent; pupil displacement should not
  exceed about 5% of eye width from center unless the reference requires less.
- Coordinate only tiny secondary motion with mouth phase: cat ears/whiskers or
  human loose hair tips may ease by a few pixels.
- Do not use large emotion symbols in the Talking sheet.
- A closed-mouth tile must read as genuinely closed so Taption can hold it during
  silent audio even when a subtitle is present.

## 6. Expression sheet: exact 25-tile map

Tile 1 is the representative default smile. Tiles 1-10 are the high-confidence
automatic core; all 25 remain available for manual selection.

| Tile | Semantic tag | Visual direction |
|---:|---|---|
| 1 | `default_smile` | Neutral friendly smile, no large effect. |
| 2 | `joy` | Bright eyes and broad happy smile. |
| 3 | `laughter` | Clearly laughing eyes and open laugh. |
| 4 | `affection` | Warm loving expression with heart accent or heart eyes. |
| 5 | `encouragement` | Confident supportive smile with a small positive sparkle or cheer mark. |
| 6 | `agreement` | Calm affirmative expression suggesting a nod or confident assent. |
| 7 | `thinking` | Slight upward/side gaze, thoughtful brow and compact mouth. |
| 8 | `surprise` | Round eyes and mouth with a colored exclamation accent. |
| 9 | `sadness` | Lowered eyes/brows and a clear sad mouth. |
| 10 | `anger` | Angled brows and tense mouth with a colored anger mark. |
| 11 | `curiosity` | Interested gaze with a colored question mark. |
| 12 | `confusion` | Uneven eyes/brows and a squiggle or multiple small question accents. |
| 13 | `embarrassment` | Blush with a small sweat drop and shy gaze. |
| 14 | `worry` | Raised inner brows, worried mouth and restrained sweat. |
| 15 | `crying` | Readable blue tears without changing the face outline. |
| 16 | `apology` | Lowered contrite gaze and a small apologetic mouth. |
| 17 | `sleepy` | Closed or heavy eyes with colored `Zzz`. |
| 18 | `bored` | Half-lidded eyes and flat, uninterested mouth. |
| 19 | `frustrated` | Tight expression with a stress, heat or anger accent distinct from tile 10. |
| 20 | `celebration` | Delighted face with colored confetti or sparkles. |
| 21 | `heart_gesture` | Strong affection with hearts layered over available space or partly over the face. |
| 22 | `satisfied` | Content closed/soft eyes and a pleased small smile or glow. |
| 23 | `hungry` | Longing food-focused look, lip lick or restrained drool/food cue. |
| 24 | `hot` | Flushed heat, sweat and warm heat-wave accents. |
| 25 | `cold` | Shiver expression with blue breath or snowflake accents. |

Use the same semantics for every avatar but redraw effects in the avatar's own
style. Do not copy another character's marks pixel-for-pixel. Heart or `Zzz`
effects may overlap the face if space is tight; never reduce the face to fit them.

## 7. Generation prompt scaffold

Adapt this scaffold to the selected source type and style. Generate Talking and
Expression in separate calls so the two sheets cannot collapse into one design.

```text
Use the attached source as the only identity reference for [AVATAR_NAME].
Create one strict 5 by 5 character sheet containing exactly 25 variants for the
[TALKING or EXPRESSION] tile map supplied below.

Identity lock:
- Keep the same character, outer face/body contour, markings, colors, hairstyle,
  clothing, accessories, proportions, camera and scale in every cell.
- Style: [SELECTED_STYLE].
- Stable anchor: [FACE_CONTOUR_CENTER or BODY_ANCHOR] is identical in all cells.
- Change only the features and small secondary motions permitted by the Taption
  contract.

Layout:
- One character per conceptual cell, equal spacing, no overlap between cells.
- Generous transparent margin; all artwork remains inside each circular safe area.
- Transparent background, no checkerboard.
- No text, captions, numbers, borders, grid lines, circles or guide marks.
- Decorative effects may overlap the character but may not shrink or move it.

Tile map:
[INSERT THE EXACT 25-TILE MAP FROM THIS DOCUMENT]
```

An image model may return a square size other than 1800 pixels or imperfect cell
spacing. Treat that as raw artwork only. Deterministically split, align, scale,
clip and resample it before delivery; never call the raw result app-ready.

## 8. App-ready filenames and folders

Deliver the full production pair with identical base filenames:

```text
Avatars/
  Talking/
    <Avatar Name>.png
  Expression/
    <Avatar Name>.png
```

For a static or Talking-only partial pack, omit the `Expression` file. For a
partial Expression pack, use the same base filename as Talking. The app creates
its own internal transparent fallback sheet; users never need to create a blank
Expression PNG.

The app pairs filenames case-insensitively after Unicode normalization, but the
delivered pair should use exactly the same spelling and capitalization. The base
filename becomes the avatar's visible name.

Apply the app's current filename safety rule before delivery:

- Trim leading/trailing whitespace.
- Replace `/`, `:` and control characters with `-`.
- Trim leading/trailing dots, hyphens and spaces.
- Limit to 80 characters.
- Use `Imported Avatar` only if nothing remains.

Do not append `_talking` or `_expression` to these filenames; their parent
folders identify the sheet kind. Deliver the PNGs for in-app import: the app
stores its `Avatars/` root under Application Support, not Files.

## 9. Acceptance checklist

Validate mechanically where possible and visually at original resolution. The
pack passes only if every applicable item below passes for every provided sheet.

### File and cell checks

- Talking is a decodable one-frame PNG; Expression is optional.
- Exactly 1800x1800 pixels with a real alpha channel.
- Talking tile 1 is populated. Every unused cell is fully transparent.
- Every populated cell is an exact logical 360x360 cell and every visible pixel
  stays inside its cell-local radius-174 safe circle.
- No rendered background, checkerboard, grid, circle, number, label or guide.
- A complete pack has 25 distinct Talking combinations and 25 distinct
  Expression semantics. Static and partial packs report their exact populated
  tile numbers instead.

### Geometry checks

- Face-only stable contour center: `(180, 180)` with a target tolerance of 2
  pixels after normalization.
- Face contour width and height: no more than 2% variation from neutral unless a
  source-specific manual mask proves the outer contour itself did not move.
- Hairline/root drift: at most 2 pixels; loose human hair-tip motion: at most 6
  pixels.
- Full-body torso/primary anchor: at most 2 pixels drift; same base scale and
  baseline across all 50 tiles.
- Effects are excluded from anchor measurements and never cause subject shrink or
  repositioning.

### Identity and artifact checks

- Overlay every populated tile against the neutral master and inspect contour
  stability.
- Verify eyes, eyebrows, pupils and mouths change intentionally while identity
  landmarks remain fixed.
- Check the entire first row for clipped chin/lower face and clipped upper contour.
- Check whiskers and face outlines for gaps, doubled strokes, dirty joins or stray
  lines.
- Check for duplicated or missing ears, eyes, pupils, teeth, tongues, glasses,
  limbs and accessories.
- Verify hearts, tears, sweat, punctuation, sparkles, anger, sleep, heat and cold
  effects use intentional color and remain safely clipped.
- When both sheets are provided, confirm Talking and Expression are visibly
  different sheets and follow their respective maps.

If any check fails, repair or regenerate the affected tile/sheet and repeat the
full check. Report failed or unmeasured items honestly; only a fully passing pair
may be described as ready for Taption import.
