# Editor input callback visibility

This contract applies to every user-visible editor mutation initiated by tap,
button, gesture, keyboard, Pencil, slider or touchpad input on iPad and iPhone.

## Required publication order

Before the owning main-actor input callback returns:

1. publish the new logical target and mutation state;
2. publish every transient state needed by visible editor surfaces;
3. invalidate or replace stale presentation/cache state;
4. consume the terminal release sample synchronously when the callback ends a
   gesture.

During a gesture, publish transient visible state for every delivered input
sample. On release, commit document, undo and save state exactly once.

## Forbidden deferral

Do not defer the primary mutation or its visible state with a main-queue hop,
task yield, timer, animation delay, display link or later gesture. In
particular, do not:

- delay an action so a pressed animation or progress indicator can appear;
- wait for layout to settle before publishing edit mode or its logical target;
- dispatch a UIKit callback back to the main queue before updating its SwiftUI
  binding;
- make a display clock the only publisher of drag, trim, move or resize state.

## Allowed follow-up work

Deferral is allowed only after the primary state is already published. Examples
include:

- resolving an intentionally ambiguous gesture such as single tap versus
  double tap;
- acquiring responder focus for a destination view that is not mounted yet,
  while its logical editing target is already current;
- persistence, autosave, diagnostics, haptics and cosmetic animation cleanup;
- rendering clocks that present or measure state already published by the
  input callback.

Deferred work must be cancellable when a newer input supersedes it and must
never overwrite newer logical state.

## Retained surface publication

When shipping pixels are owned by a mounted UIKit, Core Animation or Metal
surface, `@Published`, `objectWillChange`, SwiftUI body invalidation and a render
clock are reconciliation mechanisms only. They do not count as publication of
the mutation because each can wait for a later screen transaction.

The canonical mutation owner must synchronously hand the post-cache document
snapshot or exact transient delta to the mounted retained-surface consumer and
the consumer must apply it before the owning main-actor input callback returns.
This applies equally to retime, resize, move, split, merge, add, delete,
undo/redo and text changes. At gesture end, the terminal preview remains visible
until the same committed revision has been applied; clearing a preview merely
because SwiftUI observed the array is not sufficient.

Device diagnostics for this handoff must correlate one mutation ID and revision
across both sides:

- `subtitle_committed_presentation_published` records the post-cache revision,
  mounted/applied consumer counts and synchronous publish time before the
  subtitle property observer returns;
- `subtitle_segment_surface_commit_applied` records the same mutation ID,
  revision, packet age and retained-surface apply time from inside that
  synchronous call.

For a mounted surface, the publication passes only when both records report the
same revision and every mounted consumer applied it synchronously. A later
static-surface rebuild log or screenshot cannot replace this proof.

## Regression proof

Focused tests invoke or inspect the owning callback and assert the expected
post-callback state without pumping the run loop. Source scans are secondary
guards for known forbidden scheduling patterns. Drag, trim, move, playback and
keyboard acceptance still require representative physical-device motion
evidence; a build or static screenshot is not physical behavior proof.
