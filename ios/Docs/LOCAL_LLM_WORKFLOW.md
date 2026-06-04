# Local LLM Workflow

## Goal

Use a cheap local model for repetitive coding chores, then let Codex do the
final reasoning, patching, and verification.

Default local model on this Mac:

- `deepseek-coder:6.7b`

## Division Of Labor

Local LLM should handle:

- test log summaries
- `git diff` summaries
- narrow single-file fix ideas
- TODO breakdowns for one small task
- candidate unit-test cases

Codex should handle:

- final patch decisions
- multi-file design changes
- regression review
- real file edits
- test execution and result interpretation
- handoff/morning report updates

## Safety Rules

- Treat local LLM output as a draft, not a source of truth.
- Do not let local LLM apply direct edits automatically.
- Keep prompts narrow; pass only the needed file snippets or logs.
- Prefer one file or one log at a time.
- If the task smells architectural, skip the local model and use Codex only.

## Script

Use:

```bash
Scripts/local_llm_delegate.sh --task summarize-log --prompt "Summarize the failing test log and list the top 3 likely causes." --file Reports/Logs/unit-tests.log
```

You can also pipe input:

```bash
git diff -- iPadSubtitleEditor/UI/Editor/ContentViewModel.swift | \
  Scripts/local_llm_delegate.sh --task review-diff --prompt "Summarize this diff and flag obvious risks." --stdin
```

## Output

The script writes:

- `Reports/LocalLLM/latest.md`
- `Reports/LocalLLM/latest.json`
- timestamped copies under `Reports/LocalLLM/`

Codex should read those drafts, decide what is useful, then make the real
changes and run validation.
