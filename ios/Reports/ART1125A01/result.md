# ART1125A01: monospaced font trial for feature-phone text art (FEAT-030)

Owner 2026-11-28: try Nanum Gothic Coding for the 26 multi-line arts in
`Taption/Resources/FeaturePhoneArt.json`. This is a trial only: no app code
changed and nothing is bundled.

## Font

- NanumGothicCoding-Regular.ttf from Google Fonts
  (`google/fonts/ofl/nanumgothiccoding`), 2,315,924 bytes, SHA-256
  `787effd7efed2abca88ade231faa8191f4e9fcf85b1805a13ee1dc3724b72089`.
- SIL OFL 1.1, with Reserved Font Names (Nanum, NanumGothic…). It can be
  bundled in the paid app unmodified, with the license. A subset or other
  modification must not use those names.
- Not in the repository. The trial copies were deleted on the owner's request
  ("글꼴 지우기", 2026-11-29).

## Method

`render.swift` (CoreText, 22 pt) checked each character for a glyph in the
font and measured advances in cells (1 cell = the advance of "a", 11 pt). It
then drew every art twice, once in Nanum Gothic Coding and once in Apple SD
Gothic Neo for comparison: `nanum_gothic_coding_sheet.png`,
`nanum_gothic_coding_measure.json`.

## Result

- Only 5 of 26 arts are fully covered by the font: 3 모나, 5 곰 얼굴,
  7 ASCII 토끼, 8 ASCII 고양이, 14 춤추는 사람.
- The other 21 need fallback glyphs that the font lacks:
  - half-width katakana: ﾟ ･ ﾉ ｡;
  - rounded box corners: ╭╮╯╰;
  - ‿ ⁀, ヽ, ゜, Д, ᴥ, ═ ▄ ▇ ︻, ↻ ⇆ ❚, and the emoji.
  Fallback glyphs come from other fonts with other widths, so they break
  the cell grid.
- Every glyph the font has is a whole number of cells (1 or 2).
  CJK-ambiguous characters such as ω, ・, 。 and ∀ are 2 cells wide.
- In the sheet:
  - Arts built from box-drawing lines line up better than with the
    proportional font: 2 고양이 길쭉, 19 기차, 20 생일 케이크,
    21 피아노 고양이, 22 사랑 고백, 23 행진.
  - Kaomoji-style faces spread out, because their Japanese symbols become
    double width: 11, 12, 14, 15, 25, 26.

## Conclusion so far

Nanum Gothic Coding alone does not render all 26 arts as intended. The art
data was not authored for one cell model. Options for the owner:

1. Adopt Nanum Gothic Coding and re-author the arts to its cells and glyph
   set: replace the missing characters and space by its 1- and 2-cell widths.
2. Mark each art with the font it was drawn for: monospaced for box-line
   arts, proportional for kaomoji-style arts.
3. Trial another font (D2Coding, or a CJK monospace with wider coverage such
   as Noto Sans Mono CJK KR, about 16 MB).

## Second trial: D2Coding and Noto Sans Mono CJK KR (owner 2026-11-28)

Same script and method (a fifth argument now sets the sheet caption).

- D2Coding-Ver1.3.2-20180524.ttf (naver/d2codingfont release VER1.3.2),
  4,185,844 bytes, SHA-256
  `8b1b23e5de4dff652fb0b938528150d2f531edfda281d3944618b655711aba84`.
  OFL 1.1. Output: `d2coding_sheet.png`, `d2coding_measure.json`.
- NotoSansMonoCJKkr-Regular.otf (notofonts/noto-cjk `Sans/Mono`),
  16,389,532 bytes, SHA-256
  `d5afed9988a28ae96afb0f4791754d3c9f4f08d08477eb1a7d6e2d905679a472`.
  OFL 1.1. Output: `noto_mono_cjk_kr_sheet.png`,
  `noto_mono_cjk_kr_measure.json`.

"Clean" means every glyph is in the font and is a whole number of cells.

| Font | Arts fully covered | Clean arts | Distinct missing glyphs |
|---|---|---|---|
| Nanum Gothic Coding | 5 | 5 (3, 5, 7, 8, 14) | about 30 |
| D2Coding | 4 | 4 (3, 7, 8, 18) | about 20 |
| Noto Sans Mono CJK KR | 17 | 4 (5, 8, 14, 20) | 13 |

- D2Coding has the rounded corners ╭╮╯╰, ‿, ═ ▄ ▇ and ↻ ⇆ ❚ that Nanum
  lacks, but still lacks half-width katakana (ﾟ ･ ﾉ ｡), ・, ヽ, ゜, Д, ᴥ, ︻
  and the emoji. Its cells are all whole (1 or 2).
- Noto Sans Mono CJK KR covers the most, but it is monospaced only for
  ASCII. Hangul is 1.84 cells (920 units, not 1000), ω 1.56, Д 1.42,
  ° 0.74, · 1.12. So 13 of its 17 covered arts still drift, including every
  art with Hangul text. It is also about 16 MB.

No tested font renders all 26 arts on a fixed grid. Coverage and a strict
grid trade against each other.

## Re-authored for D2Coding (owner 2026-11-28: "D2Coding 맞춰 다듬기")

`ios/Taption/Resources/FeaturePhoneArt.json` was rewritten line by line.
Only the data changed: no app code reads this file yet, and the font is not
bundled. Names, tags, categories and the count stay the same. The `notes`
now say the arts are drawn for D2Coding cells, and a new `fontReference`
names the font, version, license and cell model.

Before and after, measured with `render.swift` on D2Coding:

| | Before | After |
|---|---|---|
| Arts with every glyph in D2Coding | 4 | 26 |
| Arts with a glyph off the 1/2-cell grid | 0 | 0 |
| Distinct missing characters | 18 | 0 |

Substitutions:

| Was | Now |
|---|---|
| ｡ ﾟ ゜ ･ ・ | 。 ° · |
| ﾉ | ノ |
| ⁀ | ⌒ |
| ᴥ | ㅅ |
| ֊ | ‿ |
| ヽ 丶 | ＼ |
| ︻ | ▆ |
| Ｏ (train) | O |
| 🐰 | ♡ |
| 💛 | ♥ |
| ☕ | [_] (cup between the paws) |
| † (piano) | dropped |

☕ has its own D2Coding glyph, but its default presentation is emoji, so iOS
could draw it from Apple Color Emoji.

The Thai eyebrow marks in 15 눈썹 댄스 have no D2Coding form. The art now
raises the eyebrows with ˆ: `(ˆωˆ)` / `( ˆω·)ノ` / `(·ω·)`.

Spacing was then redone by cell count so that box sides and stacked parts
line up:

- tall cat, bear and dog sides;
- the train cars and couplers;
- the piano's right edge under ┐;
- the love-letter bubble and its tail, with the cat under the tail;
- the ears centered over each face (모나, 기코, 마법, 포옹, 뽀뽀);
- the sparkle trail in 12.

The sheet was checked by eye: `d2coding_reauthored_sheet.png` (left
D2Coding, right Apple SD Gothic Neo) and `d2coding_reauthored_measure.json`.
The original file is kept in this session's scratchpad.

Test: `TaptionTests/Core/FeaturePhoneArtD2CodingTests.swift`.

- `everyArtCharacterHasAD2CodingGlyph()` checks every character against
  one allowlist of D2Coding-measured characters, and checks that no line
  has trailing spaces.
- `boxShapedArtsKeepTheirSidesOnOneColumn()` checks equal line widths for
  the box arts, the piano edge column and the bubble width.

Evidence: `run.sh run1`, simulator iPad Pro 13-inch (M5), iOS 27.0, Debug,
build lock held. Both tests passed (2 tests, 1 suite). The simulator was
created for this run and deleted afterwards.

The old data would fail the first test: 23 of its characters are outside the
allowlist (ﾟ ･ ﾉ ᴥ ⁀ 🐰 💛 …). This was checked by running the allowlist
against the saved original file. The app was not rebuilt with the old file.

## Implementation (2026-11-29)

Cause of the shape loss: every display, export and import path trimmed each
line, rows were aligned one by one, and the caption font is proportional.

Solution:

- `FeaturePhoneArtPolicy.isArt` recognizes an art caption from its text: a run
  of lines equal to a bundled art, with at most one line changed. No project
  schema change.
- Picker: a "Text Art" tab with category and tag chips. A pick inserts the art
  on its own lines; past 20 lines it inserts nothing.
- Display lines, burned-in raster and player preview: indentation kept, no
  speaker avatar or prefix, rows left-aligned as one block placed by the style
  alignment, monospaced font shrunk until no row wraps and the block fits 80%
  of the frame height. Bold is not applied to art.
- Text hygiene proposes nothing for art.
- SRT export and import keep indentation; saving SRT with art shows a warning.
- Font: `FeaturePhoneArtFont` registers the bundled
  `D2Coding-Ver1.3.2-20180524.ttf`; Menlo is only the load-failure fallback.

## Font bundled (2026-11-29, owner "내려받아 넣기")

- Source: `naver/d2codingfont` release VER1.3.2,
  `D2Coding-Ver1.3.2-20180524.zip`, 21,256,997 bytes, SHA-256
  `0f1c9192eac7d56329dddc620f9f1666b707e9c8ed38fe1f988d0ae3e30b24e6`. Only the
  Regular TTF was taken, unmodified, to `Taption/Resources`: 4,185,844 bytes,
  SHA-256 equal to the trial value above.
- The zip holds no license file. `ThirdPartyNotices/D2Coding-OFL-1.1.txt` takes
  the copyright and trademark lines from the font's name table and the standard
  OFL 1.1 body from a local copy. Added to the notice index and
  `HelpNoticeCatalog` (12 definitions).
- Evidence: macOS CoreText run registered the file, resolved `D2Coding`, and
  found a glyph for every character of all 26 arts. `swiftc -parse`,
  `git diff --check` and the paid-release surface audit passed.
- Pre-existing, not changed: `test_audit_software_codec_release_gate.py` already
  failed 2 of 10 before this change, and the gate's `NOTICE_FILES` lists neither
  the kaomoji notice nor this one.

Acceptance: a picked art keeps its shape in the preview and the burned-in
video; ordinary captions and single-line kaomoji behave as before.

Tests (`TaptionTests/Core/FeaturePhoneArtCueTests.swift`), **app tests not
run**. The negative-check line is the change that should make each fail; none
was executed.

| Selector | Negative check |
|---|---|
| `bundledArtsAreRecognizedAndOrdinaryCaptionsAreNot()` | `isArt` returns false |
| `artKeepsItsIndentationAndDropsSpeakerDecorationWhenRendered()` | plain trim in `SubtitleLineDisplayPolicy`, or drop `!isArt` in `SpeakerDecoratedTextLayout` |
| `burnedInArtRowsShareOneLeftEdgeUnderCenterAlignment()` | `rowAlignment = style.alignment` |
| `artFontShrinksUntilTheBlockFits()` | `fittedFont` returns the base font |
| `textHygieneProposesNothingForArt()` | remove the early return in `singlePass` |
| `srtKeepsArtIndentationAndStillTrimsOrdinaryLines()` | revert the art branch in `SRTSpeakerColorCodec` |
| `insertionPutsArtOnItsOwnLinesAndRefusesPastTheLineLimit()` | remove the `canReplace` guard |
| `bundledD2CodingFontDrawsEveryArtCharacter()` | remove the TTF from Resources (resolves to Menlo) |

Static evidence: a macOS `swiftc` run of the art policy and font fitting over
all 26 arts reported 0 failures (recognition, prefixed and one-line-edited
forms, insertion, line limit, width fit; font resolved to Menlo). `swiftc
-parse` of the changed Swift files, `build_localization.py check`, its unit
test and `git diff --check` passed. The brand inventory check exits 1 on main
as well.

Not proved: app compile and tests; iOS rendering; picker UI and insertion in
the running editor; the SRT warning; project save and reopen (the package
records store the text as is, by reading the code).

Limits: Changing two or more lines of an art makes it an ordinary caption.
Search is by tag chips, not by name. The warning covers the main SRT save only,
not bundle, third-party, translation or batch exports. Text exports to editors
(FCPXML titles) do not carry the monospaced font. An SRT edited by another tool
that strips indentation cannot be restored.

## iPad UI test (2026-11-29, owner "아이패드 직접 확인")

iPad Pro 12.9 (6th generation), `Taption Tests` host, Debug `-O`, built from
`612e9ca5e` plus this change. The owner's FINALiER app was not touched.

- `KaomojiArtPickerUITests/testTextArtAndKaomojiGoIntoTheSubtitleBeingTyped`:
  executed 1, passed 1, failed 0, skipped 0 (`device/ui.xcresult`).
- Observed: the smiley on the keyboard toolbar opens the picker; the Text Art
  tab and the `#2ch` tag work; picking "모나" closes the picker and adds the three
  lines with their leading spaces to the caption being typed; a kaomoji then goes
  in at the caret; the keyboard stays up. The player preview draws the caption in
  the monospaced font with the indentation kept.
- Defect found and fixed: the popup's identifier replaced the identifiers of the
  mode chips, close button and grids. `KaomojiPickerView` now declares the popup
  a containing accessibility element. Without the fix the second device run
  failed with no match for `button.kaomoji_picker.mode.art`.
- Earlier failed runs were test-code faults (wrong subtitle row query, scroll,
  and an art query that also matched the tag chip), not product verdicts.
- Observation, unchanged: with the software keyboard up the art grid shows about
  one row.

## Simulator unit tests after merge (2026-11-29, owner "병합 후 시뮬레이터")

Run by the manager session on `4bee6d037` (contains the merge `0c90e4a36`);
counts read from `ios/Reports/REVFIX1128/run36feat030.xcresult` in the main
checkout (whole run 420 passed, 0 failed, 0 skipped).

| Suite | Passed | Failed |
|---|---|---|
| `FeaturePhoneArtCueTests` (with `bundledD2CodingFontDrawsEveryArtCharacter()`) | 8 | 0 |
| `FeaturePhoneArtD2CodingTests` | 2 | 0 |
| `HelpContentTests` (with `appBundleLoadsEveryThirdPartyNotice()`) | 23 | 0 |
| `SRTParserTests` | 8 | 0 |
| `SubtitleTextHygienePolicyTests` | 12 | 0 |

## Remaining

- The unit suites have not run on the iPad (app-hosted tests run inside
  FINALiER).
- Not checked: burned-in export shape, speakers on, all 26 arts, save/reopen,
  the SRT save warning and reimport, VoiceOver (`docs/planning_queue/test.md`).
- The bridge file stays in `pickle-bridge/inbox/`: its completion condition
  (all 26 arts keep their shape in a burned-in export, SRT warning working) is
  not proved yet. Moving it includes a push, which needs the owner's approval.

## 2026-12-08: directive check, prose warnings off art, all 26 in the burn-in

The coordinator asked for the directive to be compared with current
`origin/main` (`92d5b8cbc`), small gaps fixed, larger ones reported.

### Directive against source

| Directive | State |
|---|---|
| 1. Art tab in the picker: categories, name and tag search, one tap inserts | Present. Categories and tag chips; no typed search and no search by name (same focus constraint as the kaomoji tab; typed search is `KAOSRC1208`). |
| 2. Monospaced font for that caption only | Present: D2Coding 1.3.2 (OFL 1.1), bundled unmodified with its notice; other captions keep their font. Not present: offering monospaced fonts the user imported. |
| 3. Burn-in only; SRT warning; no hygiene on art | Present: burn-in keeps the shape, hygiene proposes nothing, SRT export and import keep indentation, the main SRT save shows a warning. The warning is not shown by the bundle, third-party, translation and batch exports. |
| Completion: all 26 keep their shape burned in | Was proved for one art only. Now tested for all 26 (below). |
| Completion: SRT art-line handling works | Code present (`completeSRTSaveSuccess`); not exercised by a test or on a device. |

### Cause and solution of the gap fixed

- A text-art caption raised the warnings written for prose. Every art has
  three or more rows, so each raised "wraps on canvas" (or "too many lines");
  22 of 26 contain brackets; several exceed the length limit; the linguistic
  rules read the rows as words.
- `SubtitleLintEngine.lint` now returns only the too-short-duration finding
  for art, `lintDocument` skips the linguistic rules for art, and the canvas
  wrap check goes through `SubtitleLintEngine.reportsCanvasWrap`, which is
  false for art. Ordinary captions are unchanged.

### Acceptance criteria

1. No bundled art raises a warning when shown long enough; a 0.1 s art raises
   only the duration warning.
2. An ordinary three-line caption with a bracket is still warned.
3. For each of the 26 arts the burned-in raster has the same left-to-right ink
   distribution as a plain CoreText drawing of its lines in D2Coding from one
   left edge.
4. That measure rejects an art whose rows lost their indentation.

### Evidence

Simulator `claude-ipad`, iOS 27.0, Debug, worktree
`/Volumes/TaptionScratch2/KAO1125A01/wt`, DerivedData on the request image
`/Volumes/KAO1125A01`, build lock held.

- `nofix` (`isTextArt` forced false by a probe line, since removed): the
  warning test failed for all 26 arts (78 issues).
- `fix2`: 52 total, 52 passed, 0 failed, 0 skipped (`fix2.xcresult`).
  `FeaturePhoneArtAllArtsTests` 4, `FeaturePhoneArtCueTests` 8,
  `FeaturePhoneArtD2CodingTests` 2, `KaomojiTextProtectionTests` 5,
  `SubtitleLintEngineTests` 12, `SubtitleTextHygienePolicyTests` 12,
  `SRTParserTests` 8, `HelpContentTests/appBundleLoadsEveryThirdPartyNotice()` 1.
- Shape measure, calibrated on `cal1`: intact arts differ from the reference
  by 0.02 to 0.12, the seven arts with indented rows by 0.25 to 0.73 once
  stripped. Tolerance 0.15, rejection above 0.22. Two arts were also compared
  by eye (burn-in beside reference): same shape.
- Runs that are not evidence, kept beside the report: `failed-enospc*` (the
  build volume filled during the build, twice, while the Mac's load was above
  150; the same script passed later with the load near 60; the cause was not
  pinned down), `dump1`/`dump2`/`cal1` (calibration of the new test: the first
  version compared an 8 px burn-in with a 40 pt reference and measured
  rasterization, not shape), `fix` (the first fix still let the length rule
  through for 10 arts).

### Remaining

- iPad: the ART1125A01 box in `ACTION_ITEMS.md` (burned-in export of all 26
  on a real export, speakers on, save and reopen, SRT warning and reimport,
  VoiceOver). The simulator raster test does not close it.
- Owner choices: imported monospaced fonts as candidates; an SRT warning on
  the other export paths.
- This change is in source after the 388 cut.
