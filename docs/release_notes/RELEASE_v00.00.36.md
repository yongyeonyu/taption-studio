# Taption 00.00.36 (37)

- Release app version: `00.00.36`
- Document version: `00.00.36-ios`
- App build number: `37`
- Engine contract: `01.04.00`

This candidate answers the owner's build-36 device pass, closes the two
build-35 reports that were held for logs, and lands the merged Auto
Caption menu with a selectable neural speaker engine. Source FPS, frame
boundaries, subtitle timing, project data and export output remain
unchanged.

## Fixed

- Video-stage drag no longer leaks into the subtitle editor. The stage
  claim was answered twice against two different points: touch-down
  claimed the stage, then `shouldBegin` re-asked with the recognizer's
  live centroid, which a downward drag from the lower band had already
  carried past the stage edge — so the pan failed and the sibling
  editor scroll view, which waits for exactly that failure, took the
  finger. The recorded touch-down point now decides, and the claim is
  frozen for the life of the gesture. `onTouchBegan`/`onTouchEnded` are
  a real pair again: a second finger landing mid-drag used to rewrite
  the claim, so the stage that armed keyboard preservation never got its
  end callback and the next drag silently skipped preservation.
- Waveform vanishing during and after a drag: the retained-page holds
  disarmed on touch-up while an iOS scroll was still decelerating, so
  the very next resolve re-placed and re-rasterized a multi-viewport
  page in the middle of visible motion. A per-stream settle hold now
  extends both the direction hold and the capacity hold from the sampled
  content offset — armed only by gesture-driven motion, released after
  consecutive stationary samples and by a wall-clock ceiling measured
  from the last moving sample, so no hold can outlive the motion it
  protects.
- Ruler disappearing (P0): the ruler is the one lane on the shared
  retained page that Core Animation rasterizes itself, and once the
  adaptive capacity policy granted enough viewports the page crossed the
  raster ceiling — the surface was never allocated and the ruler drew
  nothing, taking the tick count's "content ready" report with it. The
  ruler now draws the rasterizable sub-window of the same page: same
  content-space geometry, same frame-to-x transform, just bounded.
- The gray second line during a whole-subtitle move, reported four
  times: the ink was never wrong. Overflow line layers were inserted at
  the bottom of the node, below the live-preview outline layer, which
  during a move carries a filled black drop shadow at 0.58 opacity —
  line 0 sat above it at #FFFFFF and every later line composited under
  it at exactly 255 x (1 - 0.58) = #6C6C6C. Lines are now inserted into
  line 0's z-band. Neither the layer audit nor the presented-style probe
  could see this, because both read the text layer's own color and
  occlusion by a sibling's shadow is invisible to that pair.
- Silence gaps behave as one control again. The lane overlay owns every
  touch inside the gap rect, borders included, and the segment tile
  stands down from tap/pan/body arbitration while it does — so one
  finger can never drive two owners, and a border press or long press
  starts nothing. Only the painted "+" adds, through a
  cancellation-proof tap recognizer that shares a single 0.25 s
  consumption window with the raw touch phases, so one physical tap
  creates exactly one subtitle even when both routes survive.
- Boundary diamonds are always in front. A move participant's diamond
  chrome is lifted above its own moving body and above the
  overwrite-boundary preview drawn over the same span; every other
  diamond keeps the band that already sits above every body.
- The marker memo card no longer hides under the keyboard: the memo box
  is the card's only flexible row, so it yields height while the title,
  both fields and the action row stay visible above the keyboard.
- The bottom status log is centered horizontally at the band's bottom
  edge — the one empty column between the leading and trailing menu
  groups — and steps above the playback transport only when the
  transport actually occupies that bottom edge.
- 프레임 이동: the trackpad's single-tap dismissal runs on a debounce, so
  it could land after the popup was already resolved by 확인, by the OK
  button or by a new request, and even after a new popup reopened on the
  same frame inside that window — rolling the playhead back over a
  committed jump. Every draft now carries a presentation token; only the
  presentation that scheduled a dismissal may be dismissed by it, and
  the commit path is idempotent for the same reason.
- Cobalt Split's subtitle highlight left the error family. The build-35
  replacement (#FF3754) was this theme's own bull red at 351deg, on top
  of the destructive/silence/marker reds, so a selected block read as an
  error. The new #8AE04A sits at 94.4deg — the center of the widest arc
  no lane color occupies, 47deg from its nearest neighbour in either
  direction — and measures 8.01:1 on the lane, 8.72:1 on an unselected
  neighbour and 8.41:1 on a gap. Petronas Split's 2.91:1, pinned and
  left open in build 35, is resolved by lifting only the value
  (122 -> 160): the teal identity holds within 0.3deg of hue, and the
  outline now measures 4.66:1 / 4.96:1 / 4.83:1.
- A combined Auto Caption run no longer leaves a ghost speaker arm on
  the app-root model, where it outlived the project that set it and made
  a later plain Auto Caption run start speaker recognition nobody asked
  for. 정지 is surgical: it retires the VAD lane's request ID and
  publishes a terminal state, but never cancels the open project's
  waveform peaks load, so stopping no longer blanks the waveform of a
  project the user keeps editing.
- SRT speaker color decoding is deterministic when two slots share a
  hex: the lowest slot wins instead of the last writer. The fourth
  speaker slot returns its own prefix rather than falling back to the
  third.

## Added

- Auto Caption and Video Analysis are one menu. The popup carries 자동
  자막, VAD, 컷 분석 and 화자 인식 tabs with 자동 자막 in front; the
  bottom Start runs all four, each tab starts only its own function, and
  the VAD, speaker-recognition and speaker-training items moved out of
  Settings › Voice into their tabs.
- Speaker recognition offers a selectable engine. The built-in acoustic
  clustering is unchanged first-party code that downloads nothing; the
  optional Neural Speaker Model uses FluidAudio 0.15.5 (Apache 2.0) with
  FluidInference CoreML diarization weights under CC BY 4.0, derived
  from pyannote and WeSpeaker, downloaded only when that engine is
  chosen. Catalog, digest-verified install and download lifecycle ship
  with it, and the licenses help slide states the attribution.
- Diarization is best-effort instead of all-or-nothing. A run that
  clears the silhouette gate behaves exactly as before; one below the
  gate but above the garbage floor now applies its best k as a
  provisional starting point and says the confidence was low; only a run
  below the floor leaves existing attribution untouched, and its message
  says so plainly.
- 프레임 이동 accepts the touch widget: a horizontal drag steps the frame
  number one frame per 16 pt detent, a single tap cancels and a double
  tap confirms through the popup's own 확인 path — the same three claims
  the 자막 분할 dialog already makes, gated so dismissing the popup
  restores every shipped pad contract.
- UI and UX diagnostics: bounded per-surface visibility rows at startup
  and mode transitions (`ui_surface_visibility_check`), paired popup
  present/dismiss lifecycle rows, and keyboard-visibility rows on the
  gesture, transition and popup paths.
- The TaptionCoreEngine package takes the contract to `01.04.00`, with
  the video-drag geometry, trackpad routing, frame detents, status-strip
  placement, pencil ink math, diarization separation policy, raster-safe
  window and settle-hold rule moved behind its public API.

## Changed

- Pencil inks are complementary, not merely least-used: each of the
  fifteen themes derives its normal and edit inks from its own dominant
  tone's complement, preferring a palette color within 45deg of that
  target and synthesizing one when no legal palette color exists, with
  every pair still clearing the contrast and distinctness floors.
- The Home recents card cap moves 390 -> 520 pt (+33%), which stops
  middle-ellipsis truncation of project names on iPad. Only the cap
  moves: the 46% container fraction is unchanged, so every width that
  was already fraction-bound renders an identical card.
- Home touch-widget browsing is half speed: a row step now costs two
  precise-scrub detents (32 pt) instead of one, so an incidental drag no
  longer crosses a five-row card. The 자막 분할 handle is deliberately
  unchanged — it is a frame-accurate edit, not list navigation.
- Whisper Medium download resume is removed at the owner's request. A
  cancel, a failure, an explicit delete and the storage-pressure reclaim
  now all reclaim the same bytes, and the next Download starts clean;
  the free-space preflight no longer credits preserved bytes.
- 여기에 챕터 추가 is now 마커 추가 across the chapter list and the
  segment context menu, in every shipped language.

## Evidence status

- Static version, diff, Swift parse and localization validation:
  required for this candidate.
- Combined battery on the merged tree: `battery-v37-r1.xcresult`
  executed 1531 tests — 1519 passed, 11 failed, 1 skipped — on iPad Pro
  13-inch (M4), iOS 26.5. All 11 failures are `ContentViewModelTests`
  assertions that sit outside the per-track batteries used through build
  36; they are carried as known issues and have NOT been compared
  against a same-revision baseline, so they are not classified as
  regressions of this batch and not proved pre-existing either.
- Basic-flow simulator smoke: `smoke-v37-r1.xcresult` 2/2 passed (home
  → project open → playback → seek → move → split → Auto Caption menu).
- Serialized signed archive and TestFlight upload with delivery state:
  required for this candidate.
- Physical observation remains unproved: every fix above awaits the
  owner's device pass. The video-drag and waveform-vanish reports held
  out of build 36 are addressed here for the first time, and the ruler
  P0 and the gray second line were both diagnosed from captures rather
  than from an owner verdict.
