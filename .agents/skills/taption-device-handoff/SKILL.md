---
name: taption-device-handoff
description: Run or audit the KPD-to-Dex Taption physical-device verification workflow. Use for KPD/Dex handoffs, version-bump install cycles, connected-iPad validation, handoff folders, pending tests, screenshot requests, last-tested SHA handling, or physical PASS/FAIL classification.
---

# Run the Taption device handoff

## Load the live contract

Read `DEX_HANDOFF_PROTOCOL.md` completely. It is authoritative. Then read only
the current operational message and applicable lane details in
`DEX_HANDOFF_PROMPT.md`, the matching release note, and live files under
`handoff/`.

## Preserve lane ownership

- KPD implements, commits and pushes from the main worktree.
- Dex validates from `/Users/u_mo_c/Documents/taption-dex`.
- Dex never edits, commits or pushes source.
- Neither lane cleans or changes the other worktree.
- Use `handoff/<version>-<build>-<UTC>/` for Dex evidence.

If acting as Dex and source changes are required, return the defect to KPD.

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
- Keep adequate disk headroom and clean only the current lane's build output.
- Use canonical repository device scripts.
- Record build, install and bundle version/build readback separately.
- Write `handoff/.last_tested_sha` only after install, readback and a completed
  verification verdict.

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
- add the dated KPD→Dex message;
- clean only the current lane's scratch and DerivedData.

When entering a lane:

1. restore status, HEAD, `origin/main`, live app version and installed-device
   readback as separate facts;
2. read immediate directives, newest completed handoff summary and current
   KPD→Dex message in that order;
3. apply the version-label rule before build or install;
4. resume only unfinished gates.

Do not create a self-running polling loop or recurring coordination machinery.
If another lane is silent, inspect process, lock and file modification state,
then send a concrete fact-based resume message instead of a generic status ping.
