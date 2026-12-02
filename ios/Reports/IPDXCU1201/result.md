# IPDXCU1201 — physical XCUITest pass on the wired iPad (Taption Tests host)

Device: iPad Pro 12.9 (6th gen) `00008112-000964980E45401E`. Host
`com.taption.studio.tests`; the owner's FINALiER (`com.taption.studio`
00.03.77 (383)) was not launched, installed over or read.

## Build

- Attempt 1 (14:08Z): stopped by the script's disk guard; `QUEHDR1125` fell
  under 3 GB. Lane moved to `/Volumes/TaptionScratch2/IPDXCU1201/dd`.
- Attempt 2 (15:44Z): link failed, `ld: relocation … is not supported` in
  `Taption.build/…/VoiceInputLiveVADCapture.o`; `otool -r` showed every
  relocation zeroed (damaged write, not source).
- Attempt 3 (17:04Z): `ld` crashed (SIGTRAP in
  `ObjectFileParser::addAtomsForSection`, `~/Library/Logs/DiagnosticReports/ld-2026-12-02-021645.ips`).
  `ld -r` over all 1,049 `Taption Tests.build` objects found one more damaged
  object, `TimelinePlayheadOverlayComponents.o`; all `Taption.build` objects
  passed.
- Attempt 4 (17:35Z, load 13–39): **TEST BUILD SUCCEEDED** after removing only
  the two damaged objects (output of this run).
- Suspected cause (not proved): the lane is an HFS+ sparse bundle on an external
  HDD (`/Volumes/외장형HDD/Taption Down/TaptionScratch2.sparsebundle`) written
  under load 90–290; two silent object corruptions in one build.

## Tests: NOT RUN — unmet precondition

- `known.xcresult` (8 selectors) and `basic.xcresult` (12 selectors): the
  runner stopped with "Timed out while enabling automation mode"; 0 tests
  executed in each.
- Screen at 17:39Z (`ipad-passcode-sheet.png`): "'XCTest' 앱을 사용하려면
  iPad 암호 입력 — Enable UI Automation". Only the owner may enter the
  passcode; the sheet was left on screen.
- Classification: harness precondition, not a product verdict.

## Rerun after the owner enters the passcode (no rebuild needed)

    zsh ios/Reports/IPDXCU1201/run.sh test known2 <the 8 selectors in run.sh>
    zsh ios/Reports/IPDXCU1201/run.sh test basic2 <the 12 selectors in run.sh>

Or simply `run.sh all` (rebuild is incremental, about 2 minutes).

## Rerun 2026-12-01 18:42–18:45Z (`rerun-1202.out`)

Build succeeded incrementally; both groups ran **0 tests**: "Timed out while
enabling automation mode" (`known.log`, `basic.log`). The passcode sheet is
still unanswered. Not a pass; the gate stays with the owner.

## Rerun 2026-12-01 19:10–19:13Z (`rerun-1202b.out`)

Same result: build succeeded, 0 tests executed, "Timed out while enabling
automation mode". The passcode sheet is still unanswered.
