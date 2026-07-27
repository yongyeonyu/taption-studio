# Taption 01.06.03 (635)

- Release app version: `01.06.03`
- Document version: `01.06.03-ios`
- App build number: `635`

## Physical-touch live-surface correction

- Build 634 physical UIKit touch logs disproved release-only model evidence:
  changed targets reached frames `48100` and `48213`, while the video-model
  field and both retained timeline lanes remained at frame `48097` until
  finger-up.
- Ordinary touch-widget pan now keeps the complete retained timeline
  presentation live for the whole open gesture, even though that gesture does
  not enter the dedicated playhead-handle recognizer mode.
- A retained SwiftUI content refresh can no longer overwrite the current live
  CALayer translation with the release-persisted viewport offset.

## Retained GPU presentation refactor

- `TimelineLiveSurfacePresentationPolicy` is the single owner for GPU-resident
  base-surface eligibility, live CALayer routing, materialization refresh and
  physical-touch live-state decisions.
- Ruler, waveform, clip artwork, subtitle block fills and subtitle text remain
  prepared in bounded retained surfaces. Selection, editing chrome, caret and
  hit testing remain lightweight dynamic overlays.
- Every distinct input frame is synchronously published once to the complete
  timeline surface set and then handed unchanged to AVPlayer's latest-only
  scrub decoder queue in the same input callback.
- The decoder dispatch no longer republishes the same narrow timeline frame,
  removing a duplicate CALayer movement from the 240 Hz input budget.

## Validation

- Focused simulator tests passed `142/142`.
- Generic iOS build passed.
- Connected-iPad install and readback both report `01.06.03 (635)`.
- Physical touch presentation proof is pending.
