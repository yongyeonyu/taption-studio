# Taption 01.06.32 (664)

- Release app version: `01.06.32`
- Document version: `01.06.32-ios`
- App build number: `664`

## Owner-reported defects, fixed

- **Cutting a clip no longer undoes itself.** Every cut lands at the
  playhead, and the seam's delete control mounted a clone at exactly that
  X with the playhead's own touch shape carved open for it — the next grab
  was swallowed whole and fired the join on lift, un-cutting four times in
  a row on the owner's device. The control now cancels on 10 pt of travel
  and a fresh seam stays disarmed for 0.75 s; joins record which gesture
  fired them and how long after the cut.
- **Boundary drags keep one coordinate space.** A subtitle end jumped to
  frame 143 from the 47,000s because the gesture flipped from content to
  viewport coordinates mid-drag after a keyboard-driven relayout
  (93,795 pt to 369 pt in 298 ms). Samples outside the visible window are
  rejected and a release outside the previewed range falls back to the
  last valid frame. Projects saved with damage from this get a repair
  offer (below).
- **Overlapping arrows at the boundary.** Pixel analysis of the owner's
  screenshot found three causes in one: the pinch-only retained vector
  scene kept presenting outside its ownership window and painted a second
  copy of every block and arrow, that copy sat 23 pt (eight frames) right
  of truth from a stale clock anchor, and its per-input pixel-snapped
  writes fought the continuous container translation — the drag wobble.
  Presentation now stops outside pinch/settle, swapped atomically with the
  SwiftUI page. Arrows also hide per side when a neighbor's facing arrow
  is closer than the shared clearance.
- **0.1-second subtitles are adjustable again.** A selected segment always
  shows its arrows; when the block is too narrow they mirror outside each
  boundary with priority over the neighbor's. Drag clamps give already
  sub-0.1s segments a one-frame floor.
- **Low zoom stops drawing hundreds of blocks.** Below a threshold derived
  from measured node cost, the track paints a density strip — darker where
  subtitles crowd — keeping the selected subtitle drawn individually.
  This is the named owner of the post-recognition playback stall
  (p95 94 ms against a 50 ms gate). `AISS_SUBTITLE_DENSITY_STRIP=0`
  restores per-block drawing.
- **Repeated identical subtitles merge.** The duplicate counter never saw
  them because it requires time overlap, and the gap-merge rule
  structurally rejected identical pairs. A text-identity rule now runs on
  the raw cues before splitting.

## Owner decisions landed

- **Translation is open.** The subtitle-learning surface — translation
  stage, bilingual track, export wiring, tests — had been complete behind
  one release-state flag. It ships now, with Korean strings for its entry
  points.
- **Damaged subtitles are detected on open, never fixed silently.**
  Opening a project scans for the shapes the coordinate flip produced and
  offers one undoable repair; declining is remembered for the session and
  unresolvable cases are listed for manual review. Deliberately short
  subtitles, including the new one-frame floor, are never flagged.
- **Highlight follows the playing row** (the editor UI is otherwise frozen
  at 663 per owner instruction; the B-3 unification work was reverted).
- **Geometry is recomputed in full every pass**, written differentially:
  1,000 cues project in roughly 100 microseconds of the 4.166 ms budget,
  and a low-zoom pass now touches no subtitle objects at all.

## Verification reach

- **Basic interaction suite.** Thirteen everyday actions the owner listed
  — subtitle resize, diamond handles, split and cover, magnet snapping,
  clip cut and rejoin, two-finger zoom, fast and slow trackpad drags,
  rapid left-right sync drags, drags at three zoom stages, and every main
  transport button — each followed by the same three checks: the editor
  highlights the playhead's subtitle, the time/frame readout matches, and
  a bracketed timestamp pair lets the host join the lane-sync records.
- **Playback and seek lanes (contracts 3–4).** Boundary crossings are
  scored across a ±2-tick window from a two-frame history (4 Hz sampling
  could miss the one tick that matters), and every seek emits a settle
  record separating lane settle from decoder settle. The video lane's
  silent playback exclusion became a named reason.
- **Apple recognition lane.** Automated recognition only ever ran Whisper,
  leaving half the feature unverified. A symmetric lane runs the shipping
  Apple path, copies its SRT and reports whether per-cue confidence
  arrives at all. The iCloud log-export gate is retired — direct container
  collection replaced it.
- **Static-rebuild ledger covers every surface** with honest states
  (measured / evaluated-zero / pending / not-applicable); two 659-era
  "n/a" verdicts were wrong and are now wired. Found, not yet fixed:
  ruler and waveform rebuild their retained pages once per committed zoom
  step.
- **Timeline cache splices single-row text edits** instead of rebuilding
  the tail and discarding the result: 3.58 ms → 0.15 ms at 1,000 cues,
  bit-identical, with every invalidation stamping a reason.
- Diagnostics timing is one monotonic clock; `seconds(from:)` misuse was
  audited across 48 call sites with one real defect fixed.

## Evidence status

- Focused tests per track, all passing: arrows 284, cut/coordinate 85,
  flat geometry + regression 129, damage/translation/density 37, playback
  and seek lanes 17 + 20, ledger coverage 40, cache splice 36, editor
  residue 129, diagnostics 12, analyzer 76. Mutation checks accompany
  every behavioral change. Generic build and build-for-testing verified on
  an isolated snapshot of this commit set.
- **Device gates: see `handoff/pending-tests.md`** — 25 rows carrying the
  per-commit verification method, plus carried items. Highest value first:
  the owner-reported defects above (cut survival, boundary drag, arrow
  overlap, 0.1s subtitles, density strip), then the post-recognition
  heartbeat re-measurement, then the new lanes' first runs (white mode,
  markers, Apple recognition, basic interaction suite).
- Not verified here: everything device-side. Simulator and build results
  are not touch evidence, and no performance number in this note was
  measured on hardware.
