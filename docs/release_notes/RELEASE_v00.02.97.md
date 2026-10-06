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
- Candidate version checkpoint, clean-source archive/export, signatures, GPU entitlement, embedded version/build/SHA, upload and ASC Internal processing/readback are pending this cycle.

## Separate unproved gates

- Candidate301 physical installation, installed runtime SHA, actual deletion UI and TestFlight client installation remain unproved until observed. Earlier300 device evidence does not establish this patch's behavior.
- External Files/iPhone UI, real-project subtitle export, speech input failure, whole-background0/2 and listening remain independent pending work.
