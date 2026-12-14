# External AI Connection Design (BYOA)

Design for `FEAT-028`. Phases 1–4 (connection, batch polish, translation
review, speaker/glossary/sound/publishing/shorts/Q&A and emphasis proposals:
`BYOA1130P1`, `BYOA1204P2`–`P3`, `BYOA1213P3`–`P9`, `EMPH1213S3`) are in `main`
behind the closed AI tab in Release; the `W10` real-key check and Phases 5–6
remain open. The gate is
[`EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`](EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md):
the owner approved the user-owned-key direction on 2026-11-25, and each
implementation batch still has to meet that policy's release requirements.
Phases and open gates live in
`docs/planning_queue/ACTION_ITEMS.md` (`FEAT-028`); this document owns the
design decisions and the code comparison only.

Source: owner and Pickle discussion of 2026-11-25, bridge directive
`AIX1125A01`.

## Concept

- Cut analysis and Whisper stay on the device. An external AI only polishes
  text at the end.
- Bring Your Own AI: the app provides the connection. Intelligence and cost
  belong to the user's own AI account, which matches the one-time purchase.
- A chat subscription is not API access. The settings copy must say that an
  API key is billed by the provider separately; plan-specific credit claims are
  not written into the app because they change outside the app.
- Subtitle text leaves the device, so consent is per project or per session.
  Original media, audio, waveform, thumbnails and project files never leave.
- Every feature returns a proposal the user accepts. AI never edits the
  timeline by itself (`FEAT-006`).

## Architecture decisions

1. **Batch first.** Local recognition finishes, the whole subtitle text goes
   out once, and the AI returns polished chunks in order so the whole context
   is used while results apply progressively.
2. **Real time later.** It needs a Mac daemon that calls the LLM API directly.
   A foreground relay socket works, but iOS blocks the background case and
   Whisper itself needs the foreground.
3. **Two connection paths.**
   - Direct API key: the user adds their own key and the app calls the API.
     Owner decision 2026-11-25: this path comes first.
   - Relay/MCP: an external agent (Claude Code, Pickle) works through a relay
     server. Follows only after the direct path is proven.
4. **No embedded key or provider SDK.** Credentials are user-owned.

## Providers

| Provider | First release state |
|---|---|
| Claude (Claude API, then Claude Code through the relay) | First, enabled |
| Pickle | Batch polish only; it is conversational and cannot stay connected |
| ChatGPT, Gemini, Muse | Listed in the menu, disabled |

## Features

| Feature | Decision |
|---|---|
| Subtitle polish (core) | Error fixes, line breaks, speaker fixes, context repair of Whisper misrecognition |
| Punctuation rule | Remove periods; restore `!`, `?`, `~` and similar marks Whisper drops or gets wrong |
| Translation review | Apple on-device translation translates, the external AI reviews (`FEAT-015`) |
| Bracketed descriptions | SDH-style cues such as (laughter), (applause), (light footsteps) |
| Jamo typing effect | Cumulative SRT entries that grow one keystroke at a time. Korean splits by jamo and includes the input-method transition states, not syllables. Built in the app (`JAM1125A01`): a deterministic jamo engine, per-line selection in the editor, a project speed, and cumulative SRT and video export. An AI task could only propose which lines get it; behavior in [`boundaries/export-video.md`](../project_reference/boundaries/export-video.md) “Jamo typing effect boundary” |
| Auto emphasis | SRT only: bold, italic, underline and `<font color>`. No size or typeface change |
| YouTube chapters | AI proposes title and time range; the app shows them and exports the `00:00 Title` block |
| Title and description | From the transcript; one publishing-metadata bundle with chapters |
| Thumbnail copy | One click-worthy line from the transcript |
| Scene/subtitle order and storyboard | Scenes come from cut-boundary analysis with matched subtitles. The AI proposes reorders (chronological first, then alternatives such as hook first). Each proposal is a non-destructive project variant cut only at scene boundaries. Two modes: suggest only, or receive a whole edited storyboard, including gathering scattered lines and marking unneeded parts (`FEAT-018`). The manual storyboard was stopped because it could not be read at a glance |
| Shorts extraction | Find a span whose hook and ending fit in 60 seconds; return clip boundaries and subtitles |
| Transcript Q&A | Query-based span lookup on top of the existing subtitle search |
| Speaker-label context fix | Flag spans where the alternating speaker label does not fit the context (`BUG-002`) |
| Learning loop | Store timing, speaker rate and line-break findings on the device for the next recognition |
| AI-built project glossary | Extract terms and proper nouns; one glossary feeds STT correction, translation and TTS |

## Code comparison (2026-11-25, source at `8b7f723d4`)

Read, not built or run.

### Usable as designed

- `SubtitleTranslationProposal.swift`, `SubtitleTranslationTrack.swift` and
  `SubtitleTranslationTrackStore.swift`: request/proposal validation, stale
  source detection and the atomically published sidecar already exist.
  Translation review needs the least new work.
- `AISettingsTab` already has `providers`, `subtitleLearning` and
  `correctionNotes`, shown from `EditorSettingsPopupView+AISettings.swift`. The
  AI tab exists; the work is a connection section inside it, not a new tab.
- `AIProviderAvailability` already has `consentRequired`, `connected` and
  `error`, which cover the opt-in and connection-check states.
- Chapters: `YouTubeChapterExport` builds the description block from
  chapter-kind timeline markers. An AI chapter proposal becomes markers.
- Glossary: `WordCorrectionGlossary.swift` parses and exports
  `wrong,preferred[,language]` CSV.
- `SubtitleLintEngine` (in `TaptionSubtitleLearningKit`, 15 finding kinds) can
  check an AI result deterministically before it is shown.

### Differences from the directive

1. **`futureApproved` is one enum case, not a slot.** `AIProviderID` has
   `appleFoundationModels`, `downloadedLocalLLM`, `chatGPTOpenAI`, `gemini`
   and `futureApproved`. Claude, Pickle and Muse each need a new case, and
   `AISettingsContractTests` pins the registry.
2. **Two provider enums.** `SubtitleTranslationProviderID` (`apple`,
   `local_llm`, `external_manual`, `openai`) is persisted as track provenance
   and is separate from `AIProviderID`. A new provider must be added to both or
   the two must be mapped in one place.
3. **Capabilities are too coarse.** `AIProviderCapability` has only
   `translation`, `proofreading` and `training`. Chapters, metadata,
   storyboard, emphasis and Q&A have no capability to register against.
4. **The envelope is translation-specific, not reusable as is.** Its schema
   name, `targetLanguageTag`, `translatedText` and fixed instruction are for
   translation. It rejects any response that adds, removes, splits, merges or
   reorders cues and it carries no timing or speaker. Polish that only rewrites
   text fits the pattern with a new schema. Bracketed descriptions (new cues),
   the typing effect (many cues from one), reorder and Shorts do not fit and
   need their own result types.
5. **Batch size.** The envelope caps a request at 500 cues and 512 KB. "Send
   the whole subtitle file" needs app-side chunking with a shared context
   field for long videos.
6. **No credential or transport owner exists.** The app has no Keychain use,
   and `URLSession` appears only in the two model installers. The AI Settings
   boundary states that no secret store is introduced. A Keychain owner, an
   API client and their boundary entry are all new, and the boundary text must
   change in the same batch.
7. **Policy conflict (resolved 2026-11-25).** The policy allowed only a manual
   SRT round trip in beta and blocked API-key fields. The owner replaced it
   with the user-owned-key policy; `audit_external_ai_subtitle_review_policy.py`
   checks the new flags. The audit still forbids a provider host anywhere in
   app source, so Phase 1 must allow exactly the transport file in that audit
   in the same batch.
8. **`<font color>` already means speaker.** `SRTSpeakerColorCodec` reads a
   whole-line `<font color>` as a speaker colour and strips font tags on
   import. Colour emphasis collides with speaker colour, and no code keeps
   `<b>`, `<i>` or `<u>`. Emphasis needs an export-only inline-span model that
   stays apart from speaker colour.
9. **No storyboard code.** No source file mentions a storyboard. The reorder
   and variant features start from nothing and depend on `FEAT-018`.
10. **`TaptionSpeechServerCore` is a contract package only.** By its own
    boundary it owns DTOs and the route order and cannot claim Studio parity
    without the runtime adapter and a real fixture. It is a place for the Mac
    daemon to attach, not a working runtime.
11. **Logging.** The policy forbids logging raw subtitle text from provider
    review. Diagnostics for every phase use hashes, counts and status only.

### Missing connection points

- Per-project consent record: where it is stored and how it survives project
  copy and iCloud sync.
- A relay server: owner, hosting, authentication and data retention are
  undefined. It is a backend the policy requires to be "explicitly reviewed".
- Privacy manifest, App Store privacy answers, review notes and Help copy for
  subtitle text leaving the device.
- Korean authored copy for every new string.

## Architecture (ADR, `AIX1125P00`)

**Status:** accepted by the owner 2026-11-25 for Phase 0; the default path
was changed on 2026-11-29 (see "Superseding decision" below). No app transport
code exists.
**Deciders:** owner.

### Superseding decision (2026-11-29, `AIASST1128`)

The owner secured provider credits (AWS Bedrock, Deepgram, Voyage) and chose
option C, an app-owned relay, as the **default** path; option A (user key)
stays as the second implementation of the same transport protocol, after the
relay. The cost objection below no longer applies because the credits and the
relay's monthly budget stop bound the app's spend. The relay's open items
(hosting, App Attest verification, limits, retention) are designed in
`ios/Reports/AIASST1128/result.md` (`FEAT-031`); deploying it and sending real
text still need the owner's approval. The policy flags changed in the same
decision (`user_owned_provider_key_only=false`, `app_owned_relay_default=true`).
The text from "Context" to "Consequences" is the 2026-11-25 record, kept as
history; where it conflicts with this section, this section wins.

### Context

The app has no credential store and no provider transport, two provider
enums, a translation-only interchange envelope and a policy that allowed only
a manual SRT round trip. The first paid release is a one-time purchase, so
recurring provider cost cannot sit with the app. `PERF-001` already tracks the
link surface, and a new package needs its own allowlist and proof
(`boundaries/architecture.md`).

### Options considered

| | A. Direct HTTPS with a user key | B. Provider SDK in the app | C. Relay server first |
|---|---|---|---|
| Complexity | Medium: one transport file per provider | Low to write, high to keep | High: backend, auth, retention |
| Cost owner | User's provider account | User's provider account | Server cost falls on the app |
| Review surface | Text out, user key in Keychain | Third-party SDK and its privacy manifest | A backend that handles user text |
| Link surface | `URLSession` only | Grows (`PERF-001`) | `URLSession` only |
| Works offline of our infrastructure | Yes | Yes | No |

**Decision: A.** B is blocked by the policy and adds link surface for nothing
the app needs beyond one request shape. C needs a backend whose owner, hosting
and retention are undefined, and it moves cost to the app, which the purchase
model cannot carry. C stays the second path inside Phase 1 for agents that
cannot be called directly (Claude Code, Pickle).

### Owner decisions (2026-11-25)

- The API key syncs through iCloud Keychain so one entry serves the user's
  iPad and iPhone.
- Consent is per project, stored on the device, plus a one-line summary
  confirmation before every send.
- Before a send the app shows amount only (cue count, character count) and
  that the user's own account is billed. No price table lives in the app.
- The policy is replaced now, ahead of Phase 1.

### Components

All owners are new. None lives in `ContentViewModel`. UI-free owners go under
`ios/Taption/Core/Release/ExternalAI/`, the feature UI under
`ios/Taption/UI/Release/Features/ExternalAI/`. No new package in Phases 1 to
5; extraction is reconsidered when the Mac daemon (Phase 6) needs the same
types.

| Owner | Owns | Does not own |
|---|---|---|
| `ExternalAICredentialStore` | One Keychain generic-password item per provider, synchronizable, readable only while unlocked; save, read, delete, presence check | Any copy in `UserDefaults`, the project package, logs or diagnostics |
| `ExternalAITransport` (protocol) and one implementation per provider | The HTTPS request over an ephemeral `URLSession` (no cache, no cookies), streaming, cancellation, mapping provider errors to a small typed set | Prompts, chunking, document state. It is the only file allowed to name a provider host |
| `ExternalAITaskEnvelope` | Versioned request/result per task kind: schema, request and generation IDs, source revision, stable cue IDs, shared context. Unknown fields are rejected, as in translation v1 | Transport, credentials. Translation v1 stays as it is |
| `ExternalAIChunkPlanner` | Deterministic split of cues into bounded chunks with context overlap | Network, state |
| `ExternalAIProposalValidator` | Per-task checks: source revision still current, only known cue IDs, a text-only task changes no timing, speaker or order; then `SubtitleLintEngine` | Applying anything |
| `ExternalAIConsentStore` | Per-project consent keyed by project ID in app storage on the device | The `.finalier` package: consent never travels with a copied or shared project |
| `ExternalAIRunCoordinator` | The run state machine and progress; hands an accepted proposal to the existing subtitle command as one undo step | Subtitle arrays, autosave, timeline |
| AI settings connection section | Key entry, connection check, provider rows from the registry | A second provider list |

### Flow

```text
subtitle snapshot (revision N)
  -> consent check (project) -> summary confirmation (this send)
  -> chunk planner -> envelope per chunk
  -> transport (user key from Keychain) -> streamed result per chunk
  -> validator (revision N still current? ids? lint) -> proposal
  -> user review -> accept -> subtitle command, one undo
```

Run states: `idle`, `consentRequired`, `confirming`, `running(progress)`,
`proposalReady`, `applied`, `failed(reason)`, `cancelled`.

### Rules

- **Identity.** `AIProviderID` is the one provider identity and gains a case
  per provider. `SubtitleTranslationProviderID` stays as the persisted
  provenance vocabulary because its raw values are on disk in track sidecars;
  values are added, never renamed. One mapping function next to the registry
  joins the two, and a test fails when a provider has no mapping.
- **Capabilities.** A capability is added in the phase that ships it, not
  ahead of time. Polish registers under the existing `proofreading`.
- **Failure and interruption.** The subtitle track is untouched until the user
  accepts. Completed chunks stay as a partial proposal after a failure or
  cancel. A run needs the foreground; on background expiration it cancels and
  keeps completed chunks. An edit that changes the source revision makes the
  proposal stale and it cannot be applied.
- **Diagnostics.** Counts, hashes, durations and status only. Subtitle text
  and the key never reach a log, an analytics event or a crash report.
- **Removal.** Deleting the key or revoking consent returns the app to the
  prior workflow with no task, cache or UI state left behind
  (`FEATURE_BOUNDARIES.md` "Integration gate").
- **Tests.** Every owner is tested through an injected protocol (transport,
  credential store, consent store) without the network or the editor.

### Consequences

- Easier: every later phase is a new task kind on the same owners.
- Harder: the key now leaves the device through iCloud Keychain, so the
  privacy copy, review notes and Help must say so; a synchronizable item
  cannot be device-only. Verify sync behaviour on two devices in Phase 1.
- To revisit: a package when the Mac daemon arrives.

## Phase 1 implementation (`BYOA1130P1`)

- Owners as in "Components": `ExternalAITransport` (shared protocol),
  `ExternalAIClaudeTransport`, `ExternalAICredentialStore`,
  `ExternalAIConsentStore` and the `ExternalAIConnectionCoordinator`/section
  view; registered in `boundaries/speech-analysis.md`.
- Connection check: one `GET https://api.anthropic.com/v1/models/claude-opus-5-5`
  with `x-api-key` and `anthropic-version: 2026-10-21`. It proves the key and
  model access without generating tokens, so the check costs the user nothing.
  Provider errors map by error type, then status code, to a typed failure; the
  provider's message text is never read into the app.
- Registry: `claude` (user key enabled, no capability), `chatgpt-openai`,
  `gemini`, `muse`, `pickle` (listed, disabled). `future-approved` stays.
- The policy audit allows exactly `ExternalAIClaudeTransport.swift` to name
  `api.anthropic.com` and nothing else.
- In `main` since `22867e344`, including the `ContentView` hookup of the
  saved project package (`externalAIProjectURL`).
- Not yet: the relay transport, task envelopes, sending text, the per-send
  summary (Phase 2) and Help/privacy/review copy. Open gates are in
  `FEAT-028` and `BUG-009` of `ACTION_ITEMS.md`.

## Phase 3 architecture (ADR `BYOA1213P3`)

**Status:** Accepted for implementation 2026-12-13 (owner's "BYOA 구조설계 및
구현"); the AI tab stays closed, so nothing here reaches users yet.
**Deciders:** the owner (대표님).

### Context

- Phase 2 shipped two tasks, polish and translation review, behind the closed
  AI tab. Each has its own task file, its own Claude request and its own
  copy of the same run state machine (`ExternalAIPolishCoordinator`,
  `ExternalAITranslationReviewCoordinator`: consent → confirm → chunked run →
  stale check → proposal → accept as one Undo).
- Phase 3 adds three tasks: speaker-label context review (`BUG-002`), the
  project glossary, and bracketed sound descriptions. Copying the state
  machine three more times makes five copies of the code that guards consent,
  staleness and cancellation, the part that must never drift.
- Constraints that do not move: text only leaves the device after the per-send
  confirmation; the AI proposes and the user accepts; an accepted proposal is
  one Undo step; a stale snapshot is refused; only the transport file names the
  provider host; no provider text reaches a log or the UI unvalidated; speaker
  names are the user's data.
- A text model cannot hear the audio. It can say a laugh is likely from the
  words around it, but not where the laugh is.

### Decision

1. **One generic run engine.** `ExternalAIProposalTask` describes a task as
   pure values (snapshot, chunking, the answer it expects, validation into
   changes). `ExternalAIProposalCoordinator<Task>` is the only state machine;
   it carries the consent, confirmation, revision, cancellation and accept
   rules once. The request is a closure the session supplies from the
   transport, so tests need no network.
2. **Each task owns three files**: the task values (Core), the Claude request
   (`ExternalAIClaudeTransport+<Task>.swift`, the only file of the task that
   sees provider bytes), and the session that maps the document in and the
   accepted changes out through one model mutation seam (one Undo).
3. **Speaker review sends no names.** Distinct speakers become opaque labels
   (`A`, `B`, …) for the request and are mapped back on the device; the answer
   may only pick one of those labels. Rows whose lines carry different
   speakers are not sent.
4. **The glossary is a proposal list, not an edit.** Accepted terms go to the
   existing glossary owner (`WordCorrectionGlossary` rules) so one list feeds
   correction, translation and TTS. No new store.
5. **Sound descriptions take their timing from the device.** Apple's on-device
   sound classifier (`SoundAnalysis`, built-in laughter/applause/music classes)
   finds when; the external AI may only word the cue in the subtitle language.
   A cue never comes from text alone.
6. **Polish and translation review move onto the engine later**, one at a
   time, each with its existing tests unchanged. They are not rewritten in
   this batch.

### Options considered

| | A. Copy the coordinator per task | B. Generic engine + task values (chosen) | C. One "do everything" prompt |
|---|---|---|---|
| Complexity | Low per task, grows with every task | Medium once, low per task | Low code, high validation |
| Safety rules | Five copies to keep equal | One place | One place, but one answer must satisfy every validator |
| Cost to the user | Per task | Per task | One call, but a failure loses all results |
| Testability | Each copy tested again | Engine tested once with a fake task | Hard: answers mix kinds |

**A** is how Phase 2 started; it was fine for two tasks. **C** saves calls
but a single bad field rejects the whole proposal and the user cannot choose
per task. **B** keeps each task small and the rules in one place.

### Consequences

- Easier: a new task is three small files and its tests; consent, staleness
  and cancellation behave the same everywhere.
- Harder: the engine is generic Swift (associated types); task authors read
  one protocol first.
- Revisit: moving polish and translation review onto the engine; whether the
  relay transport (`FEAT-031`) implements the same request closures.

### Action items

1. [x] Engine: `ExternalAIProposalTask`, `ExternalAIProposalCoordinator`, tests
   with a fake task (consent, confirm, stale, cancel, partial failure, accept).
2. [x] Speaker review: task values with label mapping, Claude request, model
   seam `applySubtitleBulkSpeakerEdits` (one Undo), session, section in the
   AI tab (DEBUG preview only), tests.
3. [x] Glossary: task values, Claude request, accept into the glossary owner
   (`BYOA1213P4`).
4. [x] Sound descriptions: on-device detection first (`SoundAnalysis`), then
   the wording task (`BYOA1213P5`). The cue is prefixed to the row the sound
   overlaps; cues as their own rows in empty time stay open.
5. [x] Move polish and translation review onto the engine (`BYOA1213P6`;
   their coordinators are thin wrappers that keep the Phase 2 state shape).
6. [ ] `W10` real-key check before any of this is shown outside DEBUG.
7. [x] Phase 4 publishing text (`BYOA1213P7`): one request for chapters,
   title, description and thumbnail copy. Chapters may start only at a
   subtitle row (first at 0:00, at least 10 s apart) and become chapter
   markers through `applyProposedChapterMarkers` (one Undo; a frame that
   already has a chapter title is kept). Text goes to the clipboard. Long
   transcripts are sampled into one request under 40,000 characters.
8. [x] Phase 4 Shorts spans (`BYOA1213P8`): up to three runs of whole rows,
   8–60 s, no overlap; times come from the rows. Accepted spans become
   start/end memo markers (`applyProposedMemoMarkers`, one Undo); the video
   is not cut. A transcript over 40,000 characters sends its beginning.
9. [x] Phase 4 transcript Q&A (`BYOA1213P9`): question plus every row in
   chunks; up to five matched rows per chunk with a short note. Results are
   navigation only (select the subtitle, move the playhead, list stays
   open); the document never changes.
10. [x] Emphasis: design record
    [`SUBTITLE_EMPHASIS_DESIGN.md`](SUBTITLE_EMPHASIS_DESIGN.md) (`EMPHDS1213`)
    (accepted 2026-12-13; in source since 391, `EMPH1213S1`–`S6`): a separate
    text-anchored layer apart from speaker colour, shown in SRT, preview and
    video, made by AI and by hand.

## Plan

`FEAT-028` in `ACTION_ITEMS.md` holds the phases (0 design and gate, 1
connection, 2 batch polish, 3 review, 4 publishing and styling, 5 storyboard,
6 real time and learning). The comparison changes three things in that plan:

- Phase 0 settled items 2, 3, 6 and 7 above in "Architecture": one provider
  identity, capabilities added per phase, the credential and transport owners,
  and the policy replacement. App Review approval stays open.
- Phase 2 needs a new polish schema and chunking, not the v1 envelope as is.
- Phase 4 emphasis depends on resolving the speaker-colour collision first.
