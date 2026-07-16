# Subtitle Learning — reversible disable + UI-unification follow-up

Owner directive (2026-07-16, via KPD/action-item lane): *"subtitle learning UI가 이상하다.
일단 disable 하자. 나중에 구현하게 다른 페이즈로 액션아이템 넘겨. ui 메뉴 창 통일하라는거야."*

## ① Done — reversible disable

Single kill-switch: [`SubtitleLearningFeature.isEnabled = false`](../../ios/Taption/Core/Common/SubtitleLearning/SubtitleLearningFeature.swift).

- **Entry point hidden** — `systemCategoryContent` gates `subtitleLearningRow` behind the
  flag, so the settings popup shows **no** Subtitle Learning button
  (`button.settings.subtitle_learning`).
- **Presentation gated (defense-in-depth)** — `EditorCanvasView`'s `.sheet` for
  `SubtitleLearningHostView` presents only when the flag is on, so nothing can surface the
  host even if `isSubtitleLearningPresented` were set some other way.
- **Nothing deleted** — all `Core/Common/SubtitleLearning/*` models and
  `UI/Release/SubtitleLearning/*` views are retained. Re-enable = flip the flag to `true`;
  the entry point and sheet return unchanged.
- Tripwire test: `TaptionTests/Core/SubtitleLearningFeatureTests.swift`.

## ② Follow-up (register in planning queue — not implemented here)

"UI 메뉴 창 통일" — unify the app's **menu windows (popups/sheets)** to the phase 6 design
system (warm-graphite base + accent theme from C1, launch/brand from F1), *then* redesign and
re-enable Subtitle Learning on top of the unified chrome. This is a phase 6 charter item
(UI unification); the Subtitle Learning redesign rides on it once the menu-window pass lands.

Related: [C1 accent cyan sweep](theme/C1_accent_cyan_sweep_followup.md) and
[K1 settings/popup token unification](ui_tokens/K1_settings_popup_audit.md) are the concrete
sub-tasks of "menu-window UI unification" already scoped — the Subtitle Learning redesign
should follow those landing.
