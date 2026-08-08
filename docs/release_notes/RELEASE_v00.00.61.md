# Taption 00.00.61 (62)

- Release app version: `00.00.61`
- Document version: `00.00.61-ios`
- App build number: `62`
- Engine contract: `01.09.00`
- Waveform library: `TaptionWaveformRuntime 01.09.00`

## Changes

- Moved all 21 editor themes into one bundled JSON palette with the same 19
  stable color IDs and shared semantic role bindings, so future palette tuning
  can be made by changing HEX values without rewriting theme behavior.
- Replaced the split-theme global-canvas gradient with a flat 50:50 light/dark
  surface mix, while slightly darkening the light source and brightening the
  dark source. Subtitle and silence segments now use the shared complementary
  accent and warm-white segment roles.
- Standardized the two functional accent roles across every theme, including
  the requested fluorescent-purple/pink Viper Green and orange/silver Silver
  Teal combinations.
- Added Blueprint Dark, Pastel Mono Light and Pastel Sky Split, while keeping
  Pastel Mono away from pure black and white.
- Dimmed inactive subtitle-add controls and corrected the shared segmented
  control geometry so adjacent inner corners no longer show white/split-theme
  rounding artifacts.

## Evidence status

- The bundled palette audit passes for 21 themes, 19 shared color IDs and
  identical semantic role bindings; the lowest functional-role contrast is
  `4.58:1`.
- The focused theme, palette, contrast, canvas, segmented-control, pencil and
  inactive-control simulator suite passed `152/152` with no failures or skips.
- The arm64 simulator build-for-testing, JSON parse, Xcode project parse,
  localization generation and diff-whitespace checks pass.
- The clean app candidate `477d207d13a1ae5211ee6c9e4a721287a9c9a3a6`
  passed physical-device build, signing and install on the paired iPad. Device
  readback reports bundle `com.taption.studio`, version `00.00.61` and build
  `62`; the generated artifact provenance records the same candidate SHA.
- Automatic launch was denied because the iPad was locked. Physical theme
  interaction and visual inspection remain unproved and are not claimed by
  this release note.
