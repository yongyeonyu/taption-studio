# Taption 00.00.30 (31)

- Release app version: `00.00.30`
- Document version: `00.00.30-ios`
- App build number: `31`

This candidate restores the selection outline on first edit-mode entry,
keeps the waveform visible through edit-mode drags, skips the unused raster
passes on retained entry, hardens the whole-move line styling, and lands
phase one of the iPhone portrait restructure. Source FPS, frame boundaries,
subtitle timing, project data and export output remain unchanged.

## Fixed

- The retained vector node now highlights the explicitly selected segment,
  not only the playhead-containing one, so a carried-over selection keeps
  its outline (and selected fill) on the first edit-mode frame — the
  missing-highlight and thin-border reports shared this owner.
- A stranded GPU-waveform interaction hand-off (metal layer hidden waiting
  for a drawable acknowledgment that never comes, up to 7.4 s in device
  logs) is restored at the gesture-end edge, bounding any hidden window to
  the gesture itself.
- Whole-move replacement line styling re-asserts itself after every text
  branch, closing the writer-ordering class behind the gray-line report;
  a regression test drives multi-line replacements through every mid-move
  regeneration.

## Changed

- Under retained vector ownership the never-drawn c116/c119/c122 raster
  passes are skipped on mode-transition entry (two full passes per entry in
  device logs); the dense-primitive reducer keeps equivalent inputs and the
  fallback lane is byte-for-byte unchanged.
- iPhone portrait phase one: the bottom bar becomes a tab bar (파일·음성·
  챕터·자막·자동 + 더보기 absorbing the remaining menu and the video-overlay
  hamburger, mapped 1:1 by a catalog test) and the persistent status line
  becomes transient toasts; iPad chrome is untouched.

## Evidence status

- Static version, diff and Swift parse validation: required for this
  candidate.
- Combined focused battery plus the three track batteries (170/170,
  412/412, 236/236) with fresh xcresults: required for this candidate.
- Serialized signed archive and TestFlight upload with delivery state:
  required for this candidate.
- Physical observation remains unproved: first-entry selection outline,
  perceived border thickness, waveform persistence through edit-mode drags,
  entry speed, replacement line whiteness, and the iPhone tab bar/더보기/
  toast pass on an actual iPhone.
