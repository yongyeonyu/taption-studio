# Taption 01.03.53 (385)

## Absolute-frame waveform coverage

- Keeps integer video frames as the canonical timeline truth.
- Moves frame quantization, frame/time conversion and NTSC `CMTime` creation
  into the dedicated `FrameTimeQuantizer.swift` owner.
- Routes the existing frame clock, waveform duration and waveform/VAD audio
  mapper through the shared quantizer.
- Draws the silence baseline only inside the frame-quantized waveform media
  rectangle and through the exact final video frame.
- Preserves real waveform peaks and VAD silence instead of stretching audio
  content to manufacture non-zero samples.

## Validation boundary

- Focused frame quantizer, frame clock, waveform coverage, waveform cache and
  audio/VAD mapper tests are required.
- Generic/device build and connected-iPad install/readback are separate gates.
- Owner-visible final-frame waveform alignment remains a physical observation.
