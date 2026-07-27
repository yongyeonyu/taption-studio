# Taption 01.06.04 (636)

- Release app version: `01.06.04`
- Document version: `01.06.04-ios`
- App build number: `636`

## Physical-touch live-surface correction

- Build 634 physical UIKit touch logs showed changed targets `48100` and
  `48213` while the retained lanes stayed at frame `48097` until release.
- Ordinary touch-widget pan now keeps the complete retained timeline
  presentation live for the whole open gesture.
- A retained content refresh can no longer overwrite the current live CALayer
  translation with the release-persisted viewport offset.

## Retained GPU presentation refactor

- `TimelineLiveSurfacePresentationPolicy` now owns GPU-resident base-surface
  eligibility, live CALayer routing, materialization refresh and physical-touch
  live-state decisions.
- Ruler, waveform, clip artwork, subtitle block fills and subtitle text remain
  prepared in bounded retained surfaces. Selection, editing chrome, caret and
  hit testing remain lightweight dynamic overlays.
- Every distinct input frame is synchronously published once to the complete
  timeline surface set and handed unchanged to AVPlayer's latest-only scrub
  decoder queue in the same input callback.
- Duplicate timeline position and start-boundary overlay publications were
  removed, so one finger sample drives one visual fan-out.

## Validation

- Focused live-surface tests passed `142/142`; single-fan-out regressions passed
  `6/6`; the affected view-model regression set passed `501/501`; the
  `01.06.04 (636)` version checkpoint passed `1/1`.
- Generic iOS build passed.
- Connected-iPad install and readback both report `01.06.04 (636)`.
- The collected build 636 launch session contains no physical drag samples, so
  physical touch presentation proof remains pending.
