# Taption 01.05.81 (613)

- Release app version: `01.05.81`
- Document version: `01.05.81-ios`
- App build number: `613`

## Timeline latency measurement isolation

- Replaces the physical drag probe's one-millisecond polling loop with a
  display-callback continuation so the benchmark no longer competes with the
  main run loop it measures.
- Judges the interaction budget from each input-to-next-presentation sample.
  Raw CADisplayLink interval stalls remain a separate diagnostic and cannot
  charge an idle interval that began before the gesture input arrived.
- Separates the synchronous exact timeline/frame commit from the later
  AVPlayer long-GOP decoder settle time. Both remain reported, and decoder
  latency is never presented as retained timeline latency.
- Corrects fit-view clip coverage at the end-exclusive project boundary, where
  the final duration coordinate legitimately has no containing clip.
- Documents the fixed-center owner boundary on the touch-widget playhead path:
  every lane moves from one exact frame while the complete playhead stays at
  the shared center X.
- Removes a per-visible-row whole-document subtitle sort/renumber from the
  segment handle render path; move eligibility is now an O(1) row-local check.
- Restores upright, non-mirrored subtitle pixels in the video-player widget.
- Keeps `<<` / `>>` inside subtitle edit mode by distinguishing UIKit's
  row-replacement resign from an actual user keyboard-dismiss request.
- Restores every clip boundary and selected-clip outline at high zoom by
  retaining one shared bounded four-viewport GPU page for the ruler, waveform
  and clip-border surfaces instead of allocating a full-timeline surface.
- Keeps that GPU page resident across a full viewport drag, and prevents
  subtitle focus from clearing the containing clip's selected outline.
- Bounds the retained timeline parent to the same four-screen resident page
  and moves it with one direct, clipped UIKit layer transform instead of a
  94k–960k-point scroll document.
- Pre-materializes the bounded ruler, waveform and clip-box artwork as
  independent GPU surfaces while keeping marker, selection and trim controls
  interactive above them. Default and selected clip borders remain visible
  during every drag and playback frame.
- Makes live subtitle-editor, clip, subtitle block/text and containing-frame
  highlight updates an explicit non-negotiable drag contract.
- Keeps the physical drag measurement outside the harness-only full-editor
  rebuild caused by teleporting to a new lane start. Instruments confirmed the
  retained timeline had already settled while that synthetic SwiftUI cleanup
  was still running; real continuous drag frames remain immediate.
