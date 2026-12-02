# RVNOTE1202 — App Review notes describe the current problem-report route

## Cause

`AppStoreProductPageCopy.reviewNotes` still said diagnostics leave the device
only when the user "chooses to email a problem report or save a log package to
their own iCloud Drive". Since `BGXPOS1126` the report goes to PostHog under a
random report ID, the email route is gone and the iCloud upload is hidden in
Release. The Help fallback text (`HelpContent.swift`, slide 8) had the same old
email wording; the shipping catalog (`Language/screens/help.json`) was already
correct.

## Solution

- `AppStoreProductPageCopy.swift`: the last review-notes line now describes the
  sanitized text report under a random, unlinked report ID, or a file the user
  shares.
- `HelpContent.swift`: the slide-8 fallback now equals the catalog's English
  text. No test: the fallback list is private and used only when the catalog
  fails to load.
- `AppStoreProductPageCopyTests.reviewNotesExplainExportAndPrivacyBoundaries()`
  asserts no "email", no "iCloud", and the random-ID sentence.

## Acceptance criteria

The notes test passes with the fix and fails without it.

## Evidence (simulator E71E995E, iOS, Debug, load 12–54, `run.sh`)

- `withfix.xcresult`: `AppStoreProductPageCopyTests` 5/5 passed.
- `fixoff.xcresult` (old line restored for the run): the same test failed at
  `AppStoreProductPageCopyTests.swift:68`, `:69`, `:70` (3 issues). The fixed
  line was put back afterwards (checked with `grep`).

## App Store Connect

- `PATCH /v1/appStoreReviewDetails/7fef0d76-…` with the notes alone was refused
  (409: contact first/last name, email and phone are required in the same
  request; `ios/Reports/FREREL1201/review_notes_set.json`). Nothing was written.
  The full notes text is in `ios/Reports/FREREL1201/owner_asc_sheet.md` for the
  owner to paste with the contact details.

## Remaining gates

- Owner: enter review contact + notes, and the other declarations
  (`owner_asc_sheet.md`).
- The live privacy page `https://bokkiyaw.com/privacy/studio/` still describes
  the email route (W7); its source is in `~/Documents/bokkiyaw-site`, deploy is
  the owner's.
- The 384 binary carries the old review-notes string only as metadata source;
  the notes typed into App Store Connect are what review reads, so no new build
  is needed for this.
