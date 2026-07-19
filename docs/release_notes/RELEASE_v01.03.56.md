# Taption 01.03.56 (388)

## Exact waveform and VAD frame alignment

- Replace rounded `samplesPerPoint` accumulation with exact rational
  sample-index to peak-index mapping.
- Preserve audio and VAD presentation timestamps on the absolute video frame
  timeline instead of stretching a shorter audio track to the video endpoint.
- Include the final fractional waveform bucket and invalidate older stretched
  waveform caches.
- Add a generated 59.94fps video fixture with visual flashes and PCM pulses at
  known frames for connected-device regression testing.
