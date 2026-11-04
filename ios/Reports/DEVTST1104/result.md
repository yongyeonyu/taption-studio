# DEVTST1104 — New features on the iPhone 18 Pro Max (2026-11-05)

Development build labelled 00.03.58 (364), installed over TestFlight 363 with `xcodebuild test`. It carries the fix below, so it is
not the uploaded binary. TestFlight 364 itself was not installed.

## Defect found in the uploaded 364

The Style Presets name field took no keyboard focus on iPhone portrait. The overlay sits over the video stage and had no
`VideoSurfaceControlExclusion`, so the stage's window-level tap owner took the tap. The simulator did not show it.
Fix in `SubtitleStylePanelView+Presets.swift`, not in any upload yet. Before the fix: no focus within 10 s
(`keyboard=false`). After: `StylePresetsUITests` passed on the device.

## Results

| Test | Result |
|---|---|
| `AvatarPackManagerUITests/testAPackInTheLegacyFolderIsListedAndDeletes()` | Passed (`AVTPCK1104/device-iphone18/legacy.xcresult`) |
| `FinalierMediaManagerUITests/testMediaManagerListsTheMediaOfAnOpenProject()` | Passed, 6 min 28 s (`features-iphone18.xcresult`) |
| `StylePresetsUITests` | Passed after the fix (`presets-iphone18.xcresult`) |
| `ReviewPackageUITests` | Failed on reading a Mac log path from the device. Popup, export and a real share sheet (16 KB HTML) were seen first. The test now skips that read; not rerun. |
| `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce()` | No verdict: editor not queryable after 20 s, before any hide (`RTNKEY1104/device-iphone18.xcresult`) |

The device filesystem holds `FINALiER` and `Finalier` as separate folders, so it is case-sensitive. The first-pass rename to
`Finalier` would have left installed packs behind.

## Left on the device

- `Documents/project/finalier_sample_intro.finalier`, `_1` and `_2`: test copies, shown in recent projects.
- `Documents/HelpStartStates/`, `Documents/test/` with the keyboard fixture, and an empty `FINALiER/AvatarPacks`.
- The owner's two earlier projects are still listed. Their contents were not hashed.
- A preset test saves then deletes its presets through the UI. The legacy fixture pack was deleted through the UI.

## Not proved

Real keyboard hide, Mail, real import through a picker, TestFlight 364 install, iPad device, memory and thermal limits.

## Candidate 00.03.59 (365)

- Carries the preset name fix. Version checkpoint and `StylePresetsUITests` passed on the iPhone simulator (`cut365.xcresult`).
- IPA readback matches, Apple accepted, `BUILD=VALID`, `IMPORT=VALID`, delivery `30e2418d-70ee-4ffc-b32e-4bc2ef8ff1db`, Release stack gate 896 KB (`ios/Reports/TestFlight/00.03.59-365.json`).
- Not proved: Internal group visibility, TestFlight install and launch, the fix on a device through the uploaded binary.
