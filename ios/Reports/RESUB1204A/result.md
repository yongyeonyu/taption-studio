# RESUB1204A — 00.03.78 (385) review-note facts and owner-decision prep

Date 2026-12-04. Source reads only at `337bd11d9`; no build, no device.

## Cause
00.03.78 (385) was returned 2026-12-03 under Guideline 2.1 "Information
Needed" (review notes and screen recording missing). The bridge note
`pickle-bridge/inbox/2026-12-04-resub1204-review-notes.md` asked two facts.

## Result
- Pen edit mode is not in 385: only `PencilStrokeClassificationPolicy` (package)
  exists; no Pencil capture view under `ios/Taption/`.
- A sample is bundled: `ios/Taption/Resources/HelpSample/finalier_sample_{en,ko}_{16x9,9x16}.mp4`
  plus two reference SRTs. It opens through the Help tutorial
  (`ContentViewModel+HelpPractice.swift`), not through the Import picker.
- Draft note errors found: "No data collection" (385 sends consented problem
  reports to PostHog), "pick the bundled sample clip" via Import, "onboarding".
- Reply appended to the bridge note; left in `inbox/` (no commit approval yet).

## W14 facts
- `.claude/worktrees/affectionate-albattani-cd7a34` no longer exists. Branch
  `claude/affectionate-albattani-cd7a34` holds two CANVENC1201 commits
  (`ed5779525`, `13dfc9911`); main has the same subjects as `f22b9e010`,
  `345f02ede` (33 files each, 16 differing changed lines).
- `/Volumes/QUEHDR1125/wt/design-raycast`: HEAD `fc2f8baae` is in main; its five
  modified files are byte-identical to main; its untracked `DESIGN.md`
  (2026-11-30) differs from main's newer one.

## Remaining gates
Owner: screen recording on the iPad, final note text, resubmission; choices
W8, W13, W14, second backup; relay inputs W9.

## Second backup copy (2026-12-04)
`/Volumes/TaptionScratch2/FINBAK1201` copied with `rsync -a` to
`~/Documents/FINALiER-Backups/FINBAK1201` (3.0 GB). SHA-256 of all 12,556
files listed on both sides; the two lists are identical (`cmp`). The original
was not changed.

## Owner decisions 2026-12-05 ("1-a, 2-b, 3-a, 4-a, 5-a")

### 1-a Bridge reply
Local main `b767f9a6b` (only the bridge note, moved to `done/`). The same
change sits on `origin/claude/project-thread-pfmnty` on top of `upstream/main`
because local main also carries another session's unpushed commit `89e3394c6`.
Opening the pull request was refused by the permission classifier; main on
GitHub does not have the reply yet.

### 4-a Worktree and branches
`/Volumes/QUEHDR1125/wt/design-raycast` no longer existed and was not in
`git worktree list`. Deleted local branches `design/finalier-raycast`
(`fc2f8baae`) and `claude/affectionate-albattani-cd7a34` (`13dfc9911`).

### 2-b Diagnostics names (W8), not committed
- Cause: the public name is FINALiER but the log export said `TaptionLogs`.
- Change: `TaptionDiagnosticsLogPackage.swift` writes `FINALiERLogs-<time>.txt.gz`
  into iCloud Drive > FINALiER > `FINALiERLogs`; `isLogPackageFileName` accepts
  the old `TaptionLogs-` prefix so old packages are still pruned. Two strings in
  `Language/screens/settings.json` and `AppUIStrings.swift`; generated resources
  rewritten with `build_localization.py write` (check passes).
  `run_video_analysis_device_test.sh` and the `taption-validate-change` find
  command accept both names. The old iCloud folder is not moved or deleted.
- Not changed on purpose: Test Console copy (DEBUG, names the real test host
  and its bundle ID), `Taption-proprietary` license ids (validated by
  `SubtitleBoundaryMLPModel`), catalog issuer `"Taption"`, tmp prefix
  `TaptionFinalCutExport-`. `inventory_app_brand.py --check`: 27 → 18, exit 1.
- Acceptance: a new package is named `FINALiERLogs-…`; the export folder is
  `FINALiERLogs`; ten old-name packages plus one new one prune to six with both
  names present; Korean string reads `FINALiERLogs`.

### 3-a Help wording (W13), not committed
Appended to `help-subtitle-editing-slide-1` (`eng`, `kor`; `source` key
unchanged). Korean uses the app's own name 타자 효과 (the menu says
"타자 효과 넣기"), not "자모 타이핑 효과".

### Evidence
See "Test runs" below.

## Test runs (2026-12-05, iPad simulator `SPKLAN1128-iPad`, shared lane `/Volumes/TaptionScratch2/RVNOTE1202/dd`, under `build_lock.sh`)
- `sim1` (`sim1.log`, `sim1.xcresult`): `AutomationLoggerTests`,
  `AppForegroundStateTests`, `HelpContentTests`,
  `TaptionTemporaryWorkspaceTests`, `BugReportShareTests`: 111 tests in 5
  suites passed.
- `sim1neg` (`sim1neg.log`): with the old-prefix check removed from
  `isLogPackageFileName`, `makePackagePrunesOldLogPackagesToRetainedCount()`
  failed (count and old-name expectations). The fixed file was restored and
  its SHA-256 checked (`fixed.sha`).
- `python3 -m unittest test_analyze_video_analysis_device_test`: 23 passed.
- `build_localization.py check`: passes.

## Remaining gates
- Not committed: the W8/W13 source, tests, catalogs, `ACTION_ITEMS.md`.
- Not run: the full unit suite, the Release stack gate, any device check. The
  new names are unproven on a device until the next candidate is installed.
- GitHub main lacks the bridge reply until the branch is merged.
