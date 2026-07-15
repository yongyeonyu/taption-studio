# RELEASE v01.02.46

Release app version: `01.02.46`
Document version: `01.02.46-ios`
App build number: `278`

## Changes

- Carries the final source-responsibility refactor, warning cleanup, Whisper
  proof hardening and subtitle packaging normalization from `01.02.45`.
- Integrates and reviews the final KPD consolidated export-policy branch:
  thermal-throttle decisions, HEVC bitrate/HDR parameters and AVAssetWriter
  settings construction.
- Fails safe for invalid thermal delays, bitrate tuning, extreme dimensions and
  Swift default-actor isolation. The burned-export AVAssetWriter pipeline
  migration remains design-only and is not enabled in shipping behavior.

## Validation

- `git diff --check`, version validation, connected-iPad export-policy focused
  tests, and generic iOS Debug/Release builds PASS.
- Connected-iPad build/install/launch/readback PASS at `01.02.46 (278)`.
- Earlier refactor and performance evidence remains recorded in
  `docs/quality_validation/test_result.md`; no TestFlight upload is claimed.
