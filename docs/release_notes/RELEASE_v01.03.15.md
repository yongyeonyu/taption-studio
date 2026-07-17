# RELEASE v01.03.15

Release app version: `01.03.15`
Document version: `01.03.15-ios`
App build number: `347`

Status: `KO_LOCALIZATION_SWEEP` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope (345 localization batch — part 2: Korean gap fill)

- l10n(ko): translate the remaining ~34 untranslated UI strings — accent theme +
  colors, subtitle start/end-time & time-format settings, project management
  (Home/Rename/Duplicate/Delete/rename-placeholder/failure messages), subtitle
  timing (Align Cuts & Gaps + messages), subtitle search (title/placeholder/
  clear/no-results), Chapters, "New subtitle", ripple toggle, "Saving project…".
- Authored in `language/kor/kor_general.json`, compiled by `build_localization.py`.
  App is now fully ko-localized except intentional keeps: brand `taption`, codec
  labels (MP4/MOV/M4A/WAV), resolution labels ([HD]/[FHD]/[UHD]), technical label
  (WebRTC VAD), and the key-localized subtitle-style footer controls.
- No Swift/behavior change; ko.strings additions only (689→724 entries).
