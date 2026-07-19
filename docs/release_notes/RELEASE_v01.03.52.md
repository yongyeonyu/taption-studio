# Taption 01.03.52 (384)

## Waveform and VAD absolute frame alignment

- Measures the first and final presentation timestamps of the decoded audio track.
- Uses the video's exact total-frame count and frame rate as the canonical timeline.
- Maps waveform peaks and VAD speech ranges through one shared absolute-frame transform.
- Applies the transform during the first media extraction, including NLE composition assets.
- Invalidates prior waveform and VAD caches so stale pre-frame-mapped data cannot be reused.

## Validation boundary

- Focused mapper, waveform, VAD and NLE tests are required.
- Generic/device build and connected-iPad install/readback are separate proof gates.
- Owner-visible waveform and VAD alignment remains a physical playback observation.
