# Taption 00.02.11 (213)

- Release app version: `00.02.11`
- Document version: `00.02.11-ios`
- App build number: `213`
- Request: `REL909A002`, main commit/push and Internal TestFlight upload.
- Candidate source: `39ac6e41019301d9e4de5b5545eb51571527fb94`.
- The shipping app remains on the sealed 1.3.3 cut-analysis runtime. The separate
  1.3.4 candidate artifact remains preserved and is not silently connected here.
- This is a distribution checkpoint, not completion of the remaining physical,
  audio/waveform, Help-variant or thermal gates.

## Changes

- Overview clip-edit highlighting now uses the destination total for the terminal
  frame, with a regression covering a 1,288-clip deletion projection.
- Clip reorder preview publishes the destination frame map synchronously for
  live presentation and restores the original map on cancel/confirm handoff.
- Existing cut-analysis 1.3.4 candidate artifacts and the 1.3.3 sealed runtime
  remain unchanged.

## Evidence status

- Version contract: `00.02.11` / `213` agrees across source, project settings and
  the four checkpoint literals; the focused version test passed.
- Focused candidate tests: `ios/Reports/REL909A002-focused-r2.xcresult`, 59
  executed / 59 passed / 0 failed / 0 skipped, exit 0.
- Archive: `ios/Reports/REL909A002/Taption.xcarchive`, `ARCHIVE SUCCEEDED`;
  archive provenance records the candidate SHA above and `main@39ac6e410193`.
- Export: `ios/Reports/REL909A002/export/Taption.ipa`, `EXPORT SUCCEEDED`;
  SHA-256 `98631d545f49c3b2f10910194e1cd1d87b779027908fb58c7ed651578e9b34f6`.
- App Store Connect: build UUID
  `fd5f1aa1-f7bd-48cb-99f5-f32a335afa03`, processing `VALID`, audience
  `INTERNAL_ONLY`, internal state `IN_BETA_TESTING`; API readback confirms the
  build is in the `Internal` group.
- The current `validate_version.sh` invocation is structurally blocked by the
  preserved nested 1.3.4 candidate `Package.swift`; the version contract was
  validated with only that candidate manifest temporarily hidden, then the
  artifact was restored unchanged.
- TestFlight-client installation/readback, launch, physical touch/render and
  performance remain separate gates and are not implied by this release note.
