# Frame-grid write-back leaks — patch (implemented in source)

## Status: IMPLEMENTED in source — pending Dex build + device proof

The patches below are now applied to `main` (authored in an analysis-only
environment, so **build-unverified**; Dex build-gates and device-verifies before
landing in a release). Commits:

- `7c3393e61` — patch #3: additive `SubtitleSegment.updatingTiming(startFrame:endFrame:fps:)`
- `4e667d174` — patches #1 + #2: `addSubtitleRow` + manual timing editor snap to frame grid
- `edc2360bd` — patch #4: ripple in the frame domain on timeline-range delete **and** selected-clip gap close (two subtitle sites; waveform VAD ranges left in seconds)
- `cbc2af45d` — acceptance tests (`SubtitleSegmentFrameGridTests`, auto-included via the TaptionTests synchronized group)

Dex to-do: generic iOS + Release build, run `SubtitleSegmentFrameGridTests` and
the VM-level checks below on the connected iPad, confirm no regression in
add-row / manual-timing / ripple-delete / gap-close flows and 120 Hz preserved.

---

Original draft context (for reference). This began as a **device-free draft**:
the author has an analysis-only environment (no Xcode). The design was validated
against real APIs and then applied to source per the owner's direction that KPD
edits source directly and Dex finalizes.

Goal (unchanged from the finding): keep seconds-canonical storage
(`SubtitleSegment.start/end: TimeInterval`) but stop four gen/edit paths from
persisting off-grid seconds. Every gen/edit write must land on the frame grid
(`start/end == time(for: frame)` for some frame at the clip fps) with a `>= 1
frame` minimum duration, and repeated edits must not drift.

## Verified facts this draft is built on

- Canonical fps source inside `ContentViewModel` edit extensions:
  `canvasVideoState.normalizedFPS` — proven in shipped code
  (`ContentViewModel+SilenceSegmentEdit.swift:30`,
  `ContentViewModel.canvasVideoState: VideoPresentationState` at
  `ContentViewModel.swift:1311`, `VideoPresentationState.normalizedFPS: Double`
  at `VideoPresentationState.swift:478`). No new parameter threading needed.
- `FrameClockSync` (`ios/Taption/UX/Release/FrameClockSync.swift`) public API:
  `frame(for:fps:mode:) -> Int` (`mode` default `.nearest`),
  `time(for:fps:) -> TimeInterval`, `snappedTime(_:fps:)`,
  `normalizeFPS(_:) -> Double` (clamps to `[1, 240]`, defaults `30`),
  `defaultFPS = 30.0`. `time(for:fps:)` is exactly `Double(max(frame,0)) /
  normalizeFPS(fps)`.
- `SubtitleSegment` (`ios/Taption/Core/Common/Models/SubtitleSegment.swift`)
  has no floor-free timing setter. `updatingTiming(start:end:)` (~160) is the
  only timing seam and it imposes a **seconds** minimum
  `max(normalizedStart + 0.1, newEnd)`. At 24/30/60 fps one frame is
  0.0417 / 0.0333 / 0.0167 s, all `< 0.1 s`, so this floor **overrides** a valid
  frame-snapped short end and pushes it off-grid. Any caller-side snapping is
  therefore ineffective until this seam stops forcing a seconds floor —
  hence patch #3 (a new frame-native overload) is the shared enabler for #2
  and #4.

## Patch order

Apply #3 first (it is additive and unblocks #2/#4), then #1, #2, #4.

---

## Patch #3 (foundation) — add a frame-native timing overload to `SubtitleSegment`

Additive: a **new** method next to the existing `updatingTiming(start:end:)` in
`ios/Taption/Core/Common/Models/SubtitleSegment.swift`. The existing
seconds overload is **left untouched** (still the backstop for seconds-domain
callers), so no existing call site changes and the build cannot break from a
signature change. Uses pure arithmetic mirroring
`FrameClockSync.time(for:fps:)`, so no `FrameClockSync` import is added to the
`Core/Common/Models` layer.

```swift
/// Frame-native retiming: snaps both edges onto the clip frame grid and
/// guarantees a >= 1 frame duration. Preferred by interactive edit paths so
/// stored seconds always satisfy `start/end == Double(frame) / fps`.
func updatingTiming(startFrame: Int, endFrame: Int, fps: Double) -> SubtitleSegment {
    let safeFPS: Double = (fps.isFinite && fps > 0) ? min(max(fps, 1), 240) : 30
    let clampedStartFrame = max(0, startFrame)
    let clampedEndFrame = max(clampedStartFrame + 1, endFrame) // >= 1 frame min duration
    return SubtitleSegment(
        id: id,
        index: index,
        start: Double(clampedStartFrame) / safeFPS,
        end: Double(clampedEndFrame) / safeFPS,
        text: text,
        speaker: speaker,
        speakerLineAssignments: speakerLineAssignments,
        isGap: isGap,
        source: source
    )
}
```

Note: `safeFPS` intentionally mirrors `FrameClockSync.normalizeFPS`. If Dex
prefers a single source of truth and the layering permits `Core/Common/Models`
to see `FrameClockSync`, replace the two `Double(...) / safeFPS` lines with
`FrameClockSync.time(for: clampedStartFrame, fps: fps)` /
`... clampedEndFrame ...` and drop `safeFPS`. Callers below assume the pure
version and work either way.

---

## Patch #1 — `addSubtitleRow()` (`ContentViewModel+SubtitleSegmentEdit.swift` ≈133)

New-row timing is fabricated in raw seconds (`last.end + 0.1`, `+ 1.0`) with no
frame round-trip. Build it on the frame grid instead, preserving the same intent
(0.1 s gap after the previous row, 1.0 s default length). Only the
`start`/`end` computation changes; the `SubtitleSegment(index:start:end:text:source:)`
construction and everything after are unchanged.

Before:

```swift
let start = (subtitles.last?.end ?? 0) + (subtitles.isEmpty ? 0 : 0.1)
let end = max(start + 1.0, start + 0.1)
```

After:

```swift
let fps = canvasVideoState.normalizedFPS
let prevEndFrame = subtitles.last.map {
    FrameClockSync.frame(for: $0.end, fps: fps, mode: .nearest)
} ?? 0
let gapFrames = subtitles.isEmpty
    ? 0
    : max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .nearest))
let defaultLengthFrames = max(1, FrameClockSync.frame(for: 1.0, fps: fps, mode: .nearest))
let startFrame = prevEndFrame + gapFrames
let endFrame = startFrame + defaultLengthFrames
let start = FrameClockSync.time(for: startFrame, fps: fps)
let end = FrameClockSync.time(for: endFrame, fps: fps)
```

---

## Patch #2 — manual numeric time editor (`ContentViewModel+SubtitleSegmentEdit.swift` ≈113)

`updateSubtitleTiming(...)` parses the text fields into raw seconds on a
centisecond grid (`SubtitleTimeEditing.parse`, ≈69) and commits them straight
through the seconds `updatingTiming`. Snap each parsed edge to the frame grid
and commit via the new frame overload (patch #3), which also enforces the
`>= 1 frame` minimum.

Before:

```swift
guard let index = subtitleIndex(for: segmentID) else { return }
let currentSubtitle = subtitles[index]
let updated = currentSubtitle.updatingTiming(start: newStart, end: newEnd)
guard updated != currentSubtitle else { return }
```

After:

```swift
guard let index = subtitleIndex(for: segmentID) else { return }
let currentSubtitle = subtitles[index]
let fps = canvasVideoState.normalizedFPS
let startFrame = FrameClockSync.frame(for: newStart, fps: fps, mode: .nearest)
let endFrame = FrameClockSync.frame(for: newEnd, fps: fps, mode: .nearest)
let updated = currentSubtitle.updatingTiming(startFrame: startFrame, endFrame: endFrame, fps: fps)
guard updated != currentSubtitle else { return }
```

The `isGap` branch above (≈82) inserts a new gap segment from raw `newStart`/
`newEnd`. If gaps are expected on-grid too, snap there the same way; the finding
scopes the four real-subtitle paths, so this is optional and can be deferred.

---

## Patch #4 — ripple / gap-close (`ContentViewModel+NLEMulticlip.swift`)

Two subtitle shift sites, both fixed identically: `recalculatedSubtitlesAfterDeletingTimelineRange`
(timeline-range delete) and `recalculatedSubtitlesAfterClosingSelectedClipGap`
(selected-clip gap close). The waveform VAD speech-range shifts in the sibling
`recalculatedSpeechRanges…` functions are **left in seconds** (legitimate time
boundaries). Pattern shown once below; apply to both.

The surviving-subtitle shift subtracts `removedDuration` in raw seconds, which
preserves any sub-frame offset the source had and accumulates across repeated
deletes. Do the shift in the frame domain: convert `removedDuration` to whole
frames once, shift each surviving segment by that frame count, and write back
through the frame overload.

Add, once, near the top of the function (after the
`guard deletingEndTime > deletingStartTime` guard):

```swift
let fps = canvasVideoState.normalizedFPS
let removedFrames = FrameClockSync.frame(for: removedDuration, fps: fps, mode: .nearest)
```

Then replace the surviving-segment shift branch:

Before:

```swift
} else if segment.start >= deletingEndTime {
    updated.append(
        segment.updatingTiming(
            start: segment.start - removedDuration,
            end: segment.end - removedDuration
        )
    )
    shiftedSubtitleCount += 1
}
```

After:

```swift
} else if segment.start >= deletingEndTime {
    let startFrame = max(0, FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) - removedFrames)
    let endFrame = max(startFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) - removedFrames)
    updated.append(segment.updatingTiming(startFrame: startFrame, endFrame: endFrame, fps: fps))
    shiftedSubtitleCount += 1
}
```

Optional hardening (per the finding): the classification comparisons
(`segment.end <= deletingStartTime`, `segment.start >= deletingEndTime`) still
compare in seconds. They only *route* segments; they do not write stored timing,
so they cause no drift. Converting them to frame comparisons
(`FrameClockSync.frame(for: segment.start, ...) >= FrameClockSync.frame(for:
deletingEndTime, ...)`) is a consistency nicety, not required for the acceptance
criteria.

## Do not touch (legitimate seconds/time boundaries)

`SubtitleSegment` seconds storage itself; STT output conversion
(WhisperKit/VAD); `FrameClockSync` (the frame↔seconds↔CMTime authority);
AVPlayer/CMTime seams; SRT/FCPXML/burned-render export. The seconds
`updatingTiming(start:end:)` stays as-is for its existing callers.

## Acceptance tests (Swift Testing — matches `SubtitleTimeEditingTests` style)

Model-level test for the foundation overload — directly runnable, no VM harness:

```swift
import Testing
@testable import Taption

@Test
func frameNativeUpdatingTimingLandsOnGridWithMinDuration() {
    let fps = 30.0
    let seg = SubtitleSegment(index: 1, start: 5.0, end: 6.0, text: "x") // source defaults to nil

    // Off-grid inputs → snapped; short/inverted → >= 1 frame.
    let a = seg.updatingTiming(startFrame: 30, endFrame: 31, fps: fps)
    #expect(a.start == 1.0)
    #expect(a.end == 31.0 / 30.0)
    #expect(a.end - a.start >= 1.0 / fps - 1e-9)

    let degenerate = seg.updatingTiming(startFrame: 90, endFrame: 90, fps: fps)
    #expect(degenerate.end > degenerate.start)                       // >= 1 frame enforced
    #expect(degenerate.end == 91.0 / 30.0)

    // On-grid invariant: start/end are exact multiples of the frame period.
    for t in [a.start, a.end, degenerate.start, degenerate.end] {
        let frame = Int((t * fps + 0.5).rounded(.down))
        #expect(abs(t - Double(frame) / fps) < 1e-9)
    }
}
```

VM-level checks to slot into the existing editor/NLE test suites (fps =
`canvasVideoState.normalizedFPS`), each asserting on-grid via
`abs(t - FrameClockSync.snappedTime(t, fps: fps)) < 1e-9`:

- `addSubtitleRow()` on an empty and on a non-empty track → new row's
  `start`/`end` are on-grid; gap to previous row ≈ 0.1 s snapped; length ≈ 1.0 s
  snapped.
- `updateSubtitleTiming(startText:endText:)` with an off-grid input like
  `"00:01.07"` at 30 fps → committed `start`/`end` are on-grid; an inverted or
  sub-frame input yields `end - start >= 1 frame`.
- Timeline-range delete that shifts survivors → every shifted segment stays
  on-grid; **repeat the same delete/undo cycle N times → no cumulative drift**
  (`start` after N cycles equals `start` after 1 cycle).

## Verification checklist for Dex before landing

1. Apply #3, then #1/#2/#4; generic iOS + generic Release build PASS,
   `git diff --check` clean.
2. New model test + the three VM checks PASS on the connected iPad.
3. Sanity: no behavior regression in add-row / manual-timing-edit / ripple-
   delete flows; 120 Hz preserved; undo/redo intact.
