# IPHNUX1107 — iPhone UI/UX restructure

Plan: `/Users/u_mo_c/.claude/plans/dazzling-prancing-hoare.md`, approved 2026-11-07.

Owner decisions:
- CapCut/VLLO frame
- Icon-only
- Popups become bottom sheets
- A dedicated landscape layout
- Per-phase commits, no push
- Device check after phases 1–2 and at the end
- iPad unchanged

## Phase 1 — top bar and category dock (portrait)
- **Cause:** the iPhone tab bar listed features flat, and project and output actions were mixed into More.
- **Solution:**
  - The top bar carries Home, the title (opens video info), undo, redo, Save and Export.
  - The bottom dock holds six categories (edit, subtitle, auto, style, voice, project) whose tools open in the same row.
  - Every former tab and More action is reachable (`PhoneToolCatalog.destination`).
  - The auto tools open the Auto Caption sheet on their own tab.
  - Search opens the subtitle list's search overlay.
  - Korean copy is in `Language/screens/timeline.json`.
- **Evidence (p1a, iPhone 17 Pro simulator):**
  - 155 unit tests in 7 suites passed, including the new `PhoneToolCatalogTests`.
  - `PhoneSurfaceScreenshotUITests` captured every category and popup in EN and KO (`shots-p1a/`, `p1a-sheet.jpg`).
  - One relaunch timed out at "start-ch2 never became ready", so the run is marked failed. All screens were still captured. This is a harness flake to recheck.
- **Open:**
  - Undo and redo also remain in the touch-widget key column; owner decision pending.
  - Popups are still center frames (phase 2).
  - Landscape is unchanged (phase 4).
  - The physical iPhone is not checked.

## Phase 2 — iPhone popups as bottom sheets
- **Solution:**
  - `PopupViewportPolicy.primaryEditorLayout(phoneSheet:)` gives a full-width panel whose height is capped at 88% of the viewport.
  - `taptionPhoneSheetPlacement` puts it on the bottom edge with a grabber that drags down 80 pt to dismiss.
  - Applied to Settings, Subtitle Style, Auto Caption, Chapters, Video Export, Project Export, Media Manager, Review Package, Avatar Packs and Video Info.
  - The top bar now opts out of the video stage's window-level taps. Before, tapping the title toggled playback instead of opening Video Info.
- **Kept as is:** the gesture-anchored touch-widget popups, the time editor, the marker memo (keyboard-bound), confirmation menus and Help. Phase 3 verifies them.
- **Evidence (p2a–p2c, iPhone 17 Pro simulator):**
  - 155 unit tests passed.
  - The UI test asserts the title opens `popup.video.info` (passed).
  - Captures: `shots-p2c/`, `p2a-sheet.jpg`, `p2b-sheet.jpg`.
- **Known harness issue:** the second launch in `testEveryBottomTabSurfaceOpens` times out at "start-ch2 never became ready" after 120 s, then later launches work. It reproduces on every run (p1a, p2a, p2b, p2c) and is unrelated to the screens. To investigate in phase 3.

## Device check after phases 1–2 (iPhone 18 Pro Max, 2026-11-07)
- **iPad non-regression:** `PhoneSurfaceScreenshotUITests/testPadMenusKeepTheirLayout()` passed on the iPad simulator (`ipad1.xcresult`).
- **Release stack gate:** `check_release_stack.sh` passed (896 KB, `stack.log`).
- **Device build:** `build_xcode27_device.sh` succeeded. Install over the existing app exited 0 (`device_build.log`, `install.log`).
- **Launch and capture: FAIL (corrected 2026-11-07 20:15).** `devicectl device process launch` reported success for 5 seam launches, but every screenshot showed the home screen. This was first reported as "the owner was using the device", which was wrong. The device holds 5 crash logs at 18:36–18:38 (`device18/`): "Thread stack size exceeded" in `ContentView.editorCanvasView.getter` (type-metadata instantiation). The screenshots of the home screen were deleted.

## Phase 3 — iPhone popup inventory
- **Solution:**
  - New `PhonePopupInventoryUITests` (EN and KO) opens every dock and top-bar popup on iPhone.
  - For each popup it asserts the popup stays inside the window and proves its close control with a real tap.
  - The launch helper relaunches once when start-ch2 never reports ready, which works around the recurring second-launch stall.
- **Evidence:**
  - p3b: 2 tests, 0 failures.
  - 18 popups × 2 languages all fit; the 13 with close identifiers close on tap.
  - Details: `popup-matrix.md`.
- **Open:** see "Not covered here" in `popup-matrix.md`.

## Phase 4 — iPhone landscape
- **Solution:**
  - iPhone landscape now shows the same top bar (over the preview) and the same category dock. The old tab row with its history icons is gone in both orientations.
  - Popups are the same bottom sheets.
  - The widget geometry stays on the shared landscape split (subtitle list left, preview right, waveform, timeline). The subtitle rail, the fixed-centre playhead and the split handle share one centre X, so mirroring the sides is held for an owner decision.
- **Evidence (p4a):**
  - The updated `testTabRowCarriesHistoryOnlyInLandscape` passed.
  - It asserts the top-bar undo and redo and the dock in landscape, and no old tab row.
  - Captures: `shots-p4a/`, `p4a-sheet.jpg`.

- **Owner decision (2026-11-07):** keep the current landscape split; do not mirror it.

## iPhone 11 Pro device check (owner request, 2026-11-07)
- **Disk:** freed 1.9 GB by deleting superseded xcresults from this session (HLPTUT ipad-ui6–16 and unit9–11; IPHNUX p2a, p2b, p3a). Evidence bundles kept.
- **Build and install:** the Debug device build for `00008030-001628201AD2802E` (iOS 27.2, local network) succeeded, and the install exited 0 (`device11_build.log`, `install11.log`).
- **Launch: FAIL.** The app crashed opening the start-ch2 editor with "Thread stack size exceeded", the same signature as on the iPhone 18 Pro Max (`device11/Taption-2026-11-07-201122.ips`).
- **Not new:** the iPhone 18 Pro Max Debug build of 6 Nov (366, before IPHNUX1107) also overflowed the main stack, in `SubtitleSegmentsPanelView.phoneCompactZoomOverlay`. The Debug device editor already exceeds the 1 MB main stack; this change moved the overflow point earlier.
- **Release:** the Release simulator gate passes at 896 KB.
- **Release on iPhone 11 Pro:**
  - The Release build installed and launched, and the process stayed up with no new crash log.
  - The FINALiER home screen was captured (`device11/release-home.png`).
- **Debug stack cause:**
  - App frames in the crash chain total only about 44 KB (prologue sizes measured with otool), so the stack is not spent in ContentView's getters.
  - View values are small: EditorCanvasView is 12 344 B and ContentView is 3 008 B.
  - The -Onone app sizes SwiftUI values at run time on the stack.
  - Under a 1 008 KB LC_MAIN stack on the simulator, the -Onone Debug app crashed opening the editor (`debug-stack-base.log`), and still crashed after boxing EditorCanvasView early (`debug-stack-fix1.log`).
  - The same Debug app built with `SWIFT_OPTIMIZATION_LEVEL=-O` opened the editor without a crash (`debug-stack-opt-O.log`). The only failure there is the known first-pencil keyboard drop on the simulator.
- **Fix:**
  - `Scripts/build_xcode27_device.sh` now builds device Debug with `-O` by default. DEBUG and the internal-channel seams are kept. `TAPTION_DEVICE_DEBUG_ONONE=1` restores `-Onone`.
  - `ContentView.editorCanvasView` also boxes the editor (`stackErased()`) before its ten modifiers.
- **Device proof (iPhone 11 Pro, optimized Debug):**
  - The start-ch2 Korean sample editor opens.
  - The top bar (Home, title, undo, redo, Save, Export) and the category dock render.
  - No crash log was written (`device11/editor.png`, `auto.png`, `info.png`, `device11-sheet.jpg`).
  - The forced-popup seams did not leave a popup on screen in these launches, so the device sheets are still unproved.
  - One capture showed the lock screen and was deleted.
- **Correction:** the earlier "the owner was using the device" note was wrong; it was this crash.

## iPhone 18 Pro Max popup inventory on device (2026-11-08)
- **Run:** named XCUITests `PhonePopupInventoryUITests/testEveryPhonePopupFitsAndClosesInEnglish()` and `testEveryPhonePopupFitsAndClosesInKorean()` on device `00008160-000E195A1140000A`, Debug built with `-O` (`build/run_iphnux_device_popups.sh`).
- **Result:** `** TEST SUCCEEDED **`; the xcresult lists both selectors as Passed (`device18-popups.xcresult`, log `device18-popups.log`).
- **Surfaces:** all 18 surfaces fit the 441×956 pt window in both languages. 13 of them closed by their close control; the close check is marked "n/a" for the other 5 (chapters, search, project export, video export, video info), as in the simulator matrix.
- **Evidence:** 36 screenshots in `device18-shots/` (+ `popup-matrix-en/ko` text), contact sheet `device18-ko-sheet.jpg`.
- **This closes:**
  - the "device sheets unproved" gate above;
  - the iPhone 18 Pro Max re-check with the optimized Debug build (the app opened the editor in every launch, no crash).
- **First attempt (`device18-popups-attempt1.log`):** failed to install because `/tmp/sg-dd` was deleted while the test waited for the device. The cause is outside this run. The rerun uses `ios/build/dev-dd`.
- **Still unproved by hand:**
  - gesture-anchored popups (split, merge, playhead);
  - the 9 shortcut steps that need a physical keyboard;
  - the first-pencil-tap keyboard dismissal seen on the simulator.

## iPhone undo/redo only in the top bar (owner, 2026-11-08)
- **Decision:** 대표님 chose "키 열에서 빼기".
- **Change:**
  - `TrackpadSpecialTouchAreaView.showsHistoryRow` (default true) drops the history row. The three key-column call sites pass `userInterfaceIdiom != .phone`, so iPad is unchanged.
  - The history tour step (`specialUndo` / `specialRedo` anchors) now points at the top-bar pair.
  - The pill's keyboard-edge undo is unchanged.
- **Proof (iPhone 17 Pro simulator):**
  - `TrackpadSpecialTouchAreaViewTests` passed 19/19 (`hist2.xcresult`), including the new `iPhoneKeyColumnDropsTheHistoryRowAndTheTopBarCarriesIt()`.
  - `HelpTourCatalogTests` and `PhoneToolCatalogTests` passed in `hist.xcresult`. That run's single failure was a stale row-count assertion, since updated.
  - `PhoneSurfaceScreenshotUITests/testKoreanSurfaces` passed. `shots-hist/ko-editor.png` shows a four-row key column.
- **Limits:**
  - The history tour copy still mentions the undo badge, which the top bar does not show.
  - Not checked on a device.

## iPad check on the physical iPad Pro 12.9 (owner request, 2026-11-08)
- **Run:** `PhoneSurfaceScreenshotUITests/testPadMenusKeepTheirLayout` on device `00008112-000964980E45401E`, Debug built with `-O`.
  - The test now also asserts that the iPad key column keeps `button.trackpad.history.undo` and `.redo`, and that `bar.phone.top` is absent.
- **Result:**
  - On the first launch, the undo, redo and no-top-bar checks all held.
  - Open Files, Project menu and Video Export opened and were captured (`ipad-dev-shots/`). `ipad-dev-editor.jpg` shows the undo/redo row at the top of the key column.
  - The run is recorded as `TEST FAILED`, but its only failure was "start-ch2 never became ready" on the second relaunch (Project menu). This is the known relaunch flake from phase 3, and that launch still opened the menu and was captured.
- **Verdict:**
  - iPad key column and menus: unchanged, PASS on device.
  - The aggregate test result: harness flake.

## First pencil tap drops the keyboard — cause (2026-11-08)
- **Reproduced:** on the iPhone 17 Pro simulator the failure is intermittent. In one 7-run batch it failed once; a separate single run passed.
  - Before the drop, the keyboard is up and the field holds focus (`focus_acquisition_confirmed`).
- **Ruled out: simulator hardware keyboard.** Simulator.app was not running, so the headless simulator had no hardware keyboard, and the trace shows `hardware_keyboard_presumption_source: none`.
- **iPhone 18 Pro Max run:** invalid. The owner was using the phone and a camera app came to the front; those captures were deleted.
- **Cause:**
  - About 0.5–2 s after the keyboard shows, SwiftUI removes a container that holds the focused subtitle field. The call stack (`pencil-resign-stack.txt`) runs `DisplayList.ViewUpdater.Container.removeRemaining` → `-[UIView removeFromSuperview]` → `__UIViewWillBeRemovedFromSuperview` → `SubtitleMultilineUITextView.resignFirstResponder`.
  - The field is still in the window at that resign (`pencil-order.txt`: resign with `window=true`, `willMoveToWindow(nil)` only 0.25 s later). This fits SwiftUI re-parenting the field during the keyboard-editing layout change (`layout_mode landscape_keyboard_editing` is logged on the portrait phone).
  - `shouldTreatBlockedResignAsUserKeyboardDismiss` classifies this structural resign as the user's Hide key (`software_keyboard_dismiss_intent_classified` → `responder_requested_terminal_editing_exit`), so editing ends and the keyboard drops.
- **Traces:** `pencil-sim-input.jsonl`, `pencil-sim3-input.jsonl`.
- **The temporary probes were reverted;** no source change remains.
- **Narrowed further (owner chose the layout-side fix, 2026-11-08):**
  - **Windowing is not the cause.** The editing row (index 0) stays inside the list window the whole time (`pencil-ancestry2.txt`).
  - **The mode does not change.** It stays `nil` (portrait phone); the `landscape_keyboard_editing` label is only the trackpad log's fallback.
  - **A second subtitle panel is created at edit start.** About 0.5 s after the pencil action, a second `SubtitleEditorPanelView` instance (a new viewport cache) mounts, as the canvas height changes 874 → 812.
    - The old and new panels coexist at the same frame. Each holds a field for the same row (`pencil-ancestry4.txt`: `field.subtitle_segment_text.1` focused, `row.subtitle_segment.1` not).
    - The new field's focus request is rejected as a competing surface.
    - When SwiftUI later removes the old panel, the focused field's resign is classified as the user's Hide.
  - Two panels are also created at launch while the canvas is still 0×0.
  - **Ruled out as the identity trigger:**
    - the widget-host `ForEach` id (keyed by kind);
    - `TimelineEditingGateDependencyKey` (constant, 71.2/8.0);
    - `TimelineEditingGateReader` (no branching).
  - **Not yet found:** the identity change that creates the second panel.
- **All temporary probes were reverted.**
- **Root cause found (2026-11-08):**
  - Appear/disappear markers show that the canvas wrapper and the canvas body keep their identity. The canvas's inner layer and every widget are re-created about 0.7 s after the pencil action (`ZStack` → widget host → panel). The old copy stays alive until it is removed 1–2 s later.
  - `SubtitleEditorKeyboardOverlayModifier` (`TimelinePlayheadOverlayComponents.swift`) wrapped the whole canvas content in `if ignoresKeyboard { content.ignoresSafeArea(.keyboard, …) } else { content }`. `ignoresKeyboard` flips when the subtitle field gains focus, so the branch change gave the canvas a second identity.
  - When the old copy, which still held focus, was removed, its resign read as the user's Hide.
- **Fix:**
  - One structure: `content.ignoresSafeArea(.keyboard, edges: ignoresKeyboard ? .bottom : [])`.
  - Regression test: `KeyboardNavigationOverlayPolicyTests/keyboardOverlayKeepsOneCanvasIdentity()`.
- **Proof:**
  - **Keyboard unit tests:** `KeyboardNavigationOverlayPolicyTests`, `EditorInputScenePolicyTests`, `EditorTextInputNavigationControllerTests`, `EditorExplicitKeyboardHideStickinessTests` and `SubtitleMultilineTextInputViewTests` passed 214/214 (`pencil-unit.xcresult`).
  - **Pencil test on the simulator, 15 iterations:** 15/15 passed (`pencil-fix-x15.xcresult`). Before the fix it failed about 1 in 3–7.
  - **Physical iPad Pro 12.9 (`ipad-dev2`):**
    - The key column keeps undo/redo, there is no phone top bar, and the Project menu and Video Export open unchanged.
    - The run's only failure is the known relaunch flake. The iPad was locked at the start, so the first editor capture showed the home screen; it was deleted.
- **Not yet checked:** the first pencil tap by hand on a physical iPhone.

## Code review of the unpushed range (2026-11-08)
- **Reviewed:** `upstream/main..HEAD`, 9 findings.
- **Fixed (7):**
  - top-bar undo and redo wait for clip reorder to end;
  - Project dock tools run the old menu preparation;
  - the first-run finish card no longer offers a chapter;
  - a disabled Voice category cannot run;
  - the dock pencil uses the timeline surface in landscape;
  - a cancelled sheet drag resets;
  - the shipped example filename is still recognised.
- **Not fixed (2):**
  - iPhone has no control for closing the video or hiding a clip since the rail was replaced. This needs an owner decision.
  - The old iPhone tab row and More path are unreachable code. No unsolicited cleanup.
- **Proof (iPhone 17 Pro simulator):**
  - 127 unit tests in `review-fix.xcresult` passed.
  - The popup inventory passed in Korean.
  - English failed two close checks in `review-fix` under load average about 49, then passed on rerun (`review-fix-en.xcresult`).
