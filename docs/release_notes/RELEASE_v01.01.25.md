# RELEASE v01.01.25

Release date: 2026-07-12
Phase: AUTO_CAPTION_PROGRESS_VISUAL_PROOF
Base branch: `main`
Immediately previous release: `v01.01.24`
Release app version: `01.01.25`
Document version: `01.01.25-ios`
App build number: `157`

## Summary

This internal validation build adds deterministic connected-iPad visual proof
for the Auto Caption preparation progress introduced in 01.01.24.

## Changes

- Adds a debug-only bounded preparation hold for UI automation; release behavior
  remains unchanged.
- Captures four consecutive Auto Caption progress screenshots and a numeric
  progress series, then requires monotonic movement with more than one distinct
  value.
- Includes internal beta-run caches, automation Documents artifacts, and the
  Core ML E5RT compile cache in Temporary Storage usage and explicit Clear.
- Automatically evicts beta-device run directories older than two hours.
- Adds before/after storage accessibility values and screenshots for both
  Temporary Storage and unused recognition-model cleanup.

## Validation

- Auto Caption visual proof passed on the connected iPad with progress samples
  `22% → 24% → 28% → 28%` and four screenshots.
- Temporary Storage Clear passed twice: `10.93 GB → Zero KB` for managed caches,
  then `366.4 MB → Zero KB` for remaining automation Documents artifacts.
- Delete Unused Models passed: `1.11 GB → 486.5 MB` while preserving the
  selected Small model.
- App-container measurement fell from about `18.1 GiB` to `0.58 GiB`.
- Focused managed-cache Swift tests passed on the connected iPad.
- Taption and Taption Tests generic iOS builds passed.
