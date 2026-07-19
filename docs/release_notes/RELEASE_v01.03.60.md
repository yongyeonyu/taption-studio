# Taption 01.03.60

Release app version: `01.03.60`
Document version: `01.03.60-ios`
App build number: `392`

## Keyboard and playback interaction stability

- Held arrow keys accelerate progressively while preserving single-tap precision.
- Subtitle-split arrows move only the popup's local character-aligned playhead; the main playback playhead remains fixed.
- Normal-mode up/down subtitle navigation no longer transfers first responder to the hidden keyboard-retention field.
- Disconnecting a physical keyboard exits text editing and keyboard retention to normal mode without raising the software keyboard.
- Large-project waveform scrolling uses a stable source-aware SwiftUI cadence while the retained playhead spine continues at display refresh rate.
