# Taption 00.00.34 (35)

- Release app version: `00.00.34`
- Document version: `00.00.34-ios`
- App build number: `35`
- Engine contract: `01.03.00`

This candidate answers the owner's build-34 field report: nineteen fixes
and features across the editor, timeline, themes, speech models and
diagnostics, plus three decisive instrumentation channels. Source FPS,
frame boundaries, subtitle timing, project data and export output remain
unchanged.

## Fixed

- Whole-move gray second line: the live-move suppression set now enters
  the retained page's materialization identity, so the page re-hosts at
  move begin/end and the existing suppression finally engages — the
  stale opaque tile that painted the gray line measures 0 px during a
  move (was 7,040 px), proven by negative control.
- Segment border thickness: outline stroke inset was hardcoded for 1 pt;
  emphasized 2 pt borders painted asymmetrically. One shared metric now
  drives all five outline owners with edit/normal parity pinned.
- Video-stage drags scrolling the subtitle editor: the drag-ownership
  manager bound to a single stage view while two panel instances coexist
  across layout transitions; a live-stage registry with per-touch claims
  replaces it, with a claim diagnostic for device proof.
- Waveform vanishing/reshaping during drags: mid-gesture page
  re-placement (567 ms measured blank) is eliminated two ways —
  direction sample-and-hold during interaction, and capacity hold that
  defers grant increases to idle while keeping shedding immediate.
- Silence-row "+" not creating a subtitle: the visible glyph was painted
  by the touch-transparent presentation surface 22 pt away from the real
  button; both surfaces now share the warning-icon slot rectangle.
- Editor scrollbar groove was hardcoded black; it now follows the theme
  palette in every theme.
- Timeline ruler kept the old theme until a drag: the retained ruler
  page's render identity was palette-blind; theme changes now
  re-materialize it immediately in both orientations.
- Whisper medium download failing forever: a failed attempt purged its
  own resume state, so 1.5 GB restarted from zero each retry; resume
  state now survives failures, a free-space preflight runs before
  starting, and failure messages name the actual cause.
- Speaker popup: title row removed with height reclaimed, hit targets
  widened on the badge and option rows, and presentation is unanimated
  so the card lands on the next display frame.
- Governor interaction toggling: 92 critical-state round-trips per
  minute collapse to a handful via a 1-second exit hold derived from the
  measured gap distribution; entry stays immediate.

## Added

- Subtitle split dialog: trackpad drags now move the split handle
  (16 pt per character, clamped, same canonical mutation path), and the
  primary button reads 확인 — its label was a localization source
  collision, not a preset.
- Stage-1 public bug collection: a Report a Problem row shares the
  existing diagnostics package offline via the share sheet, MetricKit
  crash/hang summaries ride every future log package, and release-channel
  logs mask subtitle text, file names and project names (internal builds
  keep exact values; the iCloud upload path is untouched).
- Help overhaul: eight stale slides corrected, two features documented,
  and the touch-widget topic rewritten into a ten-slide gesture
  reference that matches the shipped policies, in both languages.
- Warm-white gradation: the six light themes now step monotonically from
  near-pure paper to warm cream in picker order, holding every contrast
  bar.
- Decisive instrumentation for the next device log: pan-begin wall/CPU
  split fields settle the portrait stutter verdict, waveform_surface_state
  proves waveform visibility/placement, video_stage_drag_claimed proves
  drag ownership, and line_paint fields prove replacement text color.

## Evidence status

- Static version, diff, Swift parse and localization validation:
  required for this candidate.
- Combined battery with fresh xcresults on top of per-track batteries
  (253/253, 215/215, 190/190, 171/171, 214/214, 194/194, 97/97, 358
  help/localization, 248/248, 200/200, 72/72, 136/136): required for
  this candidate.
- Serialized signed archive and TestFlight upload with delivery state:
  required for this candidate.
- Physical observation remains unproved: every fix above awaits the
  owner's device pass, and the portrait-stutter verdict requires one
  log upload from a session with trackpad drags in portrait editing.
