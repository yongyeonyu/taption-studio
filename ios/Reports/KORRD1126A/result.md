# KORRD1126A — RB-004 Korean owner-read packet

## Cause
RB-004 stays open until the owner reads the Korean shipping copy once. The
tutorial copy in `help_tutorial_core.json` has never been read by the owner.
The other blockers cannot move without the owner either: RB-001 needs PV-006 on
an installed candidate, and RB-002 waits for the other blockers to close.

## Solution
`make_packet.py` writes English | 한국어 tables from `Language/screens/*.json`.
`internal.json` is left out because it is not shipping copy. Rows are numbered,
and the owner names a row number with its fix.
- `part1_tutorial.md`: the Help tutorial, 227 rows. This is the part never read
  before, so it comes first.
- `part2_all_other.md`: every other shipping screen, 3,074 rows.

## Evidence
`build_localization.py report`: kor 3319/3319 authored, 0 N/A, as of
2026-11-26 on `65238cbb0` plus the working tree. Another session's uncommitted
PostHog copy edits are in `help.json` and `settings.json`, so regenerate the
packet before the final pass.

## Acceptance / remaining gates
- The owner reads part 1, then part 2, and returns the rows to fix.
- The fixes are applied and a zero-missing report is run on the same
  candidate.
- The Korean is then seen on the installed candidate.

## Part 1 applied (2026-11-26)
I proposed 27 fixes in `part1_proposals.md`, grouped as A (term unification),
B (meaning) and C (phrasing). The owner chose "전부 반영".
`apply_part1.py` asserts each old text before it substitutes, and it changed
only the `kor` value of 42 rows in `Language/screens/help_tutorial_core.json`.
Two particles were then fixed by hand: 분할과 합치기 and 합칠 수 있습니다.
Rows 137 and 143 now read "다음/이전 자막 동작 팝업", matching the English
"actions".

Evidence:
- `build_localization.py write`, then `check`: catalog and resources match.
- `report`: kor 3319/3319 authored, 0 N/A.
- `test_build_localization.py`: 10 tests OK.
- The generated diff covers only `ko.lproj/Localizable.strings` (42 keys, all
  tutorial or practice keys) and `LanguageCatalog.json`. `en.lproj` is
  unchanged.
- No test pins the old Korean text. Two hits were not real pins: a code
  comment, and an OR condition on a different Help topic.

`part1_tutorial.md` has been regenerated with the new copy. Not done: the
on-device view on a candidate, part 2, and a commit.

## Part 2 applied (2026-11-28)
Four reviewers read all 3,083 non-tutorial rows and proposed 150 fixes
(`part2_merged_raw.json`). Each proposal was checked: its "now" text equals the
current kor value and every placeholder is kept. The decisions are in
`part2_proposals.md`. The owner chose:

- **Apply all 139 group 1 rows.** Group 1 covers meaning, translationese and
  spacing, plus these term changes: 재생헤드→플레이헤드, 병합→합치기,
  비디오→영상, 탭틱→햅틱, and 투명도→불투명도 for Opacity.
- **앱 전체 통일 for Export.** The 9 group 2 rows are applied. `apply_export.py`
  then changed 41 more export-meaning uses in 36 entries (button titles, status
  and error messages, Help). The 17 entries still using 출력 all mean output in
  English: Queue/Individual/Combined/SRT/Subtitle Output, output file, Output
  Style, Input/output level.
- **일시 정지 everywhere.** `kor_replace.py` changed the last 8 occurrences.
- **Not applied:** row 116 (Enter→Return), because the rest of the app writes
  Enter. Row 3 and the Video/Canvas labels wait for the owner.

The apply scripts work on raw text, so each file keeps its own JSON
formatting. The `Language/` diff touches only `kor` values: 178 lines, 0 other
lines.

Evidence:
- `build_localization.py write`, then `check`: catalog and resources match.
- `report`: kor 3328/3328 authored, 0 N/A.
- `test_build_localization.py`: 10 tests OK.
- `en.lproj` is unchanged.
- In `ko.lproj`, 342 lines changed. Each string is emitted under both its key
  and its English source key, so that is about 171 strings, and every changed
  value comes from an approved edit.

Not done: seeing the copy on the installed candidate, and a commit.
- Owner decisions on the individual items:
  - `derived_specialbuttoncatalog_182_d061089d` 경계 건너뛰기 → 경계 이동;
  - `videoCanvasMenuTitle` 화면 → 캔버스;
  - `openVideoMenuTitle` and `menu.video` keep 앨범.
- `SubtitleStyleFooterButtonContractTests.koreanCatalogCarriesTheRepairedFooterLabels()`
  pinned the old SRT/WebVTT 출력 titles. Its two expectations were updated to
  the approved 내보내기 titles. The test's 7 assertions were checked directly
  against the regenerated `ko.lproj` file, and all pass. The Xcode test has not
  been run.

## Follow-up: two tests pinned old copy (2026-11-28)
After `cc22ca62e`, the main session saw two Korean copy tests fail. Both
pinned Korean text that part 2 changed:
- the tile message: 필수 타일 1이 → 필수 타일(1)이;
- the Help loop button: 루프 → 반복.

Both expectations now use the approved copy. They ran together with the
footer label test on a dedicated, temporary iPad Pro 13" (M5) simulator
(`KORRD1126A-iPad`, iOS 27.0, Debug), which was deleted after the run. Log:
`tests.log`. `tests.xcresult` shows all 3 requested selectors present, and all
3 passed:
- `AppUILocalizationTests/directAvatarImportValidationFailureUsesLocalizedDetailedReason()`
- `HelpContentTests/helpTimelineNavigationMentionsCanvasZoomAndTouch()`
- `SubtitleStyleFooterButtonContractTests/koreanCatalogCarriesTheRepairedFooterLabels()`

`helpPrivacyPolicyContainsCanonicalOwnerAndRetentionFields()` ("mail composer
closes") was already failing before `cc22ca62e`, so it was not changed here.
