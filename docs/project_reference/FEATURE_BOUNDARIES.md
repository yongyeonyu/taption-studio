# Taption feature ownership contract

This contract applies to every net-new feature after the current stabilization
baseline. It prevents feature state, async lifecycle, persistence and UI
coordination from accumulating in the app-wide `ContentViewModel` extension
set.

## Define the boundary before source edits

Before implementation, add the feature's exact primary owner and focused tests
to `CODEMAP.md`. Select one owner for each required layer:

| Responsibility | Default source shape |
|---|---|
| UI state, intents, presentation model and coordinator | `ios/Taption/UI/Release/Features/<Feature>/` |
| UI-free policy, timing, algorithms and resource decisions | the closest `Core/Engine/`, `Core/Release/` or `ios/Packages/` domain |
| Project schema, codec and migration | the closest `Core/Common/Project/` owner |
| App composition bridge | a narrow `ContentViewModel+<Feature>.swift` adapter |
| Focused proof | matching unit tests plus the required simulator or physical lane |

Use only the layers the feature actually needs. A feature folder is an ownership
boundary, not permission to create duplicate policy or storage.

## ContentViewModel boundary

`ContentViewModel` may:

- construct the feature owner from existing app dependencies;
- route user intent into the feature coordinator;
- project immutable feature presentation state into existing views;
- apply an explicit feature result to the owning project/document API.

`ContentViewModel` must not become the feature's:

- state machine or navigation lifecycle;
- model-download, analysis-job or cancellation owner;
- cache, retry, debounce or resource-pressure policy;
- persistence schema, codec or migration implementation;
- algorithm or duplicate source of timing/frame truth.

Feature-owned async work must have cancellation, stale-result rejection,
memory/thermal handling and a single publication owner before it is connected
to the app model.

## Target app composition

Grow the app through independently testable owners rather than additional
shared mutable `ContentViewModel` state. Introduce only the owners needed by an
approved feature, using this target composition as the direction:

```text
AppCoordinator
├── ProjectStore
├── MediaStore
├── TimelineStore
├── TranscriptStore
├── SubtitleStore
├── SpeechAnalysisStore
├── SpeakerStore
├── StyleStore
└── ExportStore
```

- Stores own domain state and mutations through explicit commands.
- Cross-feature reads use immutable snapshots with a named generation.
- Cross-feature writes route through the destination owner's command API.
- A presentation packet may combine snapshots for one screen, but it may not
  become a second mutable document.
- Transcript, Subtitle, Script, Translation, edit decisions, Voice Clip and
  Word Motion remain separate domain meanings even when one derives another.

Extract an existing responsibility only when an approved feature or reproduced
bug needs that boundary. Project persistence and canonical Transcript are the
first extraction candidates after current stabilization; do not start a
whole-app rewrite.

## Integration gate

A net-new feature is not ready to merge until:

1. `CODEMAP.md` names its owners and focused proof;
2. the feature can be tested without constructing unrelated app subsystems;
3. its app bridge contains composition and result application, not hidden
   feature state;
4. project-format changes have explicit compatibility and migration behavior;
5. disabling or removing the feature restores the prior workflow without stale
   tasks, caches or UI state;
6. source FPS, frames, subtitle timing, project data and export truth remain
   unchanged unless the owner explicitly approved that product-contract change.

## Avatar speech animation boundary

Avatar speech animation is derived presentation data. It must never mutate
canonical audio, subtitle text, subtitle timing, speaker identity or VAD frame
truth.

- `SpeakerAvatarVoiceEnvelope` owns the immutable per-cue amplitude samples and
  source-frame VAD decisions.
- `SpeakerAvatarFrameResolver` owns the UI-free speech/silence gate, mouth
  intensity and deterministic tile selection. An authoritative silent VAD frame
  must resolve to one stable neutral tile with no transition.
- `ContentViewModel+SpeakerAvatarPerformance.swift` only composes waveform and
  authoritative VAD snapshots into cue metadata. VAD completion is routed once
  through `ContentViewModel+WaveformSpeechRegionResultApplication.swift`.
- `SubtitleMetadataSidecar` persists cue animation metadata, while
  `AISSProjectVADAssetStore` persists the detector result and detector key. A
  reopened project must therefore reproduce the same silence boundary and
  mouth response without reinterpreting the media.
- Projects without stored VAD decisions retain deterministic energy/subtitle
  fallback behavior; this compatibility path cannot be reported as an
  authoritative silence result.

## Existing code

Do not perform a wholesale legacy refactor merely to satisfy this contract.
Keep stable behavior intact. Apply the boundary when a new feature begins, and
extract an existing responsibility only when that feature or a reproduced bug
requires the same owner. Each extraction remains its own reviewed change.
