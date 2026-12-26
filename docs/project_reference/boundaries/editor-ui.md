# Editor UI boundaries

Help, keyboard, project browser, popups, proofreading, find/replace, style presets/Brand Kit, theme and the iPhone portrait state/tool dock. Part of the [feature ownership contract](../FEATURE_BOUNDARIES.md).

## Help guide navigation

- Tutorial step catalog (`HLPLND1103`): `Core/Common/Help/HelpTourCatalog.swift` is the
  one place a step is declared. `HelpTourCatalog.coreTour` and `.practice` are ordered
  lists of `HelpTourStep` values: `id` (also the copy key stem), `chapter`, `kind`
  (`.tell` explains, `.do` waits), `anchors` (`.none` for a centered card, otherwise the
  `HelpCoreTutorialAnchor` regions the spotlight unions), `previewSpecID`, `requirement`
  (the touch widget's gesture, if any, plus a named `HelpTourCondition` over the start
  and current `HelpPracticeObservation`), `availability` (iPad/iPhone, software keyboard)
  and an optional `setup` precondition. The overlays read these lists and nothing else
  about a step; the gates in `ContentView.swift` are unchanged. Catalog-wide checks live
  in `HelpTourCatalogTests`: unique ids, English and Korean copy for every step, a known
  preview spec and a requirement on every `.do` step, listed anchors or an explicit none.
  Nothing hard-codes a step count; the UI test reads the total from the progress label.
- **How to add a tutorial step.** Three places, in this order:
  1. One entry in `HelpTourCatalog.swift`, in the list and position where it belongs
     (the practice list is grouped by chapter in `HelpTourChapter` order, and a step must
     leave the sample as the next step needs it): `.tell(id, chapter:, anchors:)` or
     `.do(id, chapter:, anchors:, preview:, gesture:, result:, availability:, setup:)`.
     `preview` may be `nil` for a button or timeline step. `result` combines the editor's
     real change with its route or source (`touchWidgetRoute("pan")`,
     `editSource("transport_scissors")`, `notViaTouchWidget`), so another action cannot
     pass the step; a new result that an existing `HelpTourCondition` does not express is
     one more named static on `HelpTourCondition`. `setup` names what must already be on
     screen before the start observation is taken. The first start's six are
     `HelpTourCatalog.firstRunIDs`.
  2. Two entries in `Language/screens/help_tutorial_core.json` with English and Korean:
     `help.tutorial.core.<id>.title/body` for a tell step, `help.practice.<id>.what/point`
     for a do step. Then `python3 ios/Scripts/build_localization.py write` and `check`;
     never edit the generated catalog or `Localizable.strings`.
  3. Only when the result needs a signal the editor does not publish yet: one field on
     `HelpPracticeObservation` and its value in
     `ContentViewModel+HelpPractice.swift`'s `helpPracticeObservation(isKeyboardVisible:)`.
     A signal that lives in view state goes through `HelpPracticeSignalLedger` (one
     assignment where the editor already acts: the touch widget's resolved route in
     `TimelineTrackpadView.logTrackpadGestureRoute`, slice and erase sources, the
     `<<`+`>>` chord, the selection popup, the software keyboard toolbar). Observation is
     read-only and unpublished; it never changes timeline behavior or a gesture boundary.
  A new anchor region is a `HelpCoreTutorialAnchor` case that `EditorCanvasView.swift` or
  the control publishes with `helpCoreTutorialAnchor(_:)`. Run `HelpTourCatalogTests`
  and `HelpPracticeTutorialTests`; they fail on a missing copy key, spec or requirement.
- Core editing tour (`HLPTW1029A`): `Core/Common/Help/HelpCoreTutorial.swift` owns the
  anchor regions, the card placement and `HelpCoreTutorialStore` (once-per-version gate,
  `help.coreTutorial.seenVersion`); its steps are `HelpTourCatalog.coreTour`.
  `Components/Help/HelpCoreTutorialOverlay.swift`
  owns the card and publishes nothing; its scrim, spotlight and connector are
  `HelpTourChrome` (shared with the hands-on coach).
- Tutorial chrome (`HLPLND1103`, lane V): `Core/Common/Help/HelpConnectorGeometry.swift`
  owns `HelpTourChromeMetrics` (the one set of spotlight inset/corner, stroke, standoff,
  head and tip-gap sizes both overlays use) and the pure connector: a cubic shaft whose
  controls lie on the card-to-target axis, a filled head on the curve's end tangent, the
  shaft cut at the head's base, the tip outside the spotlight, and nil when the card
  touches the spotlight or the room is too short. `Components/Help/HelpTourChrome.swift`
  draws it (scrim with cutout and ring, `HelpCalloutConnector`), never animates and takes
  no touch; the coach uses the lighter `modalScrim` dim, the tour `markerPopupScrim`.
  Proof: `HelpConnectorGeometryTests` (tangent, tip gap, head base, nil cases). Anchor frames come from
  `EditorCanvasView.swift` (root-local `HelpCoreTutorialAnchorKey`). `ContentView.swift`
  only presents the overlay and stores the anchor dictionary. Copy lives in
  `Language/screens/help_tutorial_core.json`.
- Hands-on tutorial: `Core/Common/Help/HelpPracticeTutorial.swift` owns
  `HelpPracticeObservation` (what the editor publishes to a step's check) and
  `HelpPracticeStore`; its steps and their completion checks (the recognised gesture plus
  a real change in the editor) are `HelpTourCatalog.practice`.
  `Components/Help/HelpPracticeOverlay.swift` owns the card and the read-only
  touch watch; it takes the step list (`steps:`), the ids already done
  (`completedStepIDs:`, so it opens at the first step left, or at the first step again
  when the chapter is complete) and reports each passed check through `onStepComplete`,
  never a Skip. `ContentViewModel+HelpPractice.swift` owns the throwaway sample copy, the
  observation and the unsaved exit. `ContentView.swift` only presents it. Each step's
  card loops its gesture spec (`previewSpecID`) with a hand through
  `HelpGestureLoopThumbnail`; a chapter's last card says the chapter is done, the first
  start's (`isFirstRun`) that the rest lives in Help.
- Sample isolation (`HLPLND1103`, lane L): `HelpPracticeSampleLocation`
  (`Core/Common/Help/HelpPracticeTutorial.swift`) owns the `HelpPractice` temp
  directory and the one path test, and `ContentViewModel.isHelpPracticeSession` is that
  test over the open video and subtitle. `RecentProjectStore.recordMediaSession`,
  `recordRecentMediaSessionIfPossible`, `performAutosaveBackup` and the Home-exit save
  decision consult it, so the sample leaves no recent entry, autosave backup or project
  however the editor is left; `endHelpPractice` deletes the copy after the exit. Proof:
  `HelpFirstStartTests/theSampleMediaSessionIsNotRecordedAsRecent()`.
- Progress (`HLPLND1103`, lane L): `Core/Common/Help/HelpTourProgressStore.swift` keeps
  the set of completed practice step ids per install (`help.tour.completedStepIDs`,
  injectable defaults, unknown ids dropped) and derives Help's chapter rows
  (`HelpTourChapterProgress`: chapter, steps, done count, `isComplete`) in
  `HelpTourChapter` order over the device's available steps, plus the Resume chapter and
  the resume index. Proof: `HelpFirstStartTests`.
- First start (`HLPLND1103`, lane L; replaces the 2026-11-02 "tour then tutorial"
  decision): splash, then one welcome screen
  (`Components/Help/HelpWelcomeView.swift`: the product name, one line of value,
  `button.help.welcome.sample` and `button.help.welcome.own`, no legal text), then the six
  `HelpTourCatalog.firstRun` do-steps over the sample, then the finish card pointing to
  Help. The pure `Core/Common/Help/HelpFirstStartPolicy.swift` decides from the splash,
  Home, `help.practice.seen`, the presented overlays and the automation seams:
  `AISS_SUPPRESS_CORE_TUTORIAL=1` suppresses every automatic presentation,
  `AISS_FORCE_CORE_TUTORIAL=1` (internal channel) shows the tell tour for capture runs.
  The welcome shows from Home only and the same on iPhone's compact home; it counts as
  seen on "Start with my video" at once and on "Learn on a sample" only once the sample
  opened (a failed open sets the status line and leaves Home as it was). The tell tour
  never auto-shows; Help's Get Started tab replays it. It starts on Home: a project in
  progress goes through the normal exit first, then `HelpExampleProjectLocation` keeps a
  lasting copy of the sample in recent projects, the first two steps show the recent row and
  Open Project, and the second step's button opens the example through `openRecentProject`. Existing installs with
  `help.practice.seen` never see the welcome. Proof: `HelpFirstStartTests`,
  `HelpPracticeUITests/testAFirstStartGoesFromWelcomeToTheFirstRunSteps()`.
- Not taught (owner 2026-11-03): the lasso has no touch control and no tutorial step.
  `SpecialButtonCatalog.lassoSelection` and its keyboard shortcut path are unchanged.
- Empty project browser: `ProjectBrowserView`'s "No projects yet" state offers one
  command row (`button.project_browser.start_tutorial`, copy `help.practice.start`) that
  closes the browser and starts the first-run steps on the sample.
- Help is a popup with Settings' panel size (`PopupViewportPolicy.primaryEditorLayout`),
  tabs and footer button: `ContentView.swift` overlays it with a full-window
  `VideoSurfaceControlExclusion` beneath so the dimmed area cannot reach the editor's window
  gestures. Five tabs show their content directly: Get Started, Touch Widget, Shortcuts,
  Privacy Policy, Open Source Notices. The footer holds one Close button.
- Help home (`HLPTW1029A`, `HLPLND1103` lane C): `UI/Release/Components/Help/HelpScreenView.swift`
  owns the panel, the header, the footer and the legal documents (privacy policy and
  open source notices through `detailView(for:)`);
  `HelpFocusedView.swift` owns the five tabs. Get Started replays the core
  tour (`onOpenTutorial`); Touch Widget is the hands-on chapter checklist: one
  row per `HelpTourChapter` with practice steps on this device
  (`button.help.chapter.<id>`, name, `n/m`, completed state) that starts or
  resumes that chapter through `onOpenPractice(chapter)`, plus Resume and Start
  over for the whole set once anything is done; Shortcuts shows the keyboard
  reference directly. The 90-step guide, the recorded tutorial pages, the focused
  gesture and segment pages, the try-it sandbox and the feature animations were
  deleted on 2026-11-03 (owner approval) together with their bundles, copy,
  tests and capture scripts; `HelpGestureSceneRenderer`, `HelpGestureSpec`,
  `HelpGestureSpecCatalog` and `HelpSegmentScene` stay for the practice
  previews (`HelpGestureLoopThumbnail`). `VideoSurfaceControlExclusion` stops
  the editor's window gestures beneath the tour and Help.
- `Core/Common/Help/HelpContent.swift` owns `HelpTopic`/`HelpSlide`, the
  version catalog and the two legal fail-safe topics; topic copy comes from
  `Language/screens/help.json`, which keeps every topic for the Help
  translation cache even though only the legal documents open from Help.
- Existing Help translation/cache owners (`HelpLanguage.swift`) retain language
  persistence; the legal documents stay in their reviewed source language.
- Help translation and version-note proof belongs to `HelpScreenViewTests.swift`.
- `Core/Common/Help/HelpTutorialSampleMedia.swift` only locates the bundled
  Help example (`Resources/HelpSample/`, SMPVID1106: `finalier_sample_<en|ko>_<16x9|9x16>.mp4`,
  30 fps; 16:9 960x540 on iPad, 9:16 540x960 on iPhone; Korean display language
  gets Korean, every other language English; EN 2136 / KO 2289 frames, narrated
  by two provider library voices; `finalier_sample_<en|ko>_reference.srt`,
  eighteen canonical cues; `finalier_sample.provenance.json`). Cut frames and
  per-cue speakers live in `HelpStartStateCatalog`. Opening the video goes through the
  existing file-import path (`ContentViewModel.handleImportedFiles`); Help
  itself never mutates the project. The reference subtitles are deliberately
  not a companion name, so the video opens without subtitles.
- Chapter start states (`HLP015G503`): `Core/Common/Help/HelpStartStateCatalog.swift`
  owns the twelve recipes (data only). DEBUG-only `UX/Release/HelpStartStateBuilder.swift`
  writes them as `.finalier` packages through `FinalierProjectStore.publish`
  (the example video is staged beside the packages; ids and save time are fixed).
  `UX/Release/HelpStartStateSeam.swift` (DEBUG, internal channel through
  `HelpScreenshotForceState`) opens a start state from `AISS_HELP_START_STATE`,
  `AISS_HELP_START_STATE_DIR`, `AISS_HELP_START_STATE_BUILD` and reports the
  app's own state (`status.beta_device_test` accessibility value prefixed
  `help_capture_state:`, optional file `AISS_HELP_CAPTURE_STATE_PATH`). Start-state
  analysis is the render pipeline's ground truth, not analyzer output.
- The start states are launched by `TaptionUITests/HelpCaptureSession.swift`
  (`HelpCaptureSession.launch(startState:)`, `waitReady`), which the Help and
  settings UI tests share; `HelpGuideMetricValue` lives in
  `HelpStartStateCatalog.swift`. The guide ship gate and its script were deleted
  with the guide.

## Software keyboard subtitle toolbar

- `UI/Release/EditorCanvasView+SoftwareKeyboardToolbar.swift` owns the five
  keyboard editing controls and the kaomoji button, their visibility and placement above the actual
  playback transport frame. On a portrait phone it uses the preview's interior
  so the subtitle editor and preview controls remain accessible. It adds no
  document state.
- Floating placement (`KBF1127A01`): that computed frame is the toolbar's home.
  `UI/Release/SubtitleKeyboardToolbarOverlay.swift` hosts the toolbar in a
  pass-through, never-key window. iPadOS still draws the system keyboard over
  it (measured on device 2026-11-29), so the shown frame, drags and the kaomoji
  panel are cut off at the keyboard's top edge (`movableBounds`, from the
  canvas keyboard height); the saved value is not rewritten. A
  one-second hold on any button (`WidgetRepositionGesturePolicy`) lifts it;
  `PackagedSubtitleKeyboardToolbarPlacementPolicy` (TaptionCoreEngine `Interaction/`, app adapter in `Core/Engine/Policy`) moves it
  on every drag input, keeps it inside the safe bounds and docks it within the
  44 pt magnet. The release writes the placement once to
  `SubtitleKeyboardToolbarPlacementStore` (per-device `UserDefaults`, never
  project data); docked is stored as no value. Proof:
  `SubtitleKeyboardToolbarPlacementTests`.
- `EditorTextInputNavigationController` routes a tap only to the currently
  focused subtitle ID. `SubtitleMultilineUITextView` retains native deletion,
  space insertion, composed-character cursor movement and bounded soft breaks.
  The existing keyboard-preserving button owns touch/focus retention.
- Kaomoji picker (`KAO1125A01`, `FEAT-029`): a sixth, icon-only toolbar
  button toggles `UI/Release/Features/KaomojiPicker/KaomojiPickerView.swift`
  in the same never-key overlay window, placed beside the toolbar by
  `Core/Engine/Policy/KaomojiPickerPanelPlacementPolicy.swift`. The data model
  is `Core/Engine/Policy/KaomojiLibrary.swift` over the bundled
  `KaomojiLibrary.json` (CC BY 4.0, `fontvibe-kaomoji` notice). Browsing is by
  category, tag chips and a typed word. The picker has no text field, because
  another field taking first responder ends the subtitle edit session. Typed
  search (`KAOSRC1208`) therefore reads the subtitle's own text view: the
  picker takes an anchor (the text on both sides of the caret) when it opens,
  `Core/Engine/Policy/KaomojiPickerSearchPolicy.swift` returns what was typed
  between the two halves since, and `PickerSearchText` matches it by Hangul
  jamo so a syllable still being composed already finds its word. The view
  owns the anchor as transient state; a moved caret, a line break or more than
  24 UTF-16 units starts a new anchor. A pick calls
  `EditorTextInputNavigationController.insertSoftwareKeyboardSnippet(_:for:replacing:)`,
  which replaces the typed range (or inserts at the caret) with plain text; no
  project schema or state is added.
  `KaomojiTextProtection` (same file) finds bundled kaomoji inside caption
  text: `SubtitleLintEngine` ignores their brackets for the bracket warning and
  the ellipsis hygiene rule skips them; typed brackets and the text around a
  kaomoji are checked as before.
  Proof: `KaomojiLibraryTests`, `KaomojiSRTRoundTripTests`,
  `KaomojiTextProtectionTests`, `KaomojiPickerPanelPlacementPolicyTests`,
  `KaomojiPickerSearchPolicyTests`, `SubtitleSoftwareKeyboardToolbarTests`.
- Text art (`ART1125A01`, `FEAT-030`): the same picker has a "Text Art" tab
  over `Core/Engine/Policy/FeaturePhoneArtLibrary.swift` and
  `FeaturePhoneArt.json`. A pick inserts the art on its own lines
  (`insertSoftwareKeyboardArt`), refused past the 20-line limit.
  `FeaturePhoneArtPolicy.isArt` derives "this caption is art" from its text (a
  run of lines equal to a bundled art, at most one line changed); nothing is
  stored. For art captions the display lines, burned-in raster, SRT export and
  import keep indentation, speaker avatar and prefix are dropped, text hygiene
  proposes nothing, and rows are left-aligned in a monospaced block
  (`Core/Release/Export/FeaturePhoneArtFont.swift`: the bundled D2Coding 1.3.2,
  Menlo only if it cannot be loaded) shrunk to fit. Proof:
  `FeaturePhoneArtCueTests`, `FeaturePhoneArtD2CodingTests`,
  `FeaturePhoneArtAllArtsTests` (all 26 in the burned-in raster; no prose
  warning on art: `SubtitleLintEngine.isTextArt`, `reportsCanvasWrap`).
  SRT shape warning: the main SRT save (`completeSRTSaveSuccess`) and, through
  `Core/Engine/Policy/TextArtSRTExportNotice.swift` (`ARTSRT1208`), the saved
  Final Cut Pro bundle, the translation SRT export and the queue's SRT output
  choose their completion notice by whether the exported captions hold art;
  no state is stored (`TextArtSRTExportNoticeTests`).
- `VideoPlayerPanelView.swift` owns the weak, view-lifetime control exclusion
  registry. The toolbar opts out of the window-level video pan/tap owner only
  within its live bounds; no persisted interaction region is introduced.
- Canvas-level keyboard modifiers keep one view structure.
  `SubtitleEditorKeyboardOverlayModifier` changes only its safe-area edges: an
  `if`/`else` gives the canvas a second identity, so gaining focus rebuilds the
  editor and removes the focused field. Proof:
  `KeyboardNavigationOverlayPolicyTests`.
- `SubtitleSoftwareKeyboardToolbarTests.swift` covers visibility, geometry,
  action order, localization and focused text mutations. Simulator touch proof
  separately checks keyboard retention and absence of subtitle splitting.

## App-wide external keyboard remapping

- `UX/Release/KeyboardShortcutCatalog.swift` owns stable action IDs, default
  chords, conflict validation and the effective Help/HUD route projection.
  `Core/Common/Utilities/EditorInterfaceUserSettingsStore.swift` owns the
  versioned app-wide `keyboard_shortcuts.json` overrides. Project-specific
  special-button bindings remain in the existing project settings.
- The global and subtitle-text responders dispatch effective commands to the
  existing editor actions. `KeyboardShortcutsHelpView.swift` owns capture and
  reset controls; `ContentViewModel` publishes a settings mirror for view
  composition and does not persist shortcuts into a project file. Fixed text,
  Undo/Redo and iPadOS keys remain outside the override catalog.
- Catalog, persistence and responder tests cover simulator behavior. Actual
  external keyboard/IME and focus capture remain a physical-device gate.

## Project-browser edit boundary

- `SharedEditorBottomMenuViews` presents one Open Project entry. Its browser
  shows saved group/individual projects and a localized Open File or Folder
  command for Taption, Final Cut FCPXML and LumaFusion. `ContentView` forwards
  that command to the existing guarded project-folder/transfer-file picker;
  no new import state or project format is introduced. Legacy phone action
  identities remain stable while its redundant import row is hidden.
- `LocalAISSProjectStore` owns title validation, managed-project rename,
  bounded memo normalization, atomic metadata writes and rollback. It also
  resolves pending project-deletion intents; malformed or unattributed
  nonempty quarantine state is retained and cannot prune the matching recent
  entry until deletion is established. `LocalAISSProjectStoreTests` covers
  corrupt-intent recovery and recent-entry preservation. Import name collisions
  rebind a validated native frame snapshot through the same identity-change
  transaction as rename/duplicate, preserving Photos-backed clip maps even when
  the canonical FCPXML contains captions only.
- Browser views own only the trailing swipe action and edit draft. The memo is
  presentation metadata stored inside the existing generated assets folder;
  it does not alter subtitle, timeline or source-media truth.

## Popup menu presentation boundary (`MNU014S460`)

- `UI/Common/TaptionPopupMenu.swift` owns transient menu visibility, source
  anchoring, bounded card placement, scrolling, dismissal and shared command
  chrome. It consumes existing ThemeKit metrics and the live app palette.
- Context-menu triggers own only the long-press/card presentation. Callers keep
  short-tap actions and the media-session, selection and text-editing gates.
- Menu callers retain their existing selection, confirmation, export and
  document callbacks. A command executes once before clearing presentation data
  in the same input callback; close/outside taps only update that binding.
- A successor menu waits for the previous app-owned UIKit controller's dismissal
  completion. Pending presentation is cancelled when its anchor is removed;
  unrelated system controllers are never dismissed by this handoff.
- System document/Photos pickers and permission alerts retain their native
  owners. No menu state, persistence or editing logic moves to ContentViewModel.

## Style Presets and Brand Kit boundary (`STYPRS1104`)

- A preset is a named, complete `SubtitleStyleSettings` snapshot. The library
  is project-independent app storage
  (`Application Support/FINALiER/SubtitleStyle/style_presets.json`), one
  versioned document (`format`, `schemaVersion`, `generation`, `name`,
  `presets`) written atomically. Project packages never carry presets and the
  `.finalier` schema is unchanged.
- `SubtitleStylePresetStore` never destroys what it cannot read: a newer
  `schemaVersion` loads as an empty, locked library and blocks saving; an
  unparsable file is moved to a `style_presets.unreadable-*.json` sidecar
  before the first write. The legacy bare-array file still loads. Reads and
  writes go through `SubtitleStylePresetStore.resolvedURL`, which reuses an
  existing parent spelled in another case (`FinalierProjectPaths` creates
  `Application Support/Finalier`; the simulator sandbox cannot create or find
  `FINALiER` beside it). `SubtitleStyleUserSettingsStore` still uses the raw
  `FINALiER` path and fails the same way on the simulator; not changed here.
- The Brand Kit is that same document exported through the share sheet and
  imported through the Files picker. Import is untrusted input: bounded to
  1 MB before parsing, strict record shape, foreign `format` rejected, newer
  `schemaVersion` rejected, every value clamped through
  `SubtitleStyleSettings.normalized`, ids outside `[A-Za-z0-9._-]{1,64}`
  replaced, count capped at 50. No path or URL field exists or is followed.
  Same id updates in place; new ids append.
- `StylePresetLibraryCoordinator` (`UI/Release/Features/StylePresets/`) owns
  overlay state and every library mutation: save, rename, duplicate, delete
  behind an inline confirmation, export, import, messages. The panel renders it,
  announces each new message to VoiceOver and sizes the card to the viewport (no
  fixed width).
- Applying a preset goes through `ContentViewModel.applySubtitleStylePreset`,
  which calls the existing `applySubtitleStyleSettings` and then registers a
  style-only history entry (`registerSubtitleStyleEdit`). Subtitle text,
  timing, frames and speaker identity are untouched; undo restores the previous
  style. Preview, project snapshot (`currentProjectUserSettingsAsset`), burn-in
  and FCPXML/SRT export all read `subtitleStyleSettings`, so they resolve the
  same applied preset by construction.
- Out of scope here: Word Motion defaults (FEAT-008 does not exist), an
  in-app Brand Kit name editor, and iCloud sync of the library.

## Subtitle proofreading boundary

- `SubtitleDocumentDeduplicationPolicy` trims repeated text during recognition
  assembly only. `SubtitleLintEngine+Subtitles` checks each caption against
  its previous and next text captions separately, skipping silence and blanks.
  An ordered match of at least half the current caption's letters and digits
  produces one red warning. `ContentViewModel+WordCorrection` publishes
  revision-checked findings to `EditorSubtitleLintStore`. This scan never
  rewrites a project or stores warnings in subtitle text.
- `Packages/TaptionSubtitlePolicy` `SubtitleProofreadingPolicy.swift` (app adapter
  in `Core/Engine/Policy/`) owns Unicode-safe word range validation and
  replacement. It never estimates a character from row
  width, mutates subtitle timing or imports UI frameworks.
- `Core/Release/Speech/SubtitleProofreadingRuntime.swift` owns immediate local
  word candidates and the optional on-device Foundation Models sentence
  request. Unsupported or unavailable Apple Intelligence is an explicit
  presentation state; there is no network fallback and subtitle text is never
  logged.
- `UI/Release/Features/SubtitleProofreading/SubtitleProofreadingScanCoordinator.swift`
  owns the bounded post-generation scan job, immutable final-cue snapshot,
  generation cancellation and revision-keyed transient finding cache. The Auto
  Caption final-publication owner may submit finalized non-gap cue IDs and text,
  but `ContentViewModel` never owns the scan task, provider session or findings.
  A progressive packet, newer generation, source/project replacement,
  cancellation or memory pressure invalidates stale work with zero document
  mutation. A text edit or revision change invalidates the edited cues only:
  cues with unchanged text keep their findings, and up to twelve edited cues
  are scanned again alone.
- Automatic scan findings come first from deterministic rules and
  `UITextChecker`, which can return exact UTF-16 word ranges and actionable
  replacements without sending data off device. The existing capability-gated
  Apple Foundation Models request remains an on-demand sentence provider after
  a marked word is opened.
- Owner decision 2026-12-08 (`QWNOPN1208`): the downloaded local model is the
  default corrector for subtitle text. The shared scan coordinator runs it as a
  second pass after the deterministic findings are shown and merges what it
  adds; it never removes or replaces a deterministic finding.
  `Core/Release/AI/LocalLLMPolishRuntime.swift` asks the model through the
  package runtime already admitted for translation (pinned catalog entry,
  checksum, memory floor, thermal refusal, cancellation); there is no second
  model copy, no download from this path and no network.
  `Core/Release/AI/LocalLLMProofreadingProvider.swift` turns a polished line
  into candidates only for words changed in place: a rewritten, re-spaced or
  re-ordered line yields nothing, and the coordinator validates range and word
  again. The pass waits while recognition or export holds priority, adds
  nothing when no model is installed or the device is under the memory floor,
  and unloads the model when it ends. A proposal changes text only when the
  user picks it in the popup.
- Whole-line proposals (owner 2026-12-09: a dotted underline at the spot to
  fix, no "accept all"): when the model changed spacing or punctuation only,
  `Core/Release/AI/LocalLLMLineProposalPolicy.swift` decides deterministically
  whether the line may be offered (same letters and digits in the same order,
  same line breaks, at most three punctuation marks changed, never text art or
  a kaomoji-like run). The scan coordinator keeps one proposal per cue and
  places it after the word findings: a spelling mark keeps its word and the
  proposal marks the nearest word no spelling mark uses, or is dropped. The
  row overlay draws it as a straight dotted line in the accent colour (the
  spelling mark stays the red wave), named "Line Suggestion" for VoiceOver.
  The popup shows the current and the suggested line with Accept and Ignore;
  Accept goes through the existing sentence replacement (one undoable text
  edit), Ignore removes only that proposal. `LocalLLMProofreadingNotice` decides the popup's
  one status line: nothing under the memory floor, a pointer to the download
  when no model is installed, "included, nothing is sent" otherwise.
- `UI/Release/Features/SubtitleProofreading/SubtitleProofreadingCoordinator.swift`
  owns exactly one transient session: segment ID, source revision/text, UTF-16
  range, glyph anchor, language, candidates, request generation and task
  cancellation. Row/source changes discard stale results and nothing is
  persisted.
- `SubtitleProofreadingPopupView.swift`, `SubtitleEditorRowComponents.swift`,
  `SubtitleMultilineTextInputView.swift` and `SubtitleEditorPanelView.swift`
  own exact glyph anchoring, the protected complete-text rectangle,
  non-overlapping opaque themed popup placement and marked-word single-tap
  routing. The subtitle editor draws theme-resolved destructive-red waves only
  under validated finding ranges in the normal row and active UIKit editor. A marked
  glyph single tap opens the existing coordinator with the finding candidates;
  unmarked single tap, unmarked double tap, row/chrome actions, whitespace,
  punctuation and gap behavior remain unchanged. These waves are derived editor
  chrome and never enter player, Clip Edit, project data or export snapshots.
- Accepting a candidate routes one complete replacement through the existing
  `updateSubtitleText` bridge, which remains the sole visible document,
  Undo and save owner. Timing, speaker/avatar metadata and every other row are
  unchanged.

## Find and Replace and previewed text clean-up boundary (`CMP015C` B)

- `Core/Engine/Policy/SubtitleEditorSearchPolicy.swift` owns search options
  (case-sensitive, whole-word), the match rule, the immutable replacement plan
  (`SubtitleTextReplacementPlan`, one `SubtitleBulkTextEdit` per changed cue) and
  the shared `SubtitleBulkTextEdit` value. Whole word means no Unicode letter or
  digit on either side, the same rule as Correction Notes word rules, so a
  Hangul stem followed directly by a particle is not a whole-word hit. Matching
  is canonical-equivalence aware (composed and decomposed Hangul match each
  other, a query never matches half of a composed character). It is pure,
  `nonisolated`, text-only and imports no UI framework.
- `Core/Common/SubtitleLearning/SubtitleLintEngine+TextHygiene.swift` owns the
  text-hygiene rule set (`SubtitleTextHygieneRule`) and proposals
  (`SubtitleTextHygienePolicy`). Rules never change timing, ids, speakers or the
  number of lines, skip gap rows, and are idempotent by construction. Whitespace
  rules ship ON; the two punctuation rules (ellipsis form, line-end period/comma)
  ship OFF until the owner reviews the style copy. No model, no network, and it
  never runs on its own: only the clean-up panel invokes it.
- `UI/Release/ContentViewModel+SubtitleBulkTextEdit.swift` owns the single
  mutation seam `applySubtitleBulkTextEdits(_:kind:)` and the
  `SubtitleBulkTextEditBridge` environment value. One call is one text
  transaction and exactly one Undo step; a cue is rewritten only while its text
  still equals the edit's `beforeText` (gap, composing, unknown, repeated and
  stale cues are skipped, never overwritten); nothing is published or
  registered when nothing applies. It never stages correction-note evidence and
  logs counts only. `ContentViewModel` composes the seam but owns no search,
  replacement or clean-up state.
- `UI/Release/SubtitleEditorSearchReplaceControls.swift` and
  `SubtitleBulkEditCopy.swift` own the overlay controls (option chips, replacement
  field, per-row Replace, Replace All, the clean-up preview with per-row
  checkboxes) and their `Language/screens/cmp_b.json` copy. Their state is
  presentation-local to the search overlay and discarded when it closes.
  Replace and Clean Up appear only when the document host injects the bridge and
  editing is allowed; search options work without it.

## Editor theme boundary

- `TaptionThemeKit` owns the theme catalog, persisted RGB values, low-blue
  contract and numeric color math, including quantization, hue, chroma,
  luminance, compositing and contrast decisions.
- `TaptionThemeKit/TaptionDesignTokenCatalog.swift` and the bundled
  `taption-design-tokens.json` also own the non-color design system as three
  strict levels: private primitive values, typed semantic roles and concrete
  button/toggle/popup component tokens. Semantic tokens may reference only
  primitives; component tokens may reference only semantics.
- `TaptionThemeKit/TaptionSettingsComponentTokens.swift` packages the existing
  Settings slider, dropdown and primary-popup geometry without importing an
  Apple UI framework. App-side Settings components combine that geometry with
  typography/button tokens and colors from the active palette; feature views
  may keep only content-specific widths and interaction geometry.
- App adapters convert package RGB values into SwiftUI `Color` values and map
  semantic/component roles to screens. `TaptionControlMetrics.swift` and
  `TaptionButtonFamilyMetrics.swift` are compatibility bridges for existing
  call sites, not second numeric owners. New or modified shared UI consumes
  semantic or component tokens and never primitive values or repeated literals.
- The existing settings owner persists the selected built-in theme identifier
  and, only for the custom choice, one complete validated palette payload. The
  package remains UI-free and owns schema validation, resolution and palette
  identity; the settings popup owns an in-memory draft and commits once on
  Apply. Cancel never persists preview state, and Factory Reset removes the
  custom payload before restoring Obsidian Gold.
- Compact and regular responsive tokens may adapt non-editor layout gaps and
  card padding. Exact timeline, subtitle-frame, video-canvas and gesture hit
  geometry remains with its existing feature owner and cannot be changed by a
  visual-token update.
- The 36-entry built-in catalog remains append-only: `TaptionThemeKit` owns
  stable raw IDs, family/polarity metadata, complete role tables and palette
  signatures, while `EditorThemePaletteCatalog.swift` only adapts those
  definitions for app rendering. `EditorInterfaceUserThemeCatalog.swift`
  owns the bounded personal collection's UUID, normalized name, palette,
  timestamps, deterministic order, duplicate-name policy and validation.
- `EditorInterfaceUserSettingsStore.swift` owns the atomic personal-catalog
  file and one-time migration from the legacy single `custom_theme.json`.
  `EditorInterfaceSettings` embeds the complete resolved custom palette for
  portability and may carry the optional personal-theme UUID; a missing or
  corrupt personal entry must not erase that embedded snapshot or unrelated
  settings. Names never participate in palette/render-cache identity.
- `EditorSettingsPopupView+Release.swift` owns gallery selection, the draft
  custom-palette session, named-theme prompts and the explicit active-theme
  delete/replacement decision. Apply publishes one settings change only after
  catalog readback; Cancel restores the entry snapshot and never persists a
  preview draft. The personal collection is always rendered after bundled
  families and its final cell is the new-theme action.
- `TaptionThemeKit/EditorThemeContrastPolicy.swift` owns the WCAG 2.2 leaf
  table (token-sized text 4.5:1, graphics 3:1), hue-preserving OKLCH correction
  and the custom-palette flag/clamp path; player side-rail volume and
  fullscreen controls resolve contrast from the upper-surface appearance,
  including inverse-polarity split themes. `ios/Scripts/audit_theme_contrast.py`
  exports the rendered-role matrix to `ios/Reports/UXD015H/contrast/`.
- `THEMEQ1227` keeps labels paired with their visible surface. Use the
  popup ink for a colour value and the overlap menu, recessed ink for
  handwriting, and control-island ink for transport on split themes. Opaque
  marker counts and the rotation glyph use `EditorThemeSemanticColors.opaqueFillInk`
  through `EditorChromePalette`. The badge fill is the contrast reference.
  Selected grid, adjustment and chapter controls use the on-accent ink.
  These rules apply to editor chrome only and leave authored content intact.
- `EditorThemePreviewScene.swift` is a read-only preview environment. Draft
  colors may update its visible palette synchronously, but preview state must
  not reach global settings, the project, Undo or persistence. The scene's
  component/token reuse and bounded zoom/pan are presentation contracts; it
  must not become a second color or geometry system. Project-level resolved
  palette embedding remains with `TaptionProjectUserSettingsAsset` only after
  that owner receives an explicit portability allowlist.

## iPhone portrait editor state boundary (`IPHN019A1`)

- Two session-only states exist and nothing else is new:
  `UX/Release/PhoneEditorToolsExpansionStore.swift` (collapsed/expanded transport
  pill; the key column does not depend on it) and
  `UX/Release/PhoneSubtitleRowsStore.swift` (extra subtitle rows, 0...6, set by
  the preview-height handle). Neither is persisted, neither is read by an iPad
  or landscape layout, and neither belongs in `ContentViewModel`.
- Geometry is pure and testable: the frame math lives in
  `EditorWidgetLayoutBuilder.makePhonePortraitLayout(for:extraSubtitleRows:topBleed:)`
  (`UX/Common/Orientation/Portrait/EditorWidgetLayout+PadPortrait.swift`:
  preview height, guaranteed three subtitle rows, `extraSubtitleRows`,
  status-bar bleed) and `UX/Release/PhonePortraitTimelinePresentation.swift`
  (`PhoneTransportPillPlacement`, `PhoneTransportCompactActions`,
  home-indicator inset, compact zoom strip sizes); views only read measured
  frames. `UI/Release/Phone/PhoneBottomMenuBarView.swift` and
  `UI/Common/SharedEditorBottomMenuViews.swift` render the tab row, quick icons
  and pill; `UI/Release/EditorCanvasView+Widgets.swift` owns the preview-height
  handle and `EditorCanvasView+MainMenuWidgets.swift` the pill lift;
  `UI/Release/VideoTimelinePanels.swift` owns the touch-widget corner zoom
  strip and narrowed special column; `UI/Common/TaptionPhoneSheet.swift` is the
  shared phone bottom sheet and `UI/Common/TaptionLaunchSplashView.swift` the
  splash. The
  preview takes exactly the status-bar bleed so every widget below keeps its
  screen position, and the pill is anchored from the measured touch-widget
  height plus the bar top and the window's home-indicator inset.
- Document data, edit meaning, undo and save semantics are untouched; the new
  tab icons call the existing save and export actions, and undo and redo where
  the placement section below puts them.
- Proof: `EditorWidgetLayoutTests`, `PhoneTransportPillLayoutTests` and the
  bottom-menu/panel layout suites, then physical iPhone observation, which is
  a separate gate.

## iPhone top bar and tool dock (`IPHNUX1107`)

- iPhone portrait (regular vertical size class) follows the commercial mobile
  editor pattern (owner 2026-11-07).
- **Top bar.** `UI/Release/Phone/PhoneEditorTopBarView.swift` carries Home, the
  project title (opens video info), undo, redo, Save (red while unsaved) and the
  emphasised Export.
  - It floats where the preview's rail sat, through `VideoPlayerPanelView.phoneTopBar`.
  - It replaces the rail's file status and close button. Canvas and Adjust sit just below it.
- **Bottom dock.** `UI/Release/Phone/PhoneToolDockView.swift` replaces the tab
  row with six categories: edit, subtitle, auto, style, voice, project.
  - A category opens its tools in the same row, with a back button.
  - Voice, a single-tool category, runs directly.
- **Catalog.** Identity and order live in
  `TaptionBottomMenuKit/PhoneToolCatalog.swift`. Every legacy tab-bar or More
  action has a destination there; `projectImport` was never shipped on iPhone.
- **State and wiring.**
  - The open category is session-only state in `UX/Release/PhoneToolDockStore.swift`.
  - `EditorCanvasView+PhoneToolDock.swift` maps each tool and top-bar action to the closures the old tab bar, More menu and transport ran.
- **Landscape** (phase 4) uses the same top bar, dock and sheets. Its geometry stays on the shared landscape split, where the subtitle list, playhead and split handle share one center X.
- **Undo and redo** (owner, 2026-11-08):
  - On iPhone, undo and redo live only in the top bar. The key column drops its history row (`TrackpadSpecialTouchAreaView.showsHistoryRow`), and the history tour step anchors to the top-bar pair.
  - iPad keeps the key-column row.
  - The collapsed pill's keyboard-edge undo is unchanged.
- **Proof:** `PhoneToolCatalogTests` and `PhoneSurfaceScreenshotUITests`.
- **iPhone popups as bottom sheets.** On iPhone the primary popups are a full-width bottom sheet, with a grabber that drags down to dismiss:
  - Settings, Subtitle Style, Auto Caption and Chapters, through `PopupViewportPolicy.primaryEditorLayout(phoneSheet:)`.
  - The overlay cards: Video Export, Project Export, Media Manager, Review Package, Avatar Packs and Video Info.
  - The placement itself is `taptionPhoneSheetPlacement`.
  - Gesture-anchored popups, the time editor, the marker memo, confirmation menus and Help keep their own placement.

## iPhone undo and redo placement (`PHNCHR1105`)

- Superseded on iPhone by IPHNUX1107: undo and redo are now in the top bar only.
- Portrait: undo and redo live in the touch widget's key column and the tab row
  carries no history icon. The collapsed pill adds undo only while the transport
  is locked to the keyboard edge, because the keyboard covers the key column.
- Landscape has no key column, so the tab row carries undo and redo.
- Save, Export and the tabs share one finger slot and one glyph treatment. Phone
  sheet rows use thin glyphs fitted into a square slot.
- Below 520 pt, `ProjectMenuPopupPlacement.cardWidth(containerWidth:)` spans
  Open Files and Video Export between the insets; wider containers keep the
  300 pt card. `CompactPopupSegmentedControl` uses equal segments when the
  titles fit and otherwise scrolls, keeping the selection in view.
- Proof: `PhoneTabBarCatalogTests`, `ProjectMenuPopupPlacementTests` and
  `PhoneSurfaceScreenshotUITests`, which also checks that the tab row carries
  history only in landscape.

## Editor agent requests (KOVER1218B)

- AI Settings owns the selected agent and session in EditorAgentConnectionView. The relay holds a ten-minute queue with one outstanding request. The editor retains no persistent agent credentials. Cloud recognition keys stay in their existing Keychain stores.
- Only an explicit approval routes an action to EditorCanvasView. Check availability in the editor, keep project media on device and keep the normal final confirmation for outputs. Ending a session invalidates pending approvals. Dispatched means the editor received the action. It does not prove completion.
- The development relay and its tests live in server/finalier-relay. The prototype is independent of Plan, the team chat and their credentials. No background execution guarantee.

### Editor actions and authenticated hub (BYOA1218D2)

- MGRBYOA002 · EditorAgentSettingsForm hosts BYOAAppSettings for finalier. The SDK owns manager registration and MCP and bridge counts. These do not indicate online presence or authorize an edit. EditorHubPanel owns recipient, allowed input choices, local preview and final approval. The manager owns PIN and biometric verification.
- EditorAgentTool owns argument validation. EditorCanvasView+AgentTools calls the editor's existing operations. AgentClipPreview retains local selection identity. The server receives numeric frame data only. Approval displays the requested operation and any supplied text or numeric input.
- The development relay's list_actions response names the allowed value formats and panel operations. A panel operation needs the underlying action grant as well. A plain panel request still opens the panel. Decisions bind the request ID to the action and value. File selection, sharing, cloud consent, subscription checks and project save prompts remain in the app.
- The optional central hub uses a separate authenticated product account. No account or host is inferred from the invitation endpoint. Keep hub offers scoped to the local preview and never resume a running job as a new edit. The development relay must not be exposed as a login service.

### Hub proposals and product tickets (HUBAUTH181)

- The signed-in product account layer supplies EditorHubIdentity. Its postTicket callback must send a bodyless, authenticated native POST to /v1/finalier/agent-ticket on the trusted product service. Only that service may mount productTicketEndpoint from server/finalier-relay/hub-ticket.mjs. The installation verifier must authenticate the bearer, map the owner and enrolled device, and confirm FINALiER entitlement and BYOA consent. The development relay cannot serve as that verifier.
- The private ES256 key stays on the product service. The central hub validates issuer, product and expiry. Model purposes are empty. The sign-in provider and trusted issuer registration remain external prerequisites.
- EditorHubOffers owns ephemeral proposal IDs. The active page publishes up to 50 offers. Input values are selected in the app and never sent in the proposal. EditorExportReceipt follows save_project and nine video, subtitle and text exports through TaskLocal dispatch and owner-specific picker or background job callbacks. A successful write or a retained result is required for completion. Other operations including analysis still acknowledge dispatch. A running job must never be executed again on reconnection.

### FINALiER connector boundaries (HUBRC51219)

- EditorHubIdentity.authenticated accepts a product account UUID, its approved tools and an access-token callback from the signed-in product layer. Set FINALIER_ACCOUNT_HOST only to the trusted product backend. The hub and product origins are separate. A missing account provider leaves the login gate closed.
- Mount productTicketEndpoint with installationAuthenticator on the product service. Verify a short-lived ES256 access token for finalier, then look up its active session by jti. Require subject and enrolled device equality, product entitlement, explicit consent and an allowlist. Use distinct verification and ticket signing keys. The public registration belongs with the hub operator. Never send a product access token to an agent.
- The optional REST adapter in server/finalier-relay/agent-bridge.mjs runs in the trusted connector, using the common bridgeClient with an individually issued REST grant. The authenticated product provider must inject a secure delivery callback. The owner chooses Pickle or Keyring and one tool per five-minute grant. Publish to that bridge only. Bind each alias to its own grant in secure storage. Only choices, preview and status are exposed. The server derives the requesting principal from that grant. Expiry or revocation requires a new explicit grant. The local Xcode project now pins the remote BOKKIBYOA SDK to 1.0.0-rc.6. The resolved revision is recorded in Package.resolved. App build and workflow execution against this pin remain unverified.
- Keep raw media, typed arguments, filenames, and result URLs on device. Retry only status delivery. Reopening the editor must never rerun a running operation. Process termination can lose unreported results. Approval is still required on device.
- EditorAgentExecution.swift owns local approval, one-time claims and successful result IDs per command. A clip edit requires readback of the same document, clip and new boundary. File output requires the editor result callback. The local workflow checks the stored proposal and receipt before completion. A dispatch-only action does not enter the completed state.

## Editor high-churn leaf stores (`PERF20X1226`)

- `UI/Release/Features/EditorStores/EditorStatusMessageStore.swift`, `EditorSubtitleLintStore.swift` and `EditorExportPresentationStore.swift` own footer/toast status text, async subtitle lint findings and export popup/picker presentation flags respectively. `ContentViewModel` forwards to them via non-`@Published` computed accessors so updates never fire root `ContentViewModel.objectWillChange`.
- `EditorLeafStoreBridges.swift`, `ContentViewExportPresentationHost` and `ContentViewProjectExportPopupHost` observe those stores at the consuming leaf views; `PublishedKeyPathPrewarm` registers all three stores to preserve the iPad Release main-stack budget.
- Proof: `EditorLeafStoreInvalidationTests`.
