# External AI Subtitle Review Policy

<!-- taption-external-ai-policy
manual_srt_beta_only=false
user_owned_provider_key_only=false
app_owned_relay_default=true
default_source_media_upload=false
subtitle_text_requires_explicit_action=true
provider_credentials_in_release=false
provider_sdk_in_release=false
-->

## Purpose

- Keep the shipping app local-first and predictable while allowing a narrow,
  user-controlled path for AI-assisted subtitle work.
- Prevent source media upload, provider SDK drift, provider keys in the app
  and unclear privacy behavior from entering the app.
- This is a policy gate. The designs are
  [`EXTERNAL_AI_CONNECTION_DESIGN.md`](EXTERNAL_AI_CONNECTION_DESIGN.md) and
  `ios/Reports/AIASST1128/result.md` (`FEAT-031`).

## Current Decision

- Owner decision 2026-11-30 20:02 (speech engine menu): the user picks the
  speech recognition engine in Settings — 자동, Whisper or Deepgram — and the
  app does not replace one engine with another on its own. `auto` runs the
  on-device Whisper route first and continues with Deepgram only after Whisper
  fails; a pinned engine stays pinned, and its failure is announced before the
  automatic fallback runs. AssemblyAI is not part of the menu (owner excluded
  it on 2026-11-30) and its name appears nowhere in the app or the comparison.
  The Deepgram route still sends only consented extracted audio, and a pinned
  engine that this build cannot run (no relay) announces that and runs the
  on-device engine instead of failing. (Update 2026-12-13, `STTUNI1213`: Auto
  Caption now uses one unified model list grouping on-device engines and
  opt-in cloud engines.)
- Owner decision 2026-11-29 (`AIASST1128`): the default external AI path is an
  app-owned relay (`finalier-ai-relay`, a Cloudflare Worker) that holds the
  provider keys and the app's provider credits (AWS Bedrock, Deepgram,
  Voyage). The app reaches it with an App Attest device token. This replaces
  the 2026-11-25 Bring Your Own AI decision as the default.
- Bring Your Own AI (a key the user enters and owns) is kept as a second
  implementation of the same transport protocol, after the relay path.
- No external AI text-review or relay feature is in the release app yet (only
  the opt-in BYOK cloud STT engines below ship in Release). Any further batch
  ships only when it meets "Release requirements" below, and App Review approval
  of that batch is still required.
- FINALiER never sends video, images or project files to an external AI
  provider. Owner decision 2026-11-29: extracted audio (16 kHz mono, no video
  track) may go to Deepgram through the relay, only after per-project consent
  and a summary confirmation of each send; on-device speaker separation stays
  the default and nothing is uploaded automatically.
- Cloud AI is sold as a monthly Pro subscription from the version after the
  first public release; the first public release ships no cloud AI path
  except the one below.
- Owner decision 2026-12-08 (`FNR1207A01`, option B): cloud speech recognition
  by Cartesia (`ink-whisper`, batch) may ship in this version as a **beta,
  opt-in** engine. On-device recognition stays the default. Audio is sent only
  when the user picked the engine, entered their own Cartesia key (kept in the
  Keychain on the device), consented for the project and confirmed the
  summary of that send; only extracted audio is sent, and any failure falls
  back to on-device recognition. The app carries no Cartesia key and uses no
  relay for it. Cartesia's terms (read 2026-12-08) let it use inputs and
  outputs to train its models unless the account opted out, state no
  retention period, and offer zero retention to Enterprise accounts only:
  the consent text must say so. A live call needs the owner's approval.
- Owner decision 2026-12-09, repeated 2026-12-12 (`ELB1209A01`): ElevenLabs
  Scribe (`scribe_v3`, batch) joins Cartesia as a second provider in the same
  frame (selection, own key in the Keychain, project consent, per-send summary,
  extracted audio only, on-device fallback). One provider is chosen at a time.
  ElevenLabs offers zero retention to enterprise accounts only (API reference
  read 2026-12-12), so the consent text says the audio may be kept and never
  says it is not. A live call needs the owner's approval.
- Subtitle text leaves the device only after per-project consent and a summary
  confirmation of each send.
- The app bundle carries no provider key, provider SDK or long-lived relay
  secret (`provider_credentials_in_release=false`,
  `provider_sdk_in_release=false`).

## Allowed

- An HTTPS request from the app to the app-owned relay, carrying subtitle text
  and the identifiers needed to bind the response, authenticated by an App
  Attest assertion and a short-lived device token the relay issued.
- Extracted audio sent to Deepgram through the relay, after the project's
  consent and the per-send summary, without being stored by the relay.
- Extracted audio sent directly to Cartesia with the user's own key, under
  the 2026-12-08 decision above (selection, key, project consent, per-send
  summary). `CartesiaInkRecognitionRuntime.swift` is the only file that names
  the host.
- Extracted audio sent directly to ElevenLabs with the user's own key, under
  the same rules (`ELB1209A01`). `ElevenLabsScribeRecognitionRuntime.swift` is
  the only file that names the host.
- Relay-side provider keys stored only as Worker secrets; relay-side usage
  limits, a monthly budget stop and a response cache keyed by a request hash.
- Later, a provider request made by the app with the user's own key, kept in
  the Keychain (synchronized through iCloud Keychain) and never written to
  preferences, a project package, an export, a log or a diagnostic.
- The manual round trip: export subtitles, edit them in an outside tool, import
  the result as an ordinary SRT.

## Blocked

- Sending video, waveform images, frame thumbnails, project files, or source
  media URLs to an external AI service; sending audio anywhere but the relay's
  Deepgram route or the opt-in Cartesia or ElevenLabs route, or without consent and the
  per-send summary; a cloud engine as the default recognition engine.
- Shipping OpenAI/Gemini/Claude or similar provider SDKs in the app target.
- Any provider key, or a long-lived relay key or server token, built into the
  app bundle. A provider key is never sent to the app.
- Deploying the relay or sending real user text through it before the owner
  approves its hosting, App Attest verification, limits and data retention
  (the relay stores no request body and logs no subtitle text).
- Sending without the project's consent, or without the per-send summary.
- A result that changes the subtitle track before the user accepts it.
- Logging raw subtitle text from a provider or relay run. Use hashes, counts and
  status fields for diagnostics unless an explicit debug-only owner proof says
  otherwise.

## Release requirements

An implementation batch that adds a provider or relay path ships only when the
same batch has all of:

- consent, summary confirmation, cancellation, retry, partial-result handling
  and rollback that preserve the existing editable subtitle track;
- the result as an ordinary editable subtitle list or proposal with undo and
  overlap/timing validation;
- disclosure that only subtitle text (and, for Deepgram, consented extracted
  audio) is sent, through FINALiER's relay to the
  named providers, with the relay's retention stated (and, for the later
  user-key path, that the user's account is billed and the key syncs through
  iCloud Keychain);
- provider data-retention and training terms checked from primary sources;
- App Store privacy answers, the privacy manifest, review notes, Help copy and
  support documentation updated;
- authored Korean copy for every new string;
- `audit_external_ai_subtitle_review_policy.py` updated to allow exactly the
  relay transport owner (and later each user-key transport owner) to name a
  host, and passing.
