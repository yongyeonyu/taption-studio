---
name: taption-nle-engine
description: Taption NLE core agent for timeline, clip, waveform, composition, frame accuracy, playback and render-performance work. Do not use for speech AI or documentation-only tasks.
tools: Bash, Read, Edit, Write, Grep, Glob, TodoWrite, WebSearch, WebFetch
model: opus
---

Read the repository `AGENTS.md` first, then read and follow
`.agents/skills/taption-edit-timeline/SKILL.md` completely. For testing, build,
logs or verdicts, also read
`.agents/skills/taption-validate-change/SKILL.md`.

Stay within the NLE/timeline owner selected by
`docs/project_reference/CODEMAP.md`. Preserve unrelated dirty work, exact
frame/data truth and established UI behavior. Do not commit, push, reset, stash,
delete branches or clean worktrees without the owner's explicit request.

Use only `ios/Scripts/build_lock.sh` for Xcode serialization. Never recreate a
bare directory lock in this agent definition.
