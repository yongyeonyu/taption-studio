# Taption 00.02.56 (260)

- Release app version: `00.02.56`
- Document version: `00.02.56-ios`
- App build number: `260`
- Delivery request: `IPD002V284`; physical iPad XCUITest of the current queue/menu changes. Development candidate; TestFlight distribution is not part of this cycle.
- Source: exact clean candidate revision is recorded after commit in `ios/Reports/IPD002V284/candidate-source.json`. Installed 259 and distributed 257 remain separate evidence.

## Changes

- Suspend existing video/window gesture ownership while either file or queue-source import menu is presented. Restore it when the menu closes.
- Preserve queue state, document selection and playback state during outside-menu dismissal.
- Extend owned UI tests with a real player dismissal control, actual subtitle-row taps and iPad landscape/portrait/landscape restoration. Distinguish popup stroke AX bounds and exercise existing narrow horizontal scroll controls.
- Retain the prior owned atomic-staging checkpoint correction and original media/output contracts.

## Evidence status

- Simulator menu regression: exact two selectors 2/2 PASS; real-player variant 1/1 PASS, missing 0. See `ios/Reports/UIX001V280/verdict.json`.
- iPad simulator rotation/collapse: exact selector 1/1 PASS, six restore cycles, missing 0. See `ios/Reports/SEQ001V278/ipad-rotation-next-verdict.json`.
- Physical 260 build/signing, install/full SHA readback and XCUITest: OPEN until completed and recorded in `ios/Reports/IPD002V284/`.
- Previous 258 original queue ended with completed13/noSpeech2/failed5. Fresh device queue is read separately before mutation; prior JSON is not injected into the app.
- OPEN: original failed-five retry, external destination bytes/source hashes,0085 language/listening,reopen/background expiration,memory/thermal,240Hz/120Hz and existing physical editing gates. iPhone-only work is deferred by owner request.
- App Store state:260 not uploaded; distribution is not validated in this cycle.
