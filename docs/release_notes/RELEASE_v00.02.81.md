# Taption 00.02.81 (285)

- Release app version: `00.02.81`
- Document version: `00.02.81-ios`
- App build number: `285`
- Requests: `QUE005F326`, `QUE005F327`, `IPD005V328`.
- Candidate source: the local candidate commit recorded in `ios/Reports/IPD005V328/candidate.json` and the app's generated `TaptionBuildProvenance.plist`. Later evidence-only commits are separate from the installed app source.

## Changes

- Persist explicit queue cancellation in a small per-job presentation record, separately from late queue snapshots. Cancelled jobs stay stopped/hidden after process restoration; completed results and native projects are retained.
- Release foreground Home/menu locks when the queue is dismissed while keeping execution/mutation admission locked until cleanup completes. Reject hidden/stale foreground preview, import, collection-open and reanalysis callbacks; avoid reporting normal cancellation as a failure.
- Add Remove All using the existing Special button style. Stop and preserve the preceding job/results before publishing an empty queue; external publication errors do not redisplay removed cards.
- Ask which incoming extension to add when filename stems match. Keep existing cards and validated proxy/original links. Do not silently exclude MP4. Continue with the existing source-identity duplicate confirmation after extension selection.
- Add focused regressions for cancellation/recreation, stale callbacks, extension choice and Remove All; update authored English/Korean copy and feature ownership.

## Evidence status

- Pre-cut generic iOS build-for-testing passed exit0/errors0 on Xcode27 with the required Swift5/Lifetimes/sandbox/regex/index flags. This compiles app and test targets; it executed no named tests. Exact frozen source and diagnostic artifacts are under `ios/Reports/QUE005F326/`.
- Pre-cut localization, documentation, diff and path allowlist checks passed. Temporary trace scan0. Read-only review findings were repaired before the successful frozen build.
- Candidate version static agreement, exact focused-test execution, signature/build, physical installation and version/full-source readback are pending in `ios/Reports/IPD005V328/` and the candidate handoff.
- Physical scope: two videos from the connected iPad SD card, LRF/MP4 choice, queue execution/cancel/Remove All, process restart and the eight reported main menus. Source-media and existing results are preserved; pipeline output/alpha/hash proof is recorded only where actually executed.
- OPEN: actual changed-menu and extension-sheet interaction, cancellation during real recognition/export and cold restore under this candidate. Runner completion alone does not prove these gates.
- Existing gates remain separate: 21 real camera MP4, AUDI_A6, long Photos, professional-editor roundtrip, owner listening/touch, iPhone18, resource/frame budgets and Help capture. iPhone11 remains deferred.
- New TestFlight/App Store delivery is outside this installation/test cycle. Previous284 distribution evidence remains in Git history and its reports.
