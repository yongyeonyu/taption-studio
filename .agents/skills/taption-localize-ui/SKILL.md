---
name: taption-localize-ui
description: Add or change Taption user-visible menu, button, help, status, error, popup, filename-label, or accessibility text through the repository localization pipeline. Use for any UI-copy change on iPad or iPhone; do not hard-code shipping strings in Swift.
---

# Localize Taption UI text

## Select the language owner

1. Find the matching file under `Language/screens/*.json`.
2. Use `eng` as the required shipping base.
3. Preserve the reserved three-letter language fields and the existing schema.
4. Keep user-visible app strings English. Korean names in discussion use normal
   spacing such as `자동 자막` and `영상 분석`.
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

- Treat `Language/screens/help.json` as the Help source of truth.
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
