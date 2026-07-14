# RELEASE v01.02.29

Release app version: `01.02.29`
Document version: `01.02.29-ios`
App build number: `261`

## Changes

- Carries forward the 30-minute/1,000-subtitle interaction performance work
  from `01.02.28 (260)`.
- Corrects the app-internal fallback build number so source, Xcode project,
  runtime metadata and release documents all resolve to the same build.

## Validation

- The unchanged performance source retains connected-iPad session
  `F1A233B1-1D30-40CF-ADFB-8436DD92664A`: all five triangle-to-maximum drag p95
  values remain below the 120Hz `8.33 ms` budget.
- Version validation, active-release snapshot audit, focused version test,
  generic/Release builds, archive/export/upload and connected-iPad Release
  install are rerun for this metadata hotfix.
- TestFlight remains internal-only; public App Store distribution remains on
  the existing legal/product HOLD.
