# Taption 00.00.43 (44)

- Release app version: `00.00.43`
- Document version: `00.00.43-ios`
- App build number: `44`
- Engine contract: `01.06.00`

This candidate fixes the reported Auto Caption, cut alignment, speaker avatar,
and subtitle-close regressions while adding project-scoped subtitle-policy
controls without changing source FPS or export frame accuracy.

## Changed

- Cut-boundary alignment preserves adjacent subtitle identities and text instead
  of merging a short pair when snapped edges conflict; only the conflicting edge
  is reverted.
- Start All keeps the NLE player composition as the Auto Caption source after a
  fresh single-clip VAD reset, preventing the false "Open a video" failure.
- Detailed pixel speaker avatars are cropped to their selected 4-by-4 sprite cell
  in player preview and burned export instead of showing the complete atlas.
- Closing subtitles with X keeps the open project attached, so Save and Home can
  persist the resulting blank or regenerated subtitle state.
- Auto Caption now has project-scoped Segmentation (LoRA) and Timing (DL)
  switches. Both default on for new and legacy projects; turning either off
  preserves its setting and independently disables language-specific subtitle
  splitting or timing refinement for that run.

## Evidence status

- The focused Auto Caption, timing, cut, avatar, project-close, settings, and UI
  suites passed 644 of 644 tests.
- The complete unit run executed 6,160 tests: 6,143 passed, 15 existing unrelated
  checks failed, and 2 were skipped. The failures remain in architecture, media
  fixtures, geometry/performance, styling, and the documented playhead-shape item.
- Localization source, generated catalog, and resource consistency checks passed.
- Release checkpoint, signed archive, bundle readback, and TestFlight upload are
  performed from the clean release commit.
