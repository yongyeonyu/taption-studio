# Single-video-track clip editing architecture

## Decision

Taption exposes exactly one editable video row. The row is an ordered sequence
of video clips. Audio, subtitle and metadata items may be preserved in the
project, but this edit engine does not mutate them.

The structural reference is the Academy Software Foundation's
[OpenTimelineIO](https://github.com/AcademySoftwareFoundation/OpenTimelineIO),
licensed under Apache License 2.0. Its simple cut-list model represents a
timeline as one track of ordered clips, and represents trimming with each
clip's source range. Relevant upstream descriptions:

- [Timeline structure](https://opentimelineio.readthedocs.io/en/v0.14/tutorials/otio-timeline-structure.html)
- [Time ranges](https://opentimelineio.readthedocs.io/en/v0.18.1/tutorials/time-ranges.html)

Taption does **not** vendor, link or execute OpenTimelineIO code. The local
Swift implementation is a clean-room adaptation of those public data-model
concepts, so there is no new binary dependency or runtime/license surface.

## Local mapping

| Editorial concept | Taption representation |
| --- | --- |
| Timeline | Saved Taption project timeline |
| One video `Track` | One `timelineTrackID/type/order` identity |
| Ordered `Clip` | `AISSProjectMappedClip.order` plus timeline frame range |
| `source_range` | `sourceStartFrame..<sourceEndFrame` |
| Range in parent | `timelineStartFrame..<timelineEndFrame` |
| Immutable edit result | `NLESingleVideoTrackEditor.Outcome` |

`NLESingleVideoTrackEditor` is the command boundary. It delegates the existing
frame-accurate calculations to `NLEMulticlipTimelinePlanner`, validates the
single-row invariants before and after the operation, and returns a complete
immutable clip snapshot for the existing `ContentViewModel` transaction.

## Supported commands

1. `trim`: move the leading or trailing source boundary, with minimum-duration
   and source-media bounds.
2. `addCut`: split one clip into two contiguous clips without decoding media or
   recalculating waveform peaks.
3. `move`: exchange a selected clip with its previous or next neighbor while
   retaining its source range.
4. `delete`: remove a selected clip and close the resulting timeline gap.

The model commit remains Taption-specific: clip and affected subtitle changes
are one undo transaction; speech ranges are remapped; project dirty state is
updated; and only operations that change playback output rebuild the player.

## Fail-closed invariants

- one and only one editable video-track identity;
- unique clip identifiers;
- positive timeline and source frame ranges;
- source end does not exceed source media length;
- clips on the video row do not overlap;
- non-video project items are byte-for-byte-equivalent before and after an edit.

If any invariant fails, no `ContentViewModel` mutation is performed. This keeps
future slip, roll, ripple, transition and grouped-edit commands behind the same
validation boundary instead of adding independent mutation paths.
