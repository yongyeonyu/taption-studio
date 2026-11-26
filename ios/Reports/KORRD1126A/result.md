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
