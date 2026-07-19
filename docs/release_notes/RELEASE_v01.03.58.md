# Taption 01.03.58

Release app version: 01.03.58
Document version: 01.03.58-ios
App build number: 390

## Playback focus synchronization

- Playback keeps the playhead subtitle segment highlighted in every keyboard and editing state.
- Playback keeps the active NLE clip waveform highlighted using the existing clip-boundary leaf update path.
- The subtitle editor keeps the active subtitle highlighted and centered while playback advances.
- Root subtitle and clip selection models remain isolated from per-frame playback ticks.
- The 01.03.57 fit-to-view drag, deferred seek, selection-sync and render-log optimizations are retained.
