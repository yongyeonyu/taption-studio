# RELEASE v01.02.95

Release app version: `01.02.95`
Document version: `01.02.95-ios`
App build number: `327`

Status: `CANONICAL_SUBTITLE_SAVE_REOPEN_DEVICE_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Routes every UIKit subtitle text mutation directly into the row or timeline
  model-commit debounce so Save can flush the latest visible text reliably.
- Reopens Taption-authored projects from the manifest-validated assets SRT,
  preserving the exact canonical subtitle count, timing, and text.
- Keeps FCPXML titles as an interoperable clip-spine projection, preventing
  clip-boundary title splits from growing or shifting subtitles after reopen.
- Adds `subtitle_source` to the FCPXML load diagnostic event.

## Root cause evidence

- Connected iPad `01.02.94 (326)` saved `785` subtitles successfully, then
  reconstructed `786` FCPXML titles on reopen and wrote an automatic repair.
- The same physical log contained UITextView focus/edit activity but no
  `subtitle_text_edited` event for the affected edit session.

## Validation

- `git diff --check`: PASS
- Focused direct UIKit-to-model commit test: PASS
- Focused canonical SRT save/reopen clip-boundary test: PASS
- Existing project Save/assets/dirty-state test: PASS
- Existing FCPXML open/edit-state/Exit-save tests: PASS
- Connected iPad focused save/reopen tests: PASS
- Generic iOS build: PASS
- Connected iPad build/install/launch: PASS
- Connected iPad readback: `01.02.95 (327)` PASS
- Fresh launch log:
  `ios/Reports/Automation/20260717-053615-subtitle-save-reopen-fix-0195-latest.jsonl`
