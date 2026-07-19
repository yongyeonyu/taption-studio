# Taption 01.03.55 (387)

## Waveform final-frame visibility

- Keep the video frame count as the sole waveform and VAD timeline authority.
- Render zero-amplitude waveform columns at one physical pixel so real trailing
  silence remains visibly connected through the exact final video frame.
- Preserve frame-domain quantization callers without a seconds round trip.
- Retain waveform coverage diagnostics for descriptor, peak, silence and VAD
  endpoint comparison on a connected device.
