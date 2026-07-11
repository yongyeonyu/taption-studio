# RELEASE v01.01.03

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_03
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.02`
Release app version: `01.01.03`
Document version: `01.01.03-ios`
App build number: `135`

## Summary

This owner-validation patch advances the iPad install by one patch and build
number as required. It includes the KPD-137 through KPD-140 render-surface,
clip-trim snapping, mixed-media restoration, and iPhone groundwork slices.

## Changes

- Segment timeline surfaces recover after invalidation and color changes. The
  Static Transform candidate was retested but remains disabled after visual failure.
- NLE clip trimming includes playhead and VAD snap candidates while preserving
  magnet-off and original-edge exclusion contracts.
- Recent mixed-media sessions preserve their Photos identifier when the asset
  is temporarily unavailable during restoration.
- Debug/internal targets can exercise iPhone policy and layout paths while the
  public Release target remains iPad-only under the owner HOLD.

## Validation

- KPD-140 mixed-media regression standalone passed 1/1.
- KPD-137/138/140 final focused matrix passed 468/468.
- KPD-139 iPhone policy/layout/resource suite passed 130/130; iPad orientation
  invariants passed 9/9. iPhone editor UI follow-ups remain on HOLD.
- Version validation and the version checkpoint test passed.
- Connected owner-iPad build/install/launch passed; `devicectl` confirms
  `com.taption.app` version `01.01.03`, build `135`.
- Segment Surface ON completed an 8-second/320-subtitle device run without a
  black band in the reviewed completion image. The requested white-mode
  physical toggle remains unproved.
- The initial Static Transform screenshot review was later reclassified as
  **inconclusive artifact evidence**, not a confirmed render failure: the older
  alleged FAIL image is byte-identical to a PASS-labeled Text Focus image, and
  the KPD-140 dark regions also occur in the OFF baseline. Static Transform
  remains default OFF pending an objective pixel-comparison and artifact-
  integrity gate; no promotion is claimed from this checkpoint.
