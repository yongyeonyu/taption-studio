# IPHCRS1103 — Opening any media crashes 00.03.54 (360)

## Cause

Opening media enters the editor, which overflows the 1 MB device main stack in the Release build.
`Thread stack size exceeded` in all four iPhone 18 Pro Max logs from build 360 (2026-11-03 15:34:19 to 15:36:03; one kept here, `Taption-2026-11-03-153454.ips`).
The AnyView erasure in `ContentView` was Debug-only; Release kept the concrete type and this cycle's additions pushed it over.
The sample, Photos and Files all reach this editor. The simulator's 8 MB stack hid it, and no Release build ran on a device before the upload.

## Solution

`ContentView.stackErased()` erases each layer in every configuration.

## Acceptance

Opening media on an iPhone does not crash. Release keeps a measured margin under the device stack.

## Evidence

Fixed Release app on the owner's iPhone 18 Pro Max (iOS 27.2), local uncommitted source, Debug test runner:
- `HelpPracticeUITests/testAFirstStartGoesFromWelcomeToTheFirstRunSteps`: passed, no new crash log.
- `HelpPracticeUITests/testAStepPassesOnlyForTheAskedGesture`: passed.

Release app on the iPhone 18 Pro simulator, stack limit patched in the Mach-O:
- Before the fix, 1008 KB: crashed in `ContentView.editorCanvasView`.
- After the fix: 1008, 896 and 832 KB passed; 768 KB crashed. Peak is between 768 and 832 KB on this path, so margin is about 176-240 KB.
- Three earlier runs at 960, 896 and 832 KB hung at launch after a killed debugger. No verdict; 896 and 832 KB were rerun on a rebooted simulator.

## Not proved

- Photos and Files import had no automated run. Owner hand check on the same install: both normal.
- iPad, iPhone 11 Pro: no run of the fix. iPad 360 was not observed.
- Deeper editor paths than the first-run path may use more stack.
- TestFlight install, launch and media opening of 361. The device results above are a development-signed build of the same source.

## TestFlight

- 00.03.55 (361) from `58f5a121a`: IPA readback matches, `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, delivery `366dcff2-5621-4582-883e-3260804bf494` (`ios/Reports/TestFlight/00.03.55-361.json`). ASC API: build 361 `VALID`, linked to the `Internal` group.
- `19b351975` was pushed without the source because a bad path failed the whole `git add`; `58f5a121a` carries it.
