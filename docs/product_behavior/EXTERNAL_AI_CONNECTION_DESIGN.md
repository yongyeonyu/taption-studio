# External AI Connection Design (BYOA)

Design for `FEAT-028`. Nothing here is shipped or implemented. The gate is
[`EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`](EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md):
external AI stays out of the release app until an explicit product and App
Review approval replaces that policy. Phases and open gates live in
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
| Jamo typing effect | Cumulative SRT entries that grow one keystroke at a time. Korean splits by jamo and includes the input-method transition states, not syllables. v1: the AI writes the cumulative SRT, picks the lines and sets the rhythm. A deterministic jamo engine is deferred because the effect is applied to selected lines only |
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
7. **Policy conflict.** The policy allows only a manual SRT round trip in beta
   and blocks API-key fields and a one-tap provider action until privacy,
   cost, cancellation, failure, audit log and rollback are designed. A
   user-owned key is allowed in principle under "Provider Mode Requirements",
   but the policy text and its machine-read header
   (`provider_credentials_in_release=false`) must be replaced by approval
   before Phase 1 code, not after.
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

## Plan

`FEAT-028` in `ACTION_ITEMS.md` holds the phases (0 design and gate, 1
connection, 2 batch polish, 3 review, 4 publishing and styling, 5 storyboard,
6 real time and learning). The comparison changes three things in that plan:

- Phase 0 must also settle items 2, 3, 6 and 7 above: one provider identity,
  a capability list that covers the features, the credential and transport
  owners, and the policy replacement.
- Phase 2 needs a new polish schema and chunking, not the v1 envelope as is.
- Phase 4 emphasis depends on resolving the speaker-colour collision first.
