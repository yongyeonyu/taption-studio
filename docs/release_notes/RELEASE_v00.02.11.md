# Taption 00.02.11 (213)

- Release app version: `00.02.11`
- Document version: `00.02.11-ios`
- App build number: `213`
- Request: `REL909A002`, main commit/push and Internal TestFlight upload.
- Candidate source: the main candidate commit containing the current timeline and
  edit-synchronization changes; exact SHA is recorded after commit.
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

- Pre-cut focused source evidence is preserved under `ios/Reports/`, including
  the overview regression and TMP908P001 reorder/coordinator/content results.
- Version agreement and the candidate-specific focused tests, serialized Release
  archive, export, upload, processing and Internal-group readback are recorded
  after the 213 candidate is produced.
- TestFlight-client installation/readback, launch, physical touch/render and
  performance remain separate gates and are not implied by this release note.
