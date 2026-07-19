# Taption 01.03.71 (403)

- Release app version: `01.03.71`
- Document version: `01.03.71-ios`
- App build number: `403`
- Bundle identifier: `com.taption.app`

## Fix

- Restored configured subtitles in the video player after the shared
  player/export raster renderer could leave the preview blank.
- Kept the canonical export raster as the steady-state player surface.
- Added the previous styled subtitle surface as a temporary and failure
  fallback so a configured subtitle is never hidden while rasterization runs.
- Made the player overlay coordinate space explicit so the bottom-aligned
  subtitle strip remains inside the committed video content rectangle.

## Player and export parity

- Added a physical-device test that renders a real alpha MOV, decodes its first
  subtitle frame, and compares it with the configured player raster.
- The comparison covers output dimensions, subtitle ink bounds, centroid, and
  non-transparent pixel area.
- Added a physical-device SwiftUI raster test proving that the player fallback
  contains visible subtitle pixels before the canonical raster is ready.
- Added an accessibility-only player subtitle surface for future real-device UI
  visibility checks. This does not alter the visual design or interaction.

## Validation

- Connected-iPad player/export focused tests: `3/3 PASS`.
- Actual alpha MOV rendering and decode: `PASS`.
- Player placement coverage: `PASS`.
- Real-device XCUITest visual capture remains an infrastructure-only open item:
  the connected iPad timed out while enabling UI automation mode before the
  product assertion ran.
