# Taption Feature Development Specification

This document defines target feature boundaries and feature-centered
development rules. It supplements, but does not replace,
[AGENTS.md](AGENTS.md), [CODEMAP.md](docs/project_reference/CODEMAP.md), or the
UI-free engine contract in
[API_CONTRACT.md](ios/Packages/TaptionCoreEngine/API_CONTRACT.md).

## Product Direction

Taption is no longer only a subtitle editor.

Target vision:

```text
Video -> Subtitle -> Script -> Recording -> AI Voice -> Translation
      -> Storyboard -> Publishing
```

Each capability must exist as an independent Feature.

## Feature List

### Timeline Feature

Owns the playback timeline, clip arrangement, playhead, and frame accuracy.

### Subtitle Feature

Owns subtitle editing, timing, merge, split, and formatting.

Subtitle is not Script.

### Script Feature

Owns the narration script independently from subtitles.

### Recording Feature

Owns voice recording sessions.

### Voice Generation Feature

Owns Chatterbox and future voice providers.

Never couple the app directly to Chatterbox. Always use a
`VoiceGenerationProvider` interface.

### Voice Timing Feature

Matches generated or recorded voice to the target clip duration.

VoiceFit belongs here.

### Storyboard Feature

Owns chapter cards and topic organization:

- Topic sections
- Drag ordering
- Section rename
- Navigation

Does not own timeline editing.

### Translation Feature

Owns subtitle and script translation.

### Publishing Feature

Owns export package generation and future YouTube publishing.

## Feature Ownership Rules

Each Feature owns only:

- Domain
- Store
- Commands
- Presentation
- UI
- Tests
- `FEATURE.md`

Never share mutable state between Features.

Communication must happen through Commands or immutable snapshots.

## Future Feature Order

1. Storyboard
2. Translation
3. Voice Generation
4. Voice Timing
5. Publishing

Timeline and Subtitle remain stable until later.

## Development Rules

- One Feature per Codex task.
- Never combine refactoring and feature implementation.
- No Feature may directly modify another Feature's internal state.
- Stable engines belong in Swift Packages.
- Future frozen engines may become XCFrameworks.
