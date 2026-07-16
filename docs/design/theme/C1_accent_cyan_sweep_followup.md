# C1 follow-up — hardcoded `Color.cyan` accent sweep — DONE (v01.02.96 / 328)

**Status: complete.** Kept as the record of what was decided and why, since the
reasoning is not recoverable from the diff.

The core C1 change made the accent themeable through the palette. ~125 sites
across 19 views still hard-coded `Color.cyan`, so they clashed under the
orange / green / yellow themes. All are now routed through `EditorChromePalette`.

## What the sweep actually found

**126 `Color.cyan` sites, and every one was a themeable accent** — CTA button,
selection fill, popup border, focus/active state. Not one was semantic, because
the genuinely informational cyan (zoom badge, recognized-voice text) had already
moved to the `infoAccent` family in v326. So the accent-vs-semantic triage this
document originally called for resolved to a single bucket.

**The palette's opacity tiers already matched the sites exactly** — `0.95` for
`accentPrimaryStrongFill`, `0.74` for `accentPrimaryBorder`. The tokens were
derived from these views before C1; the views simply never got rewired.

## Owner decision (confirmed before the sweep)

Route to **`accentPrimary`**, not `infoAccent`. This changes the default blue
theme: popup CTAs and selection boxes go cyan → periwinkle `#7AA2F7`.

That is intended, not a regression. The C1 swatch the owner approved
(`theme_swatches.png`, BLUE / 1 Periwinkle) already shows the Button in
`#7AA2F7`; the cyan sites were the debt that never converged onto it. Before the
sweep the app showed `#7AA2F7` timeline chrome *and* cyan popup CTAs — two
accents doing one job, which is what "지금은 회색+선택색 느낌" described.

Note this document previously recommended `accentPrimary` on the assumption it
was the only themeable accent; it predates the `infoAccent` family (v326). Both
now exist, and the split is: **control/selection → `accentPrimary`**,
**informational readout → `infoAccent`**.

## Mapping used

| Role | Token |
|---|---|
| CTA background / selection fill (0.95, 0.92) | `accentPrimaryStrongFill` |
| Popup border (0.74) | `accentPrimaryBorder` |
| Everything else (0.07–0.96, incl. dynamic ternaries) | `accentPrimary.opacity(<original>)` |
| Text/icon on an accent fill | `accentOnPrimary` |

Opacity values outside the token tiers were preserved exactly rather than
normalized — they are on-device tuning, not noise.

`accentOnPrimary` matters more than it looks: the sites hardcoded `Color.black`
on the cyan fill, which was fine only because cyan is light. Once the fill
follows the palette, white mode turns it dark teal and black text fails. The
canonical pattern pairs the two for exactly this reason.

## The four sites `Color.cyan` grep could not see

All were `#00C8FF` written as numeric literals, i.e. the `infoAccent` family
(v326 routed the identical literal), so they went to `infoAccentColor`:

- **Zoom badge percent** (`VideoTimelinePanels`) — v326 fixed the sibling zoom
  badge in the same file and missed this second instance.
- **Subtitle editor scrollbar thumb** (`SubtitleEditorPanelView`) — UIKit
  `UIColor`, pushed in from `updateUIView` so a theme switch repaints it.
- Trackpad default accent, layout-handle active state.

`SubtitleEditorPanelLayoutMetrics.scrollbarThumbHex` (step 3 of the old plan)
turned out to have **no consumer at all** — the thumb was painted from a separate
hardcoded `UIColor`. The dead constant and its pin were removed.

**Open for owner**: the scrollbar thumb landed on `infoAccentColor` (matching its
`#00C8FF` origin), so it stays cyan-ish under the blue theme while the panel's
buttons are now periwinkle. If that reads as inconsistent, it is a one-line move
to `accentPrimary`.

## Regression guard

`ios/TaptionTests/UX/EditorAccentCyanSweepSourceTests.swift` walks the app source
and fails on any returning `Color.cyan` or legacy `#00C8FF` numeric form.
