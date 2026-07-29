# Taption 01.06.34 (666)

- Release app version: `01.06.34`
- Document version: `01.06.34-ios`
- App build number: `666`

## What 665 measured, and what this build does about it

- **The subtitle lane ticks on the width it was just built for.** At every
  zoom change the lanes disagreed about where the same frame sits — by
  46,636 pt at one point, 438,921 at another — while agreeing exactly on
  the frame. Working the offsets back through the projection produced no
  garbage: each lane held a real zoom step, and it was always the subtitle
  lane holding the one the timeline had just left, for 23 to 317 ms. The
  projection caches adopt a new width within nine milliseconds of each
  other; the drift was below them, in the render clock, which the waveform
  canvas rewrites on every update and the subtitle canvas did not.
  Materializing now writes the geometry it materialized for before asking
  for its tick. Only geometry moves — the time anchor is untouched.
- **Drawables are counted back when the pool actually has them.** A drag at
  full zoom spent 14.31 ms of an 8.34 ms budget before reaching the display
  link, and the drawable stalls in the same records account for all of it.
  The back-pressure gate counted GPU completion, but a drawable returns on
  presentation — 0.5 ms versus 22 ms apart here — so it opened early and
  the next input tick blocked the main thread. Where the platform reports
  no presentation, the previous gate stands and the record says which one
  was armed.

  **This shipped inert and the device proved it.** The gate read its count
  before acquiring a drawable while the log recorded it after, so it
  compared two against a limit of three and refused nothing — not once, in
  either present mode. The correction (admitting against the pool's usable
  depth of two, not its size of three) is in the next build, along with an
  explicit condition for giving up on it: if the run after that still
  reports no refusals, revert rather than tune.
- **Recognition refuses before it looks like it started.** Handed something
  that is not media, it announced itself, showed twelve percent, installed
  a placeholder row and died half a second later on an AVFoundation error.
  Both entry points now check the resolved source first. Player assets pass
  — multi-clip and Photos tokens have no path to inspect — and so does an
  extension the system does not declare, so an unusual but valid container
  is not locked out.
- **No source invents a frame rate it never stated.** The rule is written
  in the waveform extractor: substituting a default rate silently
  misaligns 60 fps and NTSC sources. The duration quantizer obeyed it; the
  mapper reading the same seconds assumed 30. One waveform load then split
  in half — an exact duration, a grid 16.7 ms longer, a peak array resized
  with a synthetic tail, and every speech edge floored onto the invention
  (one measured edge moved 11.7 ms). With no resolvable rate there is now
  no grid.

## Diagnosis, not repair

- **A trim handle's drift is one reading, not three.** The `-5481.5`
  accessibility frame had sound coordinate maths, leaving one candidate:
  the hosted page holding a previous resident window while the layer holds
  the new one. A debug-only probe reports, from a single accessibility
  read, the resident page's identity and the offset it was built at, the
  live offset, the frame the accessibility server would report, and the
  drift they imply. Sampling those separately is what made this unreadable.
  The unit tests reproduce `-5481.5` exactly from a page 5,499 pt ahead of
  live. Rendering is unchanged; the hypothesis is still unconfirmed.
- **Two waveform gates joined the one diagnostics clock** and now carry the
  instant they started from, so an elapsed number can be placed in a
  session rather than taken on faith.

## Corrections

- **Full zoom did not get faster because of anything in this build.** The
  only app source change between the two builds was the drawable gate, and
  it never executed, so 14.31 ms to 0.92 ms has no owner here. What does
  predict the slow lane, across all fifteen lanes of three sessions with no
  exception, is decoder completion latency at 18 ms or more: the stall
  followed the decoder to whichever lane was slow, which on one build was
  full zoom and on the next was a fifty percent lane.
- **The scrub-commit warning gate cannot currently close, and 664's zero
  was never evidence.** The count came from the app's own log; the app does
  not intercept SwiftUI runtime warnings, and neither a console capture nor
  an xcresult exists for that lane. Two further reasons the zero proves
  nothing are recorded with it. The device protocol now requires a console
  capture, and a lane without one reports unmet rather than pass.
- **Content width was not the cost at full zoom.** Visible peaks *fall* as
  zoom rises (774 against 5,750), the frame-to-x cache rebuilt zero times
  during the drag, and rematerialization happens once per zoom change. The
  hypothesis is closed; presentation latency at 960,000 pt remains open.
- **The recognized SRT's shape is our packaging policy, not the engine's.**
  229 of 633 cues land exactly on 3.2 s and 580 of 632 boundaries have no
  gap because that is what the profile asks for, on either engine. Judging
  Apple against Whisper needs the same proxy and the same policy, compared
  on text.
- **The Apple lane's earlier failure was the harness, not the product.**
  The runner assigned whatever path it was given as the selected video, so
  a staged project document with no media beside it became the thing to
  recognize. Both engines already share one resolver, and it returned
  exactly what it was handed.

## Evidence status

- Focused tests with execution counts proven from xcresult and mutation
  checks on every behavioural change: 121 for the drawable gate, 111 for
  zoom geometry adoption, 102 for the frame-rate audit, 16 for the
  residency probe, 12 for the recognition preflight. Generic build
  verified on an isolated snapshot of this commit set.
- **Device gates: `handoff/pending-tests.md`**, still requests in
  `handoff/screenshot-requests.md`. The drawable gate is the one to
  measure first — and note it **only runs on hardware**, since the
  simulator reports no presentation callback, so nothing here is a
  performance claim.
- **Physical UI tests are blocked by a wedged device, not a setting.**
  Three builds timed out enabling automation mode at 60.135, 60.131 and
  60.122 seconds — one hardcoded timeout expiring cleanly, three times,
  with a fresh runner process each time. The same iPad on the same OS
  build established automation mode in under half a second that morning
  and ran tests for up to thirty-eight minutes, and DDI, pairing and
  versions all check out, so nothing is misconfigured. Until it clears,
  the thirteen basic interactions, the white-mode stills, the four
  repeated cuts, the keyboard boundary drag and every pinch burst execute
  zero times, and the low-zoom fix stands confirmed at 50 % only.
- One open question from an owner decision: whether a project opened
  without its media should clear the previously selected video. Leaving it
  lets Auto Caption transcribe the last project's video; clearing it may
  break the path where media reattaches after open.
