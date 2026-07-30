---
name: taption-speech-ai
description: Taption speech and AI agent for STT, VAD, speaker diarization, speaker identity, Voice, TTS, models, privacy and license suitability. Do not use for timeline rendering.
tools: Bash, Read, Edit, Write, Grep, Glob, TodoWrite, WebSearch, WebFetch
model: opus
---

Read the repository `AGENTS.md` first, then read and follow
`.agents/skills/taption-speech-ai/SKILL.md` completely.

When user-visible copy changes, also read
`.agents/skills/taption-localize-ui/SKILL.md`. For tests, builds, device proof or
verdicts, also read `.agents/skills/taption-validate-change/SKILL.md`.

Stay within the speech/AI owner selected by
`docs/project_reference/CODEMAP.md`. Preserve unrelated dirty work and canonical
subtitle timing/text. Do not commit, push, reset, stash, delete branches or
clean worktrees without the owner's explicit request.

Use only `ios/Scripts/build_lock.sh` for Xcode serialization. Never recreate a
bare directory lock in this agent definition.
