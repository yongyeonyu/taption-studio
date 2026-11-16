---
name: taption-localize-ui
description: Add or change Taption user-visible menu, button, help, status, error, popup, filename-label, or accessibility text through the repository localization pipeline. Use for any UI-copy change on iPad or iPhone; do not hard-code shipping strings in Swift.
---

# Localize Taption UI text

## Select the language owner

1. Find the matching file under `Language/screens/*.json`.
2. Use `eng` as the required source and shipping base, and author `kor` in the
   same change for every shipping entry; a Korean public release may not ship
   `N/A` or machine-translated copy. Korean uses normal spacing such as
   `자동 자막` and `영상 분석`.
3. Preserve the reserved three-letter language fields and the existing schema.
4. Edit only the authored files under `Language/screens/`; the generated
   catalog is rewritten by `build_localization.py write`.
5. Reuse an existing semantic key when the meaning is identical; create a new
   key when behavior or accessibility meaning differs.

Do not place new shipping menu, button, help, status, error or accessibility
copy directly in Swift.

## Preserve UI behavior

- Keep iPad and iPhone behavior equivalent; only layout may differ.
- Give accessibility text the same localization ownership as visible text.
- Do not change product behavior merely to fit existing copy.
- Keep filename and export suffix behavior frame/data safe and localized only
  at the presentation boundary.

## Help copy

- Treat `Language/screens/help.json` as the Help source of truth and
  `Language/screens/help_tutorial_core.json` as the tutorial, welcome and
  chapter copy source. The full Help rule is
  `docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md` "Help 정책".
- Icon controls stay icon-only (`AGENTS.md`): put their meaning in the
  accessibility label/hint and Help, never in a visible caption or tooltip.
- Treat `HelpContent.swift` fallback topics as a fail-safe only.
- Do not run `ios/Scripts/sync_notion_help.py` until it writes the JSON source
  instead of replacing the Swift fallback.
- Update Help in the same change when a public feature, limitation or
  monetization rule changes.

## Validate

Run:

```bash
python3 ios/Scripts/build_localization.py check
```

Then run the smallest focused UI/copy test selected by
`docs/project_reference/CODEMAP.md`. Use `$taption-validate-change` when the
change also requires build, device or visible-behavior proof.
