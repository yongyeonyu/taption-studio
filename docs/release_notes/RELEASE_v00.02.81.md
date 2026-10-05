# Taption 00.02.81 (285)

- Release app version: `00.02.81`
- Document version: `00.02.81-ios`
- App build number: `285`
- Requests: `QUE005F326`, `QUE005F327`, `IPD005V328`.
- Original canonical candidate source: `6bc6316ae0c804e4166f5334cf4103f39fae5ae1`, recorded in `ios/Reports/IPD005V328/candidate.json` and that signed build's generated `TaptionBuildProvenance.plist`. Later test/document commits and the unit-installed host below are separate from that original installation.

## Changes

- Persist explicit queue cancellation in a small per-job presentation record, separately from late queue snapshots. Cancelled jobs stay stopped/hidden after process restoration; completed results and native projects are retained.
- Release foreground Home/menu locks when the queue is dismissed while keeping execution/mutation admission locked until cleanup completes. Reject hidden/stale foreground preview, import, collection-open and reanalysis callbacks; avoid reporting normal cancellation as a failure.
- Add Remove All using the existing Special button style. Stop and preserve the preceding job/results before publishing an empty queue; external publication errors do not redisplay removed cards.
- Ask which incoming extension to add when filename stems match. Keep existing cards and validated proxy/original links. Do not silently exclude MP4. Continue with the existing source-identity duplicate confirmation after extension selection.
- Add focused regressions for cancellation/recreation, stale callbacks, extension choice and Remove All; update authored English/Korean copy and feature ownership.

## Evidence status

- Pre-cut generic iOS build-for-testing passed exit0/errors0 on Xcode27 with the required Swift5/Lifetimes/sandbox/regex/index flags. This compiles app and test targets; it executed no named tests. Exact frozen source and diagnostic artifacts are under `ios/Reports/QUE005F326/`.
- Pre-cut localization, documentation, diff and path allowlist checks passed. Temporary trace scan0. Read-only review findings were repaired before the successful frozen build.
- Candidate version static agreement passed. Physical iPad focused regressions executed13/passed13/failed0/skipped0; all13 exact requested selectors, including `()`, match the xcresult. The separate zero-execution gate(min13) passed.
- Canonical Xcode27 device build, strict/deep signature verification, devicectl installation and launch passed. The installed app registry reads `com.taption.studio` / `00.02.81` / `285`. The signed bundle used for installation embeds the exact candidate SHA. Runtime Help's full-SHA readback remains OPEN.
- Physical UI r1 stopped before the requested RemoteControl test initialized: xcresult contains one runner error, passed0/failed1/skipped0, `Timed out while enabling automation mode`. The requested `RemoteControlUITests/testRemoteControlSession()` did not execute. The actual device screenshot shows the XCTest / Enable UI Automation passcode prompt. Human authentication on the iPad is required before retry; this is a device-automation prerequisite, not an app crash or an SD-video failure. The current RC command timed out; cached283 responses were not accepted as current execution.
- Follow-up `QUE005V329`: three new physical-device coordinator unit regressions passed3/failed0/skipped0 with every exact selector matched and zero gate(min3) PASS. Cancel/readd two MP4/LRF inputs, disk restoration/readd, retained cards and no automatic processing are covered. The same file is deliberately rejected during cancellation cleanup and accepted after cleanup. The one-second silent fixture does not establish SD-media, recognition or export behavior.
- Follow-up physical UI r2 reused the compiled runner but failed at automation initialization again; the RemoteControl selector did not execute. The owner replied that authentication is currently unavailable. No further UI retry is admitted until authentication changes; the actual UI gates remain OPEN.
- Unit-host caveat: the Taption unit scheme installs `com.taption.studio` as its host. The current registry label is285, with the test build provenance `27505b937541-dirty` and unchanged application implementation/resources. Restore a clean normal candidate and read its exact source before the next physical handoff. The historical canonical6bc installation is not a current full-SHA readback of this unit host.
- Physical scope: two videos from the connected iPad SD card, LRF/MP4 choice, queue execution/cancel/Remove All, process restart and the eight reported main menus. Source-media and existing results are preserved; pipeline output/alpha/hash proof is recorded only where actually executed.
- OPEN: actual changed-menu and extension-sheet interaction, cancellation during real recognition/export and cold restore under this candidate. Runner completion alone does not prove these gates.
- Existing gates remain separate: 21 real camera MP4, AUDI_A6, long Photos, professional-editor roundtrip, owner listening/touch, iPhone18, resource/frame budgets and Help capture. iPhone11 remains deferred.
- New TestFlight/App Store delivery is outside this installation/test cycle. Previous284 distribution evidence remains in Git history and its reports.
