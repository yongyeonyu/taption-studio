# Taption 00.02.97 (301)

- Release app version: `00.02.97`
- Document version: `00.02.97-ios`
- App build number: `301`
- Request: `REL007T365`.
- Source: freeze the reviewed local-project deletion fix from a3ba1d3db and cut this candidate immediately before the authorized TestFlight cycle. The exact clean candidate SHA is recorded in Reports/REL007T365/candidate-301.json and checked against archive/IPA provenance. Later documentation commits are separate.
- Delivery: the owner explicitly authorized main commit/push, clean state and TestFlight Internal upload.

## Changes

- Keep recent project entries when local project deletion cannot traverse the project folder. Only explicit missing-file errors permit removal of an already missing entry.
- Preserve project files on access denial and allow deletion to be retried after access is restored.

## Evidence status

- REV007M364 reviewed deletion transactions, path ownership, original/export preservation, recent-list publication and subtitle defaults. One P2 fixed. Existing-source extracted before/after permission probes and six exact Simulator tests passed; failures/skips/missing selectors were zero. These behavior tests precede this version-only cut and their unchanged source hashes are retained.
- Clean candidate source4796d36adf4ae8e0206af0d5cd1dca8201907380 committed and pushed. Exact versionMatchesCurrentReleaseCheckpoint()1/1 passed, failed/skipped/missing0 and zero-execution gate passed.
- Canonical archive/export and upload exited0. Archive and IPA both report00.02.97/301 and the exact candidate SHA; deep signature verification, GPU entitlement and Internal-only export passed. All7 frozen app/test inputs remained unchanged. Reports/REL007T365/artifact-admission-301.json.
- ASC build0ede55b3-c025-4a66-9601-08080479b972 is VALID/INTERNAL_ONLY, included in the Internal group with1 designated tester and IN_BETA_TESTING state. Authored ko/en-US notes readback passed. API evidence is separate from browser and TestFlight client observation. Reports/REL007T365/delivery-verdict-301.json.

## Separate unproved gates

- Candidate301 physical installation, installed runtime SHA, actual deletion UI and TestFlight client installation remain unproved until observed. Earlier300 device evidence does not establish this patch's behavior.
- External Files/iPhone UI, real-project subtitle export, speech input failure, whole-background0/2 and listening remain independent pending work.
