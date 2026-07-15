# iPhone support — scoping map

> Status: superseded on `2026-07-13`. Release now targets iPad + iPhone and the
> approved product contract keeps shared algorithms/UX with device-specific
> layouts. Current remaining device proof belongs only in
> `docs/planning_queue/ACTION_ITEMS.md`; the material below is retained as the
> historical pre-implementation scoping record.

Read-only scoping for `ipad-portrait-refinement-and-iphone-support`. Goal: let
implementation be split into conflict-free sub-lanes across 크직원1/2/3 without
colliding on owned or Dex-zone files. **No source was edited to produce this.**

## Headline

iPhone is **not a ground-up build** — a large amount of compact/phone plumbing
already exists and works. The shipping blocker is **configuration**, and the
biggest *behavioral* risk is **iPhone landscape**, which currently falls into
the iPad-landscape layout whose minimum sizes don't fit a phone.

## What already EXISTS (works today, do not rebuild)

| Area | Where |
|---|---|
| Phone editor layout | `EditorPhonePortraitLayout` (`EditorWidgetLayoutTypes.swift:206`) + `makePhonePortraitLayout` (`EditorWidgetLayout+PadPortrait.swift:28`) — full vertical stack, self-contained |
| Layout-mode selection | `EditorWidgetLayout.swift:16` `mode(for:)` — width `<700` portrait → `.phonePortrait` |
| Phone bottom bar | `PhoneBottomMenuBarView.swift` (overflow menu + scaled transport), dispatched at `SharedEditorBottomMenuViews.swift:97` |
| Compact home | `CompactPhoneHomeView`, wired `ContentView.swift:38` (`idiom == .phone`) |
| Top-banner compaction | `EditorWidgetLayoutTypes.swift:345` `paidPublicReservedHeight(…usesPhonePortraitTopCompaction:)` → 0 on phone portrait |
| Compact popups | Settings / style / speaker / shortcuts panels branch on `horizontalSizeClass == .compact` |
| Phone tuning | render-window margins (`SubtitleSegmentRenderWindow.swift:17`), block-label suppression, STT inline-progress hide, keyboard-dismiss overlay (`KeyboardNavigationOverlayPolicy.swift:505`) |
| Orientation (runtime) | `TaptionOrientationPolicy.supportedMask` already permits phone portrait+landscape; Debug `TARGETED_DEVICE_FAMILY = "1,2"` |

## What is MISSING / iPad-only (the actual work)

| # | Gap | Location | Blocking? |
|---|---|---|---|
| 1 | Release ships iPad-only | `project.pbxproj:479` `TARGETED_DEVICE_FAMILY = 2` (Debug is already `1,2`) | **YES — hard ship gate** |
| 2 | No iPhone orientation key | `Info.plist` has only `UISupportedInterfaceOrientations~ipad`; no base / `~iphone` | YES |
| 3 | No phone editor UI mode | `EditorUIMode.resolve` (`EditorUIMode.swift:66`) returns `nil` for `.phonePortrait` / `.keyboardFocused` | Likely (verify what consumes nil) |
| 4 | No phone orientation mask | `TaptionOrientationPolicy.swift:8` — `.phone` inherits iPad fallback; stale "iPad-only" comment `:21` | Medium |
| 5 | **iPhone landscape unfit** | landscape → `.padLandscape` whose minimums (minVideoWidth 280, minSubtitleWidth 320, minSegmentsHeight/TopHeight 220 — `EditorWidgetLayout+PadLandscape.swift:13-49`) exceed a phone budget | **Highest behavioral risk** |
| 6 | Width-only `700` threshold | `EditorWidgetLayout.swift:20` — no idiom awareness (iPad narrow multitasking also hits phone path) | Low |
| 7 | Popup dims reuse iPad-compact | style 390/638, speaker 360×430, settings 340/420/500, shortcuts 340 — tuned for iPad split view, not 375pt phone | Medium (cosmetic/fit) |
| 8 | Sheets untuned | `ContentView` sheets have no `.presentationDetents` for compact height | Low (cosmetic) |

## Ownership boundaries

| File | Owner | iPhone lane may edit? |
|---|---|---|
| `project.pbxproj` (device family), `Info.plist` | config | **FREE** |
| `TaptionApp.swift` (scene root), `TaptionOrientationPolicy.swift` | none | **FREE** |
| `PhoneBottomMenuBarView.swift` | none | **FREE** |
| `ContentView.swift` (root/home wiring) | none (verify) | **FREE (verify)** |
| Style/Settings/Shortcuts popup views | none per map | **FREE (verify)** |
| `EditorUIMode.swift` | editor-layout family | **coordinate 크직원2** |
| `EditorWidgetLayoutTypes.swift`, `EditorWidgetLayout+Pad{Landscape,Portrait}.swift`, `EditorFrameLayout*.swift` | **크직원2** | coordinate |
| `EditorWidgetLayout+KeyboardEditing.swift` | **크직원1** | coordinate |
| `SharedEditorBottomMenuViews.swift` (`transportLiftAdjustment`/`locksPlaybackTransportToKeyboardEdge`) | **크직원1** | coordinate |
| `EditorCanvasView+Widgets.swift` | **크직원1 + Dex adjacency** (Timeline symbols) | double-locked |

## Proposed conflict-free sub-lane split

**Lane iP-A — Ship enablement (FREE, no coordination, do first)**
- `pbxproj` Release `TARGETED_DEVICE_FAMILY` 2 → 1,2
- `Info.plist` add `~iphone` (or base) `UISupportedInterfaceOrientations`
- `TaptionOrientationPolicy` add `.phone` mask case + fix stale comment
- (optional) `.presentationDetents` on `ContentView` sheets
- Gate: **do not merge until real-iPhone device test passes** (flips on all phone paths at once).

**Lane iP-B — Phone editor mode + landscape fit (coordinate 크직원2)**
- `EditorUIMode.resolve` phone case (gap #3)
- iPhone-landscape: either phone-scaled minimums in `+PadLandscape` or a new phone-landscape branch off the `700` threshold (gap #5, #6). Highest-risk item.

**Lane iP-C — Phone bottom-menu / transport safe-area (coordinate 크직원1, + Dex review)**
- Phone transport docking / keyboard-lift interaction in `SharedEditorBottomMenuViews` + `EditorCanvasView+Widgets` + `EditorWidgetLayout+KeyboardEditing`. Double-locked — schedule with 크직원1 and Dex.

**Lane iP-D — Compact popup dimension tuning (FREE-ish, parallel)**
- Verify/tune style/settings/speaker/shortcuts popups against 375pt (SE) and notched safe areas (gap #7). No owned files if the map holds.

## Risk / device-gate checklist

- [ ] **iPhone landscape** (gap #5) — verify the editor doesn't break when padLandscape minimums exceed screen; this is the top risk.
- [ ] Smallest supported phone (SE / 375pt) — popup fit, transport bar overflow, no horizontal clipping.
- [ ] Notched + home-indicator phones — safe-area top/bottom, banner compaction.
- [ ] Portrait ↔ landscape rotation on device (orientation mask + relayout).
- [ ] Hardware-keyboard connect on phone (mask switches to landscape-only per policy).
- [ ] Dynamic Type large sizes on narrow width.
- [ ] Enabling Release device family exposes ALL untested phone paths simultaneously — keep Lane iP-A behind a device-proof gate before release.

## Recommendation

Sequence: **iP-A (config, FREE)** and **iP-D (popups, FREE)** can start immediately
and in parallel. **iP-B** needs a 크직원2 handshake (landscape is the real design
work). **iP-C** is double-locked (크직원1 + Dex) — schedule last. The only genuinely
hard *new* design is iPhone landscape (gap #5); everything else is config +
refinement of existing phone plumbing.
