# Taption 01.05.62 (594)

- Release app version: `01.05.62`
- Document version: `01.05.62-ios`
- App build number: `594`

## Physical A/B rollback

- Restores the proven high-performance iPad PhotoKit `.automatic` playback
  route after rejecting the 593 `.fastFormat` experiment. On the same physical
  How-to project, 593 increased exact final-frame seek completion from the
  592 baseline of 267–295 ms to 280–345 ms.
- The A/B confirmed that Photos delivery mode is not the remaining bottleneck.
  Retained timeline input still completed in 0.52–0.89 ms and visible display
  synchronization in 4.34–7.92 ms on the 120 Hz iPad while exact frame and
  project source identity remained correct.
- Keeps all 592 sudden-slowdown fixes: stable memory budgeting, O(1)
  frame-to-X transforms, compact diagnostics, retained GPU-backed timeline
  layers, exact synchronized drag/playback and the accumulated UI corrections.
