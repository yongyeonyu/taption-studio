# RELEASE v01.01.23

Release date: 2026-07-12
Phase: IOS_OWNER_PAIN_REAL_TOUCH_CONTRACT_V01_01_23
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.22`
Release app version: `01.01.23`
Document version: `01.01.23-ios`
App build number: `155`

## Summary

This internal validation build repairs the remaining four owner-pain real-touch
test contracts discovered on build 154.

## Changes

- Accepts the locale-independent play/pause transport glyphs in playback proof.
- Stores on-device series output under a writable temporary location and keeps
  xcresult attachments authoritative.
- Strengthens the cut-boundary pin drag so SwiftUI receives a committed move.

## Validation

- The updated TaptionUITests target passes a generic iOS build-for-testing.
- Connected-iPad owner-pain results are recorded in the Dex handoff.
