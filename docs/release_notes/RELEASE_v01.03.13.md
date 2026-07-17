# RELEASE v01.03.13

Release app version: `01.03.13`
Document version: `01.03.13-ios`
App build number: `345`

Status: `SUBTITLE_STYLE_RELABEL_PRESET_MOVE` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope (345 localization batch — part 1)

- feat(subtitle-style): relabel the style-panel footer buttons (owner 345, label
  text only, behavior unchanged): Default→"기본값 불러오기", Load→"기본값으로 저장",
  Save→"오른쪽으로 이동"; the accent "Apply" button is removed (style still commits
  via the tap-outside "Save changes?" dialog / live preview).
- feat(subtitle-style): move the "Presets" trigger from the top-right header to
  the footer bottom-left; preset overlay (save + apply-a-preset) unchanged.
- fix(subtitle-video-export): delete the "Match Loaded Video…" auto-width
  description text under the export width selector.
- l10n: the four relabeled controls localize by KEY (`subtitle_style.*`) so the
  shared English source "Move Right" (== videoCanvasMoveRightTitle) is not
  clobbered. Korean targets authored in `language/kor/kor_subtitle_style.json`,
  compiled into `ko.lproj/Localizable.strings` by `ios/Scripts/build_localization.py`.
- (Foundation landed separately, no version bump: JSON→strings generator +
  stale-drift reconcile.)
