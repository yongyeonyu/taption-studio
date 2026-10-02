# Taption 00.02.59 (263)

- Release app version: `00.02.59`
- Document version: `00.02.59-ios`
- App build number: `263`
- Delivery request: `ALL002E290` / `QUE003R291`; local main commit and iPad development install. Help, iPhone, push and TestFlight are deferred.
- Source: frozen candidate SHA recorded before device build in `ios/Reports/QUE003R291/candidate-source.json`.

## Changes

- Cold queue restoration always disarms automatic foreground resume and restores interrupted running work as paused. Explicit Resume captures current main settings; same-process system recovery remains automatic under the existing resource policy.
- Completed/archived cards, settings generations, stage proofs, reservations and retained outputs remain intact.
- Includes the prior current-main queue settings and shared file-menu style changes. No media, public API or native-project format change.

## Evidence status

- Source regression: paused/stopped cold-restore cases fail under the prior code and pass after the fix. Store/Coordinator suites:57 exact selectors executed/passed,0 failed/skipped; both new parameterized cases present. Evidence:QUE003R291/cold-restore-red/green.xcresult and selector readback.
- Prior262 simulator evidence:65 focused tests and1 version checkpoint PASS. Current263 versionMatchesCurrentReleaseCheckpoint() exact1/1 PASS; static version/document checks PASS. Current263 build/install/full SHA remain separate pending delivery gates.
- Actual262 LRF20 traversal and failed-only retry finished17 captioned/3 app-reported no-speech/0 failed. Successful18 records were unchanged by retry. This run contains several settings generations; the prior generic STT failures under cut-ON are not explained by a successful cut-OFF retry.
- Internal SRT20/MOV17 SHA/size, duration/frame/source-timebase and sampled Apple decoded alpha PASS. Strict SRT boundaries14/17 PASS;7 missing samples across3 movies are exact adjacent identical text, with no visible content change under the sparse renderer. Raw and visible-boundary evidence are retained inQUE002S289. External destination/original bytes and listening remain OPEN.
- Actual Files duplicate cancel/exclude preserve20 records; include adds one independent recovery-test item. Physical command runner r3 exact1 PASS; prior driver/AX failures remain distinct from app failures.
- Actual262 menu style/X close, independent scrolling, Korean key taps/Undo and one keyboard-preserving scrub observed. Full theme/layout/editing/performance matrices remain OPEN.
- Current263 physical termination/reopen/explicit Resume, paused/true physical recovery, older-job preservation,20min Photos,0085 original listening,AUDI_A6/B-frame smart cut, external storage,background expiration,peak memory/thermal and240Hz input/120Hz display remain separate gates. Source/build/install do not close them.
- App Store state:263 not uploaded; no push or TestFlight delivery in this cycle.
