# Taption 01.06.19 (651)

- Release app version: `01.06.19`
- Document version: `01.06.19-ios`
- App build number: `651`

## Main-menu `I` timing alignment

- `I` still fires on touch-down and commits the selected subtitle edge and its
  attached neighbor before touch release.
- Timing-only frame indexes now retain their compact ID-to-offset map, stop
  rebuilding the prefix as soon as it rejoins the unchanged suffix, and avoid a
  full-document latest-boundary scan when the edited rows do not own it.
- A previously overlap-free document checks only the edited neighborhood and
  its forward overlap chain while preserving the full exact scan for projects
  that already contain overlap warnings.
- The `subtitle_boundary_adjusted` device event now separates subtitle publish,
  timeline-cache splice, history/dirty-state commit and total model-commit time,
  and records whether the local splice was installed.

## Release archive

- The cold retained-content hosting-controller destructor is excluded from SIL
  performance passes to avoid an Xcode 26.6 `EarlyPerfInliner` compiler crash.
  Timeline presentation and live interaction paths remain Release-optimized.

## Evidence status

- The supplied physical-iPad `01.06.15 (647)` log contains 19 `I` actions. All
  fired before touch-up, but all 19 exceeded the 4.167 ms work budget; target
  lookup averaged 0.256 ms while model commit averaged 7.373 ms.
- Focused simulator tests cover full-cache/splice equivalence, unordered
  frame-index ID lookup and the 648-subtitle `I` budget path.
- Generic build, physical installation/readback and owner-observed touch
  behavior remain separate gates. Build 651 must be remeasured on the same
  representative iPad project before the 240 Hz result can pass.
