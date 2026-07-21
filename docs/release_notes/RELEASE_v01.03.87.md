# Taption 01.03.87 (419)

- Release app version: `01.03.87`
- Document version: `01.03.87-ios`
- App build number: `419`
- Bundle identifier: `com.taption.app`

## Scope

- Perf: clip-split (클립 컷 나누기) no longer re-decodes the full source audio. A same-source split leaves every audio sample byte-identical at every timeline position, so the resident waveform peaks are reused instead of being dropped to `[]` and rebuilt — removing the ~11.5 s stall observed on a 28-min clip. Only `splitNLEClip` opts into peak reuse (`preservesExistingWaveform`); any edit that changes audio topology (trim / ripple / reorder / multi-source append) still forces the full reload. If a split is coalesced with such an edit, reuse is disabled for that batch.
- Export Project popup: the 맥북/아이패드 (For MacBook / For iPad) target picker is now always shown, independent of the 영상 제외 (Exclude Video) toggle — 4 combinations (fcpxml ± video, Luma ± video).
- Carries the 01.03.86 Luma export "출력" fix (defer export flow to the next runloop so the picker presents after the popup dismisses).

## Verification

- Simulator BUILD SUCCEEDED (iPad Pro 11-inch, Debug).
- Device build/install/smoke + owner feel-test (clip-split speed, always-on iPad/MacBook toggle, Luma output): Dex + owner.
