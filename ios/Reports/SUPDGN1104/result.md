# SUPDGN1104 — FEAT-012 consented support diagnostics

## Cause

The consented Mail report already existed (`TaptionExternalBugReportPackageBuilder`). Against FEAT-012 it lacked:
commit SHA, model versions, thermal and Low Power state, count/hash project structure, a way to read the
report before consenting, and any route on a device with no Mail account.

## Solution

- `BugReportSupportSnapshot`: count/hash project facts, model versions, resource state. Schema is now
  `taption.external-support.v2`.
- `makeReportText`: the package text in memory. Settings shows it for review and writes no file. The file is built on continue, so it can hold newer events; the copy says so.
- `Share File` beside `Open Mail`; both need the unchecked consent box. The temporary file is removed when
  the sheet closes, with the existing 24-hour cleanup behind it.
- Copy in en/ko. It states there is no server, so a sent report is deleted by asking the recipient.

## Acceptance criteria

- Review text matches the package text apart from live disk totals, and creates no file.
- Report contains no project name, subtitle text or email address.
- Share File and Open Mail stay disabled until consent.

## Not in scope

Server upload, upload cancellation and server retention: there is no server. These stay open in FEAT-012.

## Evidence

- iPad 11 simulator, `final.xcresult`: `BugReportShareTests` 12 of 12 and
  `BugReportConsentUITests/testReportCanBeReviewedAndIsGatedByConsent` passed, all 13 listed in the xcresult.
- Screenshots seen: consent popup, review text, share sheet showing the 14 KB `.gz`.
- The first UI pass was false: it matched the Settings Close button. The test now requires the sheet's identifier,
  a frame, hit-testing, and its own close button.
- The first run after the rename left the report folder empty after the sheet closed. Older files from interrupted
  runs were also gone, so this does not isolate the removal path from launch cleanup.

## Not proved

Mail composer, a real share destination, Dark/Light on iPhone, any physical device. No server exists: upload cancellation and server retention stay open.
