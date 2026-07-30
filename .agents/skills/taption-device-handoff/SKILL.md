---
name: taption-device-handoff
description: Run or audit the KPD-to-Dex Taption physical-device verification workflow. Use for KPD/Dex handoffs, version-bump install cycles, connected-iPad validation, handoff folders, pending tests, screenshot requests, last-tested SHA handling, or physical PASS/FAIL classification.
---

# Run the Taption device handoff

## Load current facts

Read only the live owners needed for the cycle:

1. `KPD_OWNER_DIRECTIVES.md` for immediate work and post-bump label risk;
2. the release note matching `AppVersion.current`;
3. `handoff/pending-tests.md` and `handoff/screenshot-requests.md`;
4. the newest relevant completed `handoff/<version>-<build>-<UTC>/summary.md`.

The skill is the sole reusable KPD/Dex protocol. Do not create a separate
protocol, dated agent prompt, per-chat handoff or completed-item ledger.

## Preserve lane ownership

- KPD implements, commits and pushes from the main worktree.
- Dex validates from `/Users/u_mo_c/Documents/taption-dex`.
- Dex never edits, commits or pushes source.
- Neither lane cleans or changes the other worktree.
- Use `handoff/<version>-<build>-<UTC>/` for Dex evidence.
- Re-read files immediately before using them; the main worktree may change
  while Dex is validating.

If acting as Dex and source changes are required, return the defect to KPD.

## Use live files as channels

- `KPD_OWNER_DIRECTIVES.md`: immediate shift work, owner decisions and label
  risk. Delete completed rows when their implementation lands.
- Matching release note: candidate changes and required evidence.
- `handoff/pending-tests.md`: unproved automated gates. KPD adds rows; Dex
  deletes only classified rows.
- `handoff/screenshot-requests.md`: unproved visual gates. Delete only
  classified rows and record an unreachable precondition.
- Cycle directory: raw evidence and classifications. Write `summary.md` last;
  its appearance marks cycle completion.
- `handoff/.last_tested_sha`: Dex-only completed-candidate stamp. Never use it
  as a heartbeat or build-success marker.

## Admit only a valid candidate

1. Fetch `origin/main` without changing the KPD worktree.
2. Verify the exact candidate SHA and clean Dex worktree.
3. Confirm the candidate HEAD itself is a complete version-bump commit.
4. Run `ios/Scripts/validate_version.sh`.
5. If code exists after the bump, wait for the next bump; do not install it
   under the old label.
6. Resolve the current device dynamically; do not hard-code a device ID.

A non-bump commit receives fetch-only handling and no install, summary or
`.last_tested_sha` change.

## Build, install and read back

- Serialize the build with `ios/Scripts/build_lock.sh`.
- Let the owner-aware lock reclaim dead owners; never replace it with a bare
  directory lock.
- Keep adequate disk headroom and clean only the current lane's build output.
  On ENOSPC, remove the current lane's build/DerivedData and scratch output
  before considering any other lane.
- Use canonical repository device scripts.
- Record build, install and bundle version/build readback separately.
- Write `handoff/.last_tested_sha` only after install, readback and a completed
  verification verdict.
- Representative 30-minute media is ignored by Git and may need to be copied
  into the Dex checkout before an interaction run.

## Execute the requested gates

- Take the gate list from the matching release note,
  `handoff/pending-tests.md`, and `handoff/screenshot-requests.md`.
- Preserve exact selector parentheses and prove executed counts from xcresult.
- Run source-scanning suites on the simulator lane.
- Use representative physical media/subtitles for interaction conclusions.
- Capture screen sequences or recordings for motion; a static screenshot is
  insufficient.
- Compare failures against a same-revision baseline.

Classify each gate as product PASS/FAIL, harness/precondition failure, or
unproved. Never turn zero tests, an interrupted build or a runner bootstrap
failure into a product verdict.

## Close the cycle

1. Save raw artifacts and concise classifications in the cycle directory.
2. Remove only completed rows from pending-test and screenshot queues.
3. Write `summary.md` last.
4. Update `.last_tested_sha` only when the protocol conditions are satisfied.
5. Report code/build, install, readback, automated execution and physical
   observation as separate facts.

## Change shifts

Before leaving a lane:

- commit authorized finished implementation or record exact dirty files in
  `KPD_OWNER_DIRECTIVES.md`;
- update immediate work and post-bump label risk;
- update only the applicable pending-test or screenshot queue;
- clean only the current lane's scratch and DerivedData.

When entering a lane:

1. restore status, HEAD, `origin/main`, live app version and installed-device
   readback as separate facts;
2. read immediate directives, the candidate release note, pending queues and
   newest completed handoff summary in that order;
3. apply the version-label rule before build or install;
4. resume only unfinished gates.

Do not create a self-running polling loop or recurring coordination machinery.
If another lane is silent, inspect process, lock and file modification state,
then send a concrete fact-based resume message instead of a generic status ping.
