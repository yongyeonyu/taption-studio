# RELEASE v01.01.18

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_18
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.17`
Release app version: `01.01.18`
Document version: `01.01.18-ios`
App build number: `150`

## Summary

This owner-validation build enables the retained timeline render spine by
default to prevent large-project playback from saturating the main actor.

## Changes

- Retained CALayer timeline rendering is now the default path.
- `AISS_NLE_RENDER_SPINE=0` remains available for controlled legacy A/B proof.
- AVPlayer playback continues independently while timeline updates avoid
  rebuilding the full subtitle tree on every display tick.

## Validation

- Timeline render-spine focused tests passed 10/10.
- Current-tip generic iOS build passed.
