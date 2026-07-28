# Taption 01.06.27 (659)

- Release app version: `01.06.27`
- Document version: `01.06.27-ios`
- App build number: `659`

## Edit-mode subtitle editor revamp (owner-specified)

- Time tags show only the start time in edit mode, regardless of the display
  setting; normal mode is untouched and pinned by parity tests. Note this
  reverses an older behaviour where edit mode hid the time column entirely.
- The highlighted subtitle presents its full untruncated line as an in-place
  overlay on its own row — same fonts, insets and background, so short
  subtitles are pixel-identical and only overflowing text grows downward. The
  overlay follows the playhead automatically, never captures touches, and
  yields whenever that row is actively being text-edited.
- Recognition source labels ("Apple STT" and friends) sit in a fixed
  right-aligned 68 pt column on every row, with the warning triangle
  immediately leading them — one contract for the scrub surface, the shipping
  list and the overlay. The subtitle text lane budget was 104 pt and never
  accounted for the label, which is why lines wrapped wider than they rendered
  and truncated everywhere; the honest budget (200 pt) is what makes subtitle
  text visibly wider. Long subtitles may now wrap to taller rows.
- Markers on the highlighted subtitle show a popup pinned 1 pt off the
  editor's outer edge at the row's height, styled after the playhead subtitle
  preview: `* Chapter :` / `* Memo :` on two lines even when empty, stacking
  downward for multiple markers (capped at four). `TimelineMarker` already
  carries separate `chapterTitle` and memo fields.
- The subtitle filename adopts the video filename's typography via a shared
  token and sits flush above the first row; the "subtitles: N" counter grows
  from 9 pt to 11 pt.

## Keyboard: hide is immediate and cursor keys work

- The explicit hide path was already synchronous; the classification gate in
  front of it wasn't. A stale focus shield now retires synchronously at the
  exact spot the field sequence orphans it, and hide classification uses its
  own 0.4-second clock (matching the two sibling shields that answer the same
  question) while every other consumer keeps the 2-second clock. Live shields
  survive: a pending transfer or active navigation source blocks the retire.
- `explicit_hide_request_to_resign_ms` measures the press-to-resign gap on
  device; the target is zero.
- The special widget's ←/→ one-step cursor keys had two independent defects:
  they fired on touch-up, which gesture contention can swallow without a
  trace, and the moved selection was never published, so the next view update
  reverted it. They now fire on touch-down like their siblings and publish
  through the standard sync path, with diagnostics that distinguish hit-target
  loss from registration absence from reversion.
- Caret-on-highlight is diagnosed but deliberately not fixed here: the
  navigation-time target sync suppresses text transfer by design, and only the
  scrub-commit path requests the caret. Field logs prove the request applies
  whenever made (4/4) — the request simply never fires on non-scrub paths.
  The fix needs caller discrimination and lands separately.

## Timeline: fixed-space status text, glow, and lane forensics

- "Loading waveform…" (and the empty/fallback messages) moved to the direct
  foreground, sibling to the retained transform, so pinch can no longer
  stretch the glyphs; the grid beneath still scales as timeline content. One
  message was also missing localization and now resolves through the catalog.
- The red destination guides regain a soft glow (radius 1.5 at 0.55 opacity)
  around the 1 pt pixel-aligned core, owner-confirmed, shared by the subtitle
  and clip guides through one constant set.
- The drag-lane verifier gains forensics for the on-device 136-frame span:
  per-lane record counts and ages, evaluation latency, and mounted-versus-
  absent lane reporting. Simple sampling skew is ruled out — the following
  lanes sat frozen at one frame for 0.78 s while the subtitle lane advanced —
  and the next device log decides between a stalled render clock and a frozen
  fallback time. The missing third lane in light drags was the clip overlay,
  which only mounts when clips exist; that is data-dependence, not a defect.
- The video preview joins the drag-sync comparison as a fourth lane, honestly
  named: it reports the seek-request frame (`…_requested_frame`), because
  AVFoundation exposes no displayed-frame readback. Playback gains its own
  tolerant arm with a separate mismatch counter.
- The static-rebuild ledger now covers ruler, waveform and clip strip;
  video preview, subtitle editor and chrome are reported `n/a` with reasons
  (no rasterized static component, separately instrumented, or no timeline
  transform participation).
- The subtitle-resize ghost the owner reported is not fixed yet: five
  candidate causes were eliminated with code evidence and two remain; the
  distinguishing measurement is defined rather than guessing at a shipping
  surface.

## Cleanup (behaviour-neutral)

- Compiler warnings drop from 131 to 124 instances (42 → 36 sites) with zero
  new ones; 100 lines of proven-dead code removed across nine sites. The
  project's own TODO/FIXME count is zero. A fifteen-item refactoring map,
  seventeen dead `AISS_*` flags and identity-function constants are catalogued
  for later passes.

## Evidence status

- Focused tests per track: 125/125 (editor), 228/228 (keyboard), 189/189
  (timeline), 239/239 (cleanup). Generic build succeeded per track and on the
  isolated snapshot of this commit set.
- Device gates, in priority order:
  1. Keyboard: hide on first press (`explicit_hide_request_to_resign_ms` ≈ 0),
     ←/→ cursor keys move the caret (`special_cursor_move_applied`).
  2. Drag lanes: `lane_record_counts` decides the 136-frame span between a
     stalled clock (counts frozen) and a frozen fallback time (counts advance);
     `lane_count` reaches 4 when clips exist and a seek occurs.
  3. Editor visuals: start-only time tags, full-line overlay, right-aligned
     label column and taller wrapped rows, marker popup placement above the
     video widget (zIndex raise), filename position.
  4. Zoom: the loading/status text stays fixed size while the grid scales;
     guide glow visibility.
  5. Subtitle-resize ghost: during a boundary drag, correlate
     `subtitle_static_render_surface_rebuilt` reasons with vector node counts
     to name the surface holding stale bounds.
- The project-list margin fix and the white-mode contrast work are held for
  the next build — their files were mid-edit by the contrast track when this
  set was cut.
