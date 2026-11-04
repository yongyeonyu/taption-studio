# THMPOL1104 — FEAT-001 theme and editor-chrome polish

Date: 2026-11-04. Scope: `docs/planning_queue/ACTION_ITEMS.md` FEAT-001.
Simulators only (iPad 11 `52BE3304…`, iPhone 17 Pro `587D7D88…`); no device.
Nothing committed.

## Cause

FEAT-001 asked for theme contrast, restrained accent use, surface hierarchy,
waveform identity, typography hierarchy and shared transport/bottom-menu
treatment "under one palette and metrics ownership change". Measurement first:

- Contrast: `ios/Scripts/audit_theme_contrast.py --check` over all 36 built-in
  themes plus the custom seed measures 5,402 text/graphic pairs (plus 148
  state-fill/decorative rows) with **0 failures before the change**
  (`contrast-before/`). Tightest pairs: electric-lime-dark
  `status.destructive@elevated` 4.51/4.5, watercolor-split
  `caption.mutedText@elevated` 4.52/4.5, cobalt-split
  `icon.subtitleEditorClose@elevated` 3.03/3.0. Nothing to fix; no threshold
  touched.
- Typography: every chrome text role already resolves through
  `taption-design-tokens.json` → `TaptionTypographyMetrics` (screen title 18,
  section 16, body/button 14, timecode 12, metadata 11); nothing to migrate.
- Screenshots (`before/`, populated `start-ch2`, iPad + iPhone, Obsidian Gold
  default, Hanji Afterglow light, Velvet Signal dark) showed two things the
  numbers do not: (1) `popupBorder` was `accentPrimaryBorder`, so every popup
  command row and secondary popup button wore the theme accent at 0.65 — five
  gold-outlined rows in the Project menu competing with the one primary
  button and the selected state (same in brown on Hanji, orange on Velvet);
  (2) the default theme's waveform `#D0D6DC` was a cool near-white, the same
  family as the playhead tail and primary ink, so the waveform had no
  identity in a gold theme.
- Surfaces (app/panel/toolbar/elevated/recessed steps), the transport island
  per-leaf hues (play/pause/edit fills are search-mode signals pinned by
  `transportSearchModesStayDistinctReadableAndInTheirFamilies`) and the
  bottom-menu vs transport icon weights were inspected and left as authored.

## Solution (owner-level only, no call-site sweep)

| Path | Change |
|---|---|
| `ios/Taption/UX/Common/EditorChromePalette.swift` | `popupBorder` = `primaryText.opacity(light 0.66 / dark 0.34)` instead of the primary accent. Consumers (`TaptionPopupCommandRow`, `TaptionPopupMenuActionStyle`, `PlayheadKnobActionPopupView`, playhead bubble) are unchanged. |
| `ios/Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/editor-theme-palettes.json` | `blue` (Obsidian Gold) `timeline.waveform.onDark` `#D0D6DC` → `#E3D9B6` (warm parchment in the gold family). Only this leaf; no ID, order or schema change. |
| `ios/TaptionTests/UX/EditorChromePaletteWCAGContrastTests.swift` | New `popupRowHairlineIsNeutralAndPerceptibleOnEveryTheme()`: rendered row hairline ≥ 1.6:1 on `popupBackground` for all 37 palettes, hairline ≠ accent, default waveform > accent B and ≥ 3:1. |
| `ios/TaptionUITests/ThemePolishScreenshotUITests.swift` | New evidence test: three themes via the shipped Settings gallery seam (`button.settings.accent_theme.<id>`), editor + Project menu/More sheet + Media Manager + Review Package + Avatar Packs, PNGs to `TEST_RUNNER_THEME_SHOT_OUT_DIR`. |
| `docs/planning_queue/ACTION_ITEMS.md` | FEAT-001 entry updated (other uncommitted edits untouched). |

Not changed: `TimelineWaveformGPUScene`, `TimelineSegmentSurfaceHostView`,
subtitle rendering, burned-in export, canvas colors, any geometry, persisted
identifiers, `EditorThemeContrastPolicy`, `TaptionDesignTokenCatalog`,
`TaptionSettingsComponentTokens`, boundary doc (ownership unchanged).

Contrast of the changed values: waveform on app `#141519` 12.45 → 12.92, on
recessed 13.26 → 13.76, on panel 11.51 → 11.94 (accent B 10.72, still
out-ranked). Popup row hairline rendered on `popupBackground` (0.65 × wash, composited):
Obsidian Gold 1.98:1, Hanji 2.43:1, Velvet 1.95:1 (decorative floor 1.6). `contrast-after/`: 0 failures.

## Side-by-side (before/ → after/)

- `ipad-blue-menu`, `ipad-velvet-signal-dark-menu`, `iphone-*-menu`: five
  accent-outlined rows → neutral ink hairlines; title icon, primary button and
  selection keep the accent.
- `ipad-blue-editor` / `iphone-blue-editor`: waveform cool grey → warm
  parchment; playhead and ink unchanged.
- `*-media-manager`, `*-review-package`, `*-avatar-packs`: secondary buttons
  lose the accent ring; primary button unchanged. Hanji (light) rows are
  warm-grey hairlines, not blue-grey.

## Acceptance criteria and evidence

| Criterion | Evidence |
|---|---|
| Every built-in theme clears 4.5:1 text / 3:1 graphic on the measured pairs | `contrast-after/summary.md` 0/5,402; package `EditorThemeContrastPolicyTests` 46/46 (`pkg-tests-after.log`, `swift test` under the build lock; the package suites are not in the Taption scheme) |
| App rendered-role matrix | `unit-theme-ipad.xcresult`: `EditorChromePaletteWCAGContrastTests` 4/4 (incl. the new hairline test), `EditorChromePaletteWhiteModeContrastTests` 35/35, `EditorThemePaletteCatalogTests` 15/15, `EditorInterfaceSettingsTests` 55/55, `EditorInterfaceUserSettingsStoreTests` 10/10, `PopupViewportPolicyTests` 14/14, `MenuStyleConsistencyTests` 3/3, `TaptionArchitectureBoundaryTests` 5/5 |
| Pinned theme values | `approvedThemePairsStayPinned`, `newThemeContractsStayExact`, `luminousNature…Anchors`, `currentEqualValuesRemainSeparateAndWaveformStaysMoreProminent` all pass unchanged |
| Screenshots | `before/` 30 PNG, `after/` 30 PNG (`shots-after-*.xcresult`, one test each, passed) |

Total app run: 154 tests, 153 passed, 1 failed —
`TaptionStudioSoftVisualSystemTests/appOwnedPopupPanelsShareTheMainScreenCardChrome()`
expects `KeyboardShortcutsHelpView.swift` to use `.taptionMainScreenPopupChrome(`;
that file and the test are untouched here (last change `32c435e35`, Help
rebuild). Pre-existing, not fixed in this request.

## Not proved / open

- Owner visual review on a physical device: open gate. Simulator PNGs only.
- The default theme's cool-neutral surfaces were not warmed; the spec's
  "warm-neutral surface hierarchy" would change the signature surfaces of
  Obsidian Gold and needs the owner's call.
- Transport island hue count (cyan play, mint edit, gold align, red silence)
  left as authored; they are search-mode and tool signals pinned by tests.
- `AISS_FORCE_EDITOR_INTERFACE_SETTINGS_JSON` cannot pick a theme for a
  start-state project (project-embedded settings win on open), so the UI test
  uses the Settings gallery; one theme per `xcodebuild` run (a second launch
  in one runner never reports ready).


## Review after the first pass (2026-11-04)

- The one failure reported as pre-existing, `appOwnedPopupPanelsShareTheMainScreenCardChrome()`, came from this session's Help
  rebuild `32c435e35`: chrome moved to `HelpScreenView`. The test's three owner lists now name that file.

## Combined evidence after all six features

- iPad 11 simulator, `regression-ipad.xcresult`: 127 of 127. `TaptionStudioSoftVisualSystemTests`, `MenuStyleConsistencyTests`,
  `BottomMenuPresentationTests`, `PhoneTabBarCatalogTests`, the focused suites of FEAT-012, 009, 014, 017, 022, the architecture
  boundary, the version checkpoint and `HelpPracticeUITests/testTheTourOpensTheExampleProjectFirst`.
- Release stack gate on STK-iPhone17Pro: passed at 896 KB with all six features in.
- The full test suite was not run.
