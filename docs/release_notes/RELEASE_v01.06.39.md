# Taption 01.06.39 (671)

- Release app version: `01.06.39`
- Document version: `01.06.39-ios`
- App build number: `671`

One fix, shipped alone because it is a crash.

## Double-tap shuttle no longer kills the app

The shuttle's audio player called setRate(_:time:atHostTime:) on an item
a fast double-tap had only just created, before it was ready — and that
call throws. The stall-waiting flag alone never prevented it. The call
is now gated on a ready item and a valid finite time, with silence as
the failure mode: the shuttle keeps moving frames whatever the audio
does. Fifty of fifty tests pass against exactly this tree, and the
mutation that strips the guards fails them.

The green playhead bean also follows the mode shapes now, matching the
red one through the same store.

## Not in this build

The owner's morning decisions — audio through the full ladder, shuttle
honouring the inversion setting — and the home thumbnail work ride the
next build.
