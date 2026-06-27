# Decisions

Use this directory for durable, repo-level decision records that need to remain
easy for future sessions to find.

Good candidates:

- architecture boundary changes
- validation policy changes
- release/version policy changes
- desktop-parity exceptions that affect multiple future tasks
- product-scope decisions that alter how `ACTION_ITEMS.md` should be interpreted

Do not use this directory for:

- temporary planning notes
- generated logs or reports
- one-off debugging scratch
- private/local machine notes

When a durable decision is added later, use a dated, descriptive markdown file
name such as `2026-05-27-validation-policy.md` and link it from
`docs/workflow_operations/HANDOFF.md` or `docs/planning_queue/ACTION_ITEMS.md` if it changes current practice.

No standalone decision records are stored here yet.
