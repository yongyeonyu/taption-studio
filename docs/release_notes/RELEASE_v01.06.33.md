# Taption 01.06.33 (665)

- Release app version: `01.06.33`
- Document version: `01.06.33-ios`
- App build number: `665`

## The 664 regression, fixed

- **Subtitle blocks are back at low zoom.** On 664 the track showed the
  selected subtitle alone on an empty row. Two surfaces can paint
  subtitle blocks, and both had stood down. The SwiftUI page's fill and
  text layers were gated on whether the retained vector scene *existed* —
  safe only while that scene painted on every input, which the device
  logs confirm it did at 648, 534 and 490 nodes per frame. Narrowing the
  scene to its pinch window was correct on its own; composed, the two
  changes left nobody painting outside pinch, and node counts fell to
  seven with no geometry records at all. The selected block survived
  because its border and arrows come from a per-block view.

  Both surfaces now read one predicate, so "the scene presents" and "the
  page is hidden" cannot drift apart again. Exactly one owner in all four
  states: never two, never none.

## Owner-reported behaviour

- **The timeline follows a jump again.** Pressing the boundary transport
  moved the video and left the lanes behind — 664 jumped to frame 457 and
  261 while every retained lane sat at 389 for up to a second, and
  reopening a project held them at frame 0 while the video already showed
  the restored position. While paused, the retained clock has exactly one
  time source, and the discrete-seek path never wrote to it. It does now,
  once per seek; drag ticks and the scrub release are excluded because
  they already publish that frame.
- **The lasso selects more than a pair.** The count and a range control
  live in the selection popup, where the finger already is: the anchor
  stays put and only the moving end travels, so one control extends,
  shrinks and flips past the anchor the way shift-arrow does in text. The
  long-press drag that seeds it is unchanged.
- **Chapters can be navigated, not just copied.** The chapter menu became
  a two-action submenu, and the list is its own panel so the timeline can
  be watched following each tap. Taps reuse the existing exact-frame
  marker jump.
- **Recognized subtitles keep their engine label.** The editor's engine
  column was empty for every recognized row on both Apple and Whisper:
  promoting an auto-caption result rebuilt the rows from a domain with no
  field to carry the label. It now survives retiming, coalescing, text
  edits and reopening the project.
- **Speaker separation reaches four voices.** Raising the cap was not
  enough — a second hardcoded three sat inside the clustering, so
  whatever a caller asked for was cut to three anyway. Four is where the
  measurements land: a one-person narration invents no second speaker at
  any cap, the first time one person split across two IDs was at eight,
  and four repaired a two-person conversation that three had collapsed
  into one. It is also free on screen, since the slot colours, their
  white-mode variants and the badge picker already carry four.

## Verification the 664 run showed we did not have

- **Launch flags actually reach the device.** 664's opt-in A/B compared
  two arms that were both off: the payload was built from a hand-kept
  list of variable names and dropped anything missing from it. Forwarding
  is now a prefix rule, and every lane records what it asked for against
  what the app resolved — a mismatch fails the run, so numbers from an
  arm that silently ran with the flag off cannot be reported as a result.
- **A recognition lane refuses to score an empty timeline.** 664 picked a
  near-silent synthetic fixture, got four garbled cues, and still
  reported a passing playback heartbeat measured over no subtitles.
  Fallback candidates are ranked with real speech first, and a heartbeat
  with nothing to measure records that instead of passing.
- **A translation mismatch names its lane.** Five of 664's drag-sync
  failures had every lane agreeing on the frame and failed on a 46,636 pt
  translation span, with nothing saying which lane held the outlier.
- **The density strip says whether it ran at all.** Both arms of 664's
  A/B recorded zero strip rows, which could have meant "never activated"
  or "the surface never ran" — it was the second. A row is now written
  even when the vector scene was called without owning the lane.
- **The rebuild ledger prints why, not just how often.** 664's headline
  number — the video preview rebuilding 155 times in twenty seconds —
  looked like waste and is not: the same session crossed ~157 subtitle
  boundaries and that surface bakes one bitmap per cue by design.

## Corrections to what 664 claimed

- **Scrub previews were wrongly blamed for the 100 ms decoder gate.** The
  same device records show preview seeks completing in 2.6–14.9 ms; the
  177–203 ms belongs to the release seek alone, from a single call site.
  Relaxing preview tolerance would have saved nothing and would have
  broken a contract where the instrumentation cannot see it.
- **The density strip was named as the owner of the post-recognition
  playback stall. That claim is withdrawn.** 664 never measured the
  heartbeat at all — the recognition arm failed before it — and the
  fit-zoom drag records show no per-frame cost for the 643 blocks:
  zero body evaluations, zero main-thread hops, zero full rebuilds. The
  strip may still be worth having; it is not the named cause of anything
  until a run measures the heartbeat.

## Evidence status

- Focused tests per track with execution counts proven from xcresult, and
  mutation checks on every behavioural change: 154 lane-owner regression
  tests, 59 speaker tests, 41 ledger tests, 90 render-spine tests, 38
  selection tests, 84 analyzer tests. Generic build verified on an
  isolated snapshot of this commit set.
- **Device gates: see `handoff/pending-tests.md`**, and the still requests
  in `handoff/screenshot-requests.md`. Highest value first: the low-zoom
  blank-lane fix (stills before, during and after a pinch), the transport
  jump settling every lane, the engine label surviving a reopen, and the
  lasso range stepper.
- **Blocked on the iPad's UI Automation switch.** 664 and now 665 both
  failed with "Timed out while enabling automation mode", so the thirteen
  basic interactions, the white-mode stills, the four repeated cuts and
  the keyboard boundary drag executed zero times. Settings > Developer >
  Enable UI Automation is the device-side toggle; the host cannot set it,
  and it can reset across OS updates. The preflight log that reads like a
  contradiction — "does not require user authentication" — describes the
  Mac, not the iPad: `automationmodetool` is a macOS binary and the file
  is named `host-automation-mode.log`. Device lock state and developer
  mode were already correct.
- Not verified here: everything device-side. No performance number in
  this note was measured on hardware.
