# RELEASE v01.01.21

Release date: 2026-07-12
Phase: IOS_REAL_TOUCH_FIXTURE_CONTRACT_V01_01_21
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.20`
Release app version: `01.01.21`
Document version: `01.01.21-ios`
App build number: `153`

## Summary

This internal validation build repairs the physical-device real-touch fixture
contract and removes the playback-test player contradiction.

## Changes

- Added an on-device fallback to the bundled playable sample for physical
  XCUITest launches.
- Kept the real player enabled for playback-motion and project-open checks.
- Added fail-fast fixture preflight and blocked-lane reporting to the unified
  test orchestrator.

## Validation

- Script unit tests, dry-run fixture preflight, and generic iOS build passed.
- Connected-iPad focused real-touch results are recorded in the Dex handoff.
