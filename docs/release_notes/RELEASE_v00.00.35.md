# Taption 00.00.35 (36)

- Release app version: `00.00.35`
- Document version: `00.00.35-ios`
- App build number: `36`
- Engine contract: `01.03.00`

This candidate answers the owner's build-35 device pass and lands the
first slice of the next feature queue. Source FPS, frame boundaries,
subtitle timing, project data and export output remain unchanged.

## Fixed

- Silence-row "+" finally works in every state: the row-level hit gate
  disabled gap rows outside editing, so the painted glyph never had a
  live listener. The transcript surface now hit-tests exactly the "+"
  rectangle it paints and passes everything else through — one control
  per visible glyph, aligned across moves, scrolls and re-promotions,
  with a tap-miss diagnostic for device arbitration.
- Edit-mode selection border is visible again: the editing target's
  opaque text tile covered the retained node's correct 2 pt stroke and
  no surface above drew one (zero visible owners, proven by negative
  control). The chrome pass above the tile now draws the same stroke,
  suppressed and restored around whole-segment moves.
- Edit-mode entry got faster again: the per-block text-wrap cache now
  carries across the mode swap (2–7 ms less typesetting on entry), and
  first_materialization_elapsed_ms now measures the remaining host cost
  on device.
- Canceling a Whisper model download now preserves its resume state
  (like failures already did); explicit delete and storage-pressure
  cleanup still reclaim everything, and the free-space preflight credits
  preserved bytes automatically.
- The recent-projects list no longer fills with duplicates of one
  project: entries now collapse to one row per durable project identity
  on save and load — the auto-create path was verified innocent.
- The STT status window no longer shows STT1 as off when a model is
  selected: configuration lanes re-derive from the live selection while
  runtime statuses are preserved; two stale-carrying writers corrected.
- The corrupted-subtitle recovery prompt was the app's last system
  alert; it now uses the shared popup chrome with full theme routing,
  keeping its two-decision behavior.

## Changed

- Home touch widget: vertical drags move the recent-projects highlight
  row by row (16 pt per step, shared with precise scrub), and a double
  tap opens the highlighted project through the same path as a direct
  tap; everything reverts to shipped trackpad behavior when the list
  hides.
- Pencil icon inks: each of the fifteen themes now colors the pencil
  with its two least-used palette colors — one for normal, one for edit
  mode — every pair clearing 3:1 contrast on the transport pill with a
  distinctness floor, pinned per theme.
- Cobalt split theme's subtitle selection highlight was measured at
  1.20:1 against the lane; it is now the palette's own red at 3.70:1.
  Mono split measures 2.91:1 and is pinned but unchanged pending the
  owner's call.
- Auto Caption menu: undownloaded models show a disabled checkbox while
  Download stays enabled (the start guard already prompts for missing
  models), the download/cancel/delete labels dropped one point, 전체
  STT2 비교 is renamed STT2 교차 검증, and cut-gap alignment is now an
  On/Off switch persisted and applied when a caption run starts — the
  status window mirrors it.

## Evidence status

- Static version, diff, Swift parse and localization validation:
  required for this candidate.
- Combined battery on the merged tree with fresh xcresults on top of
  per-track batteries (171/171, 200/200, 134/134, 158/158, 78/78,
  359/359, whisper cancel suite): required for this candidate.
- Serialized signed archive and TestFlight upload with delivery state:
  required for this candidate.
- Physical observation remains unproved: every fix above awaits the
  owner's device pass. The waveform-vanish and video-drag reports from
  build 35 are NOT addressed in this candidate — both carry decisive
  diagnostics (waveform_surface_state, video_stage_drag_claimed) and
  wait on the owner's build-35 log, which had not synced by cut time.
