# Taption 01.06.35 (667)

- Release app version: `01.06.35`
- Document version: `01.06.35-ios`
- App build number: `667`

Owner-reported defects from the 666 device session, plus the interface
work the owner specified while using it.

## Defects the owner hit on the device

**Waveforms re-extracted on every open.** The disk cache silently dropped
any result above 96,000 peaks and returned nil, so a source longer than
about seventeen minutes could never be cached. The owner's source is
162,487 peaks, which is why the log kept saying `cache_hit false` on the
third open of the same file.

**The clip lane trailed the other lanes while dragging.** Ruler and
subtitles moved together and the clip lane followed late, which is the
visible form of a contract 1 break.

**Everything froze after a cut.** The cut-boundary delete guard cancelled
the merge on travel but never released the touch, and `UIControl` keeps a
touch it has accepted until the gesture ends. Every drag starting inside
the 26pt ✕ died there. The owner's log shows 20 swallowed touches against
5 drags across 47 seconds. The ✕ now takes no touches at all and the clip
rail splits tap from drag.

## Interface work the owner specified

- Edit mode becomes viewing: the left subtitle editor panel is replaced by
  a three-line read-only overlay above the touch widget, lane heights match
  normal mode, and the video sizes to those.
- Subtitle block text is top-aligned at every zoom level; the two competing
  layouts are down to one.
- Light themes share one surface family — the Canvas chip no longer sits
  black on a light rail — and low-blue plus warm-white palettes are added
  for eye strain.
- Home recent-project rows show a thumbnail of where editing stopped, the
  last save time and the save location. The clock glyph, folder line,
  temporary-save line and chevron are gone.
- S4 reaches parity with the first three speakers in badge cycling and
  style customisation.
- Warning popups sit above the highlighted span, right-aligned, and say
  what tripped them. Marker previews dismiss as the drag passes.
- Auto-caption models are one pooled list; selection order names STT1 and
  STT2, and the comparison entry stays.
- Widget positions move onto the widgets: hold the play button for a
  second, dotted hairlines show the landing spots, swipe and it snaps.
  Three settings rows go with it.
- Shortcuts come from one catalog that feeds both the help screen and the
  Command overlay. None of the 28 carried a discoverability title before,
  so holding Command showed nothing.
- Question-mark affordances on the trackpad and ruler, the trackpad one
  mirroring the special-button side.

## Localization

149 Korean values were absent across settings, subtitles and help. Six
help summaries had Korean sitting in their English field, which
`HelpContent` reads, so English readers were getting Korean.

## Not verified

No device run yet. The three defect fixes above are pinned by focused
tests with mutation checks, but the touch behaviour they describe has only
been reproduced from the owner's log, not re-driven on hardware.
Physical XCUI remains unavailable in this session.
