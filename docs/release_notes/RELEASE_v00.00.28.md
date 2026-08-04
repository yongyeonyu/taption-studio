# Taption 00.00.28 (29)

- Release app version: `00.00.28`
- Document version: `00.00.28-ios`
- App build number: `29`

This candidate fixes the unanchored render-clock frame-zero projection behind
the edit-mode segment corruption, removes the whole-move blue selection
afterimage baked into the static raster, expands the retained page cache
adaptively, and lands the commercial UI polish pass. Source FPS, frame
boundaries, subtitle timing, project data and export output remain unchanged.

## Fixed

- An unanchored render clock derived its fixed-center content offset from
  sampled time zero, fabricating contentOffsetX == +viewportWidth/2 on every
  settling tick and painting the document's intro subtitles over the current
  window (worst during gesture-in-flight mounts, whose interaction path
  installs geometry without a time anchor). An unanchored clock now delivers
  its seeded stored offset unchanged.
- The static raster no longer bakes the long-press selection band for
  segments hidden by a live whole-segment move, removing the original-
  position blue border afterimage; the signature change re-rasters on the
  first move input.
- The silence row's red "+" converts on tap regardless of row selection and
  sits directly beside "x"; the chapter list gains a bottom-left add-at-
  playhead button for non-empty lists.

## Changed

- Retained timeline pages scale 4-10 viewports by hardware tier and live
  cache byte budget through one shared policy (waveform, host geometry, GPU
  page and subtitle prefetch lanes), contracting to 4 immediately under any
  shedding; audio waveform decoding reuses chunk buffers.
- Commercial UI polish: monospaced timecodes on the shared metric, quiet
  bottom-menu items with an accent underline on the active tab, transport
  buttons grouped into one floating pill, desaturated steel waveform tones
  and softened panel hairlines across the fifteen themes.

## Evidence status

- Static version, diff and Swift parse validation: required for this
  candidate.
- Combined focused battery (release checkpoint, keyboard/mode, retained
  surface, popup/string/visual, theme, cache policy and waveform I/O
  suites) with a fresh xcresult: required for this candidate; the six
  remaining failures are the documented pre-existing stale scans recorded
  in KPD_OWNER_DIRECTIVES.md.
- Serialized signed Release iOS build: required for this candidate.
- TestFlight upload with delivery state: required for this candidate.
- Physical representative-project observation of edit-mode entry, the
  whole-move blue border, silence-row "+", chapter add button, cache
  responsiveness and the polish pass remains unproved until performed on
  the owner's iPad; compare against
  `ios/Reports/20260804-owner-batch/combined-tests-r1.xcresult` and the
  build-28 diagnosis in KPD_OWNER_DIRECTIVES.md.
