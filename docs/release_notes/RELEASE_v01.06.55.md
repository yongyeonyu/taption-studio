# Taption 01.06.55 (687)

- Release app version: `01.06.55`
- Document version: `01.06.55-ios`
- App build number: `687`

This candidate makes the subtitle-split popup playhead follow the touchpad
across every timeline surface and clears retained editor rendering when an iPad
session returns Home.

## Subtitle split touchpad navigation

- Dragging the timeline touchpad while the split popup is open moves the draft
  split frame within the selected subtitle's frame range.
- The video, ruler, waveform, clips, subtitle segments and logical playhead
  follow the same clamped frame during the drag.
- The popup remains open and the subtitle document changes only after the
  explicit Split confirmation.

## Home session teardown

- Returning Home replaces the retained iPad editor subtree after the model
  clears the active document.
- Retained GPU/UIKit surfaces, selection state and popup drafts from the prior
  session cannot remain visible behind the Home overlay.

## Required gates

- Pass version and documentation validation.
- Pass the exact release checkpoint plus the four focused subtitle-split and
  Home teardown tests.
- Pass a serialized generic iOS Release build.
- Commit and push the complete `01.06.55 (687)` candidate before installation.
- Install and read back `01.06.55 (687)` on the connected iPad.
- Keep install/readback separate from direct physical observation of both
  changed interactions.

## Evidence status

- The complete candidate passed version and documentation validation.
- The exact release checkpoint plus the four focused subtitle-split and Home
  teardown tests passed 5/5 on the iPad simulator with zero failures and zero
  skips.
- Candidate commit/push, serialized Release build and iPad install/readback are
  separate acceptance facts and must be reported independently.
- Physical touch behavior remains unproved until the owner directly checks the
  installed candidate with representative project media and subtitles.
