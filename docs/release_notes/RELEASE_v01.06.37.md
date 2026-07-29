# Taption 01.06.37 (669)

- Release app version: `01.06.37`
- Document version: `01.06.37-ios`
- App build number: `669`

Everything here answers a defect the owner hit while testing 668 live.

## The keyboard, properly this time

668 made the layout follow the keyboard; the owner then found the hide
button dead and the keyboard springing back. Hiding was being rebuilt by
its own consequence — the mode change tore down the focused text view,
the recreated view took first responder back, and that grab made the next
hide look non-user. Every suppression sat on a clock while the session
has none, so a session-scoped intent flag now blocks unsolicited raises;
every release path is a user action. The caret gate stops trusting the
derived mode in the direction that dismissed a live editor, and the
six-point strip above the keyboard is gone.

## Recognition slots

Seventeen rejections in eight minutes, all from two rules: Apple Speech
barred from the second slot, the last pick refusing to deselect, the
first slot pinned to small throughout. Both rules removed; slots are the
order of selection; an empty pick is allowed and fail-closed. The second
lane remains a Whisper post-pass at runtime, and an Apple Speech second
slot now says so instead of failing quietly.

## Volume slider

Dragging the volume scrolled the subtitle editor. The slider shared its
touches with every competing surface — the session log holds zero volume
events for the owner's drags — and its window shield lost an ownership
race measured in milliseconds. Touches are exclusive now and the shield
has an owner.

## Also

- YouTube chapter copy lives in the chapter list as one button; the
  duplicate menu entry and its popup are gone. The chapters menu no
  longer hides until a chapter exists.
- Exports always render at the video's own width; the render-width row
  and the current-video block above the export tab are gone.
- Edit-mode editor rows: selected rows bold through their time tags,
  inactive rows recede to gray.
- The waveform drag lag is diagnosed, not fixed: offsets and clocks are
  identical across lanes; the beat lives in the Metal present path and
  needs an on-device A/B before defaults change.

## Not verified

No device run. Several in-flight tracks (shuttle 10x and knob shapes,
status log centering, edit-mode overlay editing) are not in this build.
