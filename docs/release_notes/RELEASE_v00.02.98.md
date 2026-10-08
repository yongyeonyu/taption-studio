# Taption 00.02.98 (302)

- Release app version: `00.02.98`
- Document version: `00.02.98-ios`
- App build number: `302`
- Request: `REL008T367`.
- Source: reviewed refactor da15be2f9, followed by this version-only candidate cut. The exact clean candidate SHA is recorded in Reports/REL008T367/candidate-302.json and must match archive/IPA provenance. Later evidence-only commits are separate.
- Delivery: the owner explicitly authorized main commit/push, clean state and TestFlight Internal upload.

## Changes

- Separate queue deletion state, authorized path recovery, snapshot validation, artifact file operations and cold-process recovery into focused owners.
- Preserve existing project formats, original-media protection, failed-deletion retry and explicit queue-resume behavior. No new user-facing feature is introduced.

## Evidence status

- REF008Q366: exact61 Simulator selectors and87 parameter cases passed, failed/skipped/missing0. Coverage includes protected originals, permission rejection, partial deletion/retry, legacy records, external path recovery, output collisions and cold recovery across every queue phase. Source hashes match the reviewed refactor.
- Static candidate validation, exact version checkpoint execution, clean source commit, archive/export/signature/provenance, upload and App Store Internal readback are pending this delivery cycle and will be recorded separately.

## Separate unproved gates

- Candidate302 physical installation, installed runtime SHA, actual deletion UI and TestFlight client installation remain unproved until observed.
- External Files/iPhone UI, real-project subtitle export, speech input failure, whole-background0/2 and listening remain independent pending work.
