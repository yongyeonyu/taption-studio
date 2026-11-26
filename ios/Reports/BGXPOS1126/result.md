# BGXPOS1126 — completed-export chip, problem report via PostHog

Request (2026-11-26): "오른쪽 상단에 완료 100%는 계속 떠있는데? 그리고 문제 신고
Posthog로 변경해줘. 업로드 기능은 숨기고 이메일로 보내는 건 삭제".

## 1. "완료 100%" chip stays in the top right

Cause: `BackgroundBurnedExportStatusView` showed the chip for any terminal job
while `coordinator.resultURL != nil`. A completed result keeps its file, and
launch recovery reloads the newest completed result, so the chip stayed until
the user deleted the video.

Solution: `BackgroundBurnedExportCoordinator.showsStatusChip`. A completed
export shows the chip only while its video is neither in Photos nor
acknowledged. Closing the detail sheet for that job acknowledges it (in
memory). A result kept in the app is still offered for save or delete at the
next export. Running, paused, failed, stopping and preparing jobs are unchanged.

Tests (`BackgroundBurnedExportPauseAndUnsavedResultTests`):
`keptResultChipLeavesAfterItsDetailSheetClosesAndStaysOfferedAtTheNextExport()`
and `resultSavedToPhotosShowsNoChip()`. Both fail under the old rule
(`resultURL != nil` shows the chip).

Limits:
- Acknowledgement is not persisted. After a relaunch, an unsaved kept result
  shows its chip again until the sheet is closed once. A result saved to Photos
  never shows it again.

## 2. Problem report goes to PostHog; upload hidden; email removed

- Send: `BugReportPostHogSender` posts one `bug_report_submitted` event to
  `https://us.i.posthog.com/i/v0/e/` (project 737239, public `phc_` key, read
  from the PostHog project on 2026-11-26).
  - Each report gets a fresh random `distinct_id` and
    `$process_person_profile=false`.
  - Properties: `report_text`, which is the same sanitized text Review shows,
    bounded to 600 KB as header plus newest lines; `report_truncated`; app,
    build, OS, device model, locale and free disk.
  - The success alert shows the report ID for deletion requests.
  - On failure the alert says nothing was sent, and the user can choose Share
    File.
- UI:
  - The Settings row now has one "Report / 신고하기" button.
  - The consent popup keeps Cancel and Share File; "Open Mail" became "Send / 보내기".
  - The iCloud "Upload" button is removed from the row. Its callback stays
    wired, so it can come back.
- Removed: `BugReportShareSheetPresenter.swift` (MessageUI), the
  `supportBccAddress` constant, and the Open Mail, Mail-unavailable and `/`
  separator strings.
- Copy: `settingsBugReportDetail`, `bugReportConsentDetail` and the Help
  privacy slide 8 now describe PostHog, the random report ID, possible IP
  recording and deletion by report ID. There are 4 new keys. English and Korean
  are authored, and `build_localization.py check` passes.
- `PrivacyInfo.xcprivacy` now declares Crash Data, Performance Data and Other
  Diagnostic Data: not linked, not tracking, App Functionality.
- Tests (`BugReportShareTests`):
  - request shape, anonymous ID, report ID returned;
  - a distinct ID per report;
  - non-2xx throws;
  - oversize bounding.
  The mail source-text test is replaced. UI tests now expect `report_problem.send`
  and an absent `send_logs`. The `send_logs` entry is removed from the QE
  surface matrix. The KPD070 audit now asserts that upload is hidden.
- Docs: `docs/project_reference/boundaries/project-storage.md`.

## Evidence

- Simulator focused run, 2026-11-26, iPad Pro 13-inch (M4) sim on iOS 27.0
  (run-owned, deleted afterwards), Debug, `run_sim.sh`:
  - `sim.xcresult` Passed: 51/51 tests, 0 failed, 0 skipped.
  - Requested suites and test counts: BugReportShareTests 15,
    BackgroundBurnedExportPauseAndUnsavedResultTests 13,
    BackgroundBurnedExportCoordinatorTests 10, SubtitleLearningEntryPointTests 10,
    UXDC4SettingsCompactWidthTests 3.
  - Load average was about 66–75 during the run.
  - Run 1 (`sim-run1-missing-input.log`) did not reach the tests. The RB-003
    session deleted its harness file mid-build.
- `build_localization.py check` passes. `plutil -lint PrivacyInfo.xcprivacy` is OK.
- UI tests, 2026-11-26. iPad Pro 13-inch (M4) simulator on iOS 27.0, run-owned
  and deleted afterwards. Script: `run_ui.sh`.
  - Run 1 (`ui-run1-runner-abrt.*`): the runner aborted 90 s into its
    preparation at load 80–147, and 0 tests ran. This is a harness result, not
    a product verdict.
  - Run 2 (`ui.xcresult`): Passed, 2 of 2.
    - `BugReportConsentUITests/testReportCanBeReviewedAndIsGatedByConsent()`:
      Send and Share File stay disabled until consent, and Upload is absent.
    - `QESurfaceMatrixUITests/testQESurfaceAutomationRoutesExposeStableSelectors()`.
- Not run: the KPD070 audit (physical-device test).
- iPad Pro 12.9 (6th gen) `00008112-000964980E45401E`, 2026-11-25T23:1xZ:
  - The Debug `-O` app was built from the dirty tree on HEAD `9584c9a8d`. It
    is not a candidate, although it carries the label 00.03.66 (372)
    (`device-build.log`).
  - It was installed over the existing FINALiER, with rc=0
    (`device-install.log`). Readback: com.taption.studio 00.03.66 372.
  - It launched (`device-launch.log`). The launch screenshot
    `ipad-01-launch.png` shows no top-bar export chip. That is one static
    frame, not the PV-003 export flow.
  - User data was not written; the backup is QCP1125S03 at 14:58Z.
  - Owner-finger Send at 2026-11-26 09:09 KST. The success alert showed
    report ID `790C4542-935C-4C24-BBE6-9ACADDA675E5`. The owner's screenshot
    shows the Report row with only "신고하기"; Upload is absent.
  - PostHog readback (`execute-sql`, project 737239) found one
    `bug_report_submitted` event, 2026-11-26T00:08:57Z.
    - `distinct_id` equals the shown report ID.
    - 00.03.66 / 372, model "iPad", OS 27.3.
    - `report_byte_count` 260,684, equal to the received text length;
      `report_truncated` false; `$process_person_profile` false.
    - `$ip` is recorded, because the project's Anonymize IPs is off. The copy
      already says the IP may be recorded.
  - Not observed: the airplane-mode failure alert. This was also a Debug build,
    not a candidate.

## Remaining gates

- App Store Connect privacy label: diagnostics are now collected (crash,
  performance, other diagnostic data; not linked to identity). The live answer
  "Data Not Collected", if set, must change before the next submission. This
  is an owner action (PV-004).
- The public privacy page `https://bokkiyaw.com/finalier/privacy/` (W4 drafts)
  must say the same as Help slide 8.
- PostHog project setting "Anonymize IPs" is off. Turning it on matches the
  copy better. That is an account change, and only with the owner's yes.
- `bugReportScreenRecordingGuidance` still says to send a screen recording
  "together with this report". PostHog cannot carry one. Owner decision on the
  wording.
- Physical: one real Send from the iPad, with the event read back in PostHog,
  plus the chip behavior after an export (PV-003).
- Not committed.
