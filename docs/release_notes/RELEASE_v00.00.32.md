# Taption 00.00.32 (33)

- Release app version: `00.00.32`
- Document version: `00.00.32-ios`
- App build number: `33`
- Engine contract: `01.03.00`

This candidate fixes the last known whole-move visual defect (frozen
wrapped text spilling outside the black replacement block), biases
waveform page refill toward the scroll direction, and packages the
static-surface carry-over arithmetic into the TaptionCoreEngine contract.
Source FPS, frame boundaries, subtitle timing, project data and export
output remain unchanged.

## Fixed

- During a whole-segment move, a node whose live width shrank below its
  frozen wrapped width rendered its single unwrapped line outside the
  black replacement block. Under the live-move style only, text line
  layers now clip to the block boundary and ellipsize inside it; glyph
  origins, canonical rendering and the text-layout freeze are untouched,
  and release or cancel restores canonical styling through the existing
  paths. The sampled whole-move audit gains text_layer_exceeds_bounds.

## Changed

- Waveform retained-page refill is now biased toward the live scroll
  direction: the side being scrolled toward holds up to eight viewports
  of runway at the high tier while the trailing side keeps a one-viewport
  safety page. The direction derives from existing per-input content
  offsets — no new frame math — and idle behavior is byte-identical to
  the previous centered window.
- Static-surface carry-over arithmetic moved into the TaptionCoreEngine
  package as a frozen contract surface (engine 01.02.00 → 01.03.00); the
  app-side store and its Release-only compiler workaround stay in place.
- Two stale accent-cyan source scans were re-pinned to the current
  contract, both strictly stronger; no product source changed.

## Evidence status

- Static version, diff and Swift parse validation: required for this
  candidate.
- Combined battery with fresh xcresults, plus package swift test 32/32:
  required for this candidate.
- Serialized signed archive and TestFlight upload with delivery state:
  required for this candidate.
- Physical observation remains unproved: white text staying inside the
  black block during a real drag (text_layer_exceeds_bounds=0 in a device
  log), waveform runway ahead of a fast scroll, and every deferred
  build-31/32 item still awaiting the owner's pass.
