# External AI Subtitle Review Policy

<!-- taption-external-ai-policy
manual_srt_beta_only=false
user_owned_provider_key_only=true
default_source_media_upload=false
subtitle_text_requires_explicit_action=true
provider_credentials_in_release=false
provider_sdk_in_release=false
-->

## Purpose

- Keep the shipping app local-first and predictable while allowing a narrow,
  user-controlled path for AI-assisted subtitle work.
- Prevent source media upload, provider SDK drift, app-owned keys and unclear
  privacy behavior from entering the app.
- This is a policy gate. The design is
  [`EXTERNAL_AI_CONNECTION_DESIGN.md`](EXTERNAL_AI_CONNECTION_DESIGN.md).

## Current Decision

- Owner decision 2026-11-25: Bring Your Own AI is the approved direction. The
  app may call a provider with a key the user enters and owns. This replaces
  the earlier manual-SRT-only decision.
- No external AI feature is in the release app yet. One ships only in a batch
  that meets "Release requirements" below, and App Review approval of that
  batch is still required.
- FINALiER never sends source media to an external AI provider.
- Subtitle text leaves the device only after per-project consent and a summary
  confirmation of each send.
- The app bundle carries no provider key, proxy key, server token or provider
  SDK (`provider_credentials_in_release=false`,
  `provider_sdk_in_release=false`). The only credential is the user's own key.

## Allowed

- A provider request over HTTPS made by the app with the user's key, carrying
  subtitle text and the identifiers needed to bind the response.
- The user's key in the Keychain, synchronized through iCloud Keychain (owner
  decision 2026-11-25). The key is never written to preferences, a project
  package, an export, a log or a diagnostic.
- The manual round trip: export subtitles, edit them in an outside tool, import
  the result as an ordinary SRT.

## Blocked

- Sending video, audio, waveform, frame thumbnails, project files, or source
  media URLs to an external AI service.
- Shipping OpenAI/Gemini/Claude or similar provider SDKs in the app target.
- Any key, proxy key or server token built into the app bundle or fetched from
  an app-owned server.
- A relay or backend that handles user subtitle text before its owner, hosting,
  authentication and data retention are reviewed and approved by the owner.
- Sending without the project's consent, or without the per-send summary.
- A result that changes the subtitle track before the user accepts it.
- Logging raw subtitle text from a provider run. Use hashes/counts/status
  fields for diagnostics unless an explicit debug-only owner proof says
  otherwise.

## Release requirements

An implementation batch that adds a provider path ships only when the same
batch has all of:

- consent, summary confirmation, cancellation, retry, partial-result handling
  and rollback that preserve the existing editable subtitle track;
- the result as an ordinary editable subtitle list or proposal with undo and
  overlap/timing validation;
- disclosure that only subtitle text is sent, that the user's provider account
  is billed, and that the key syncs through iCloud Keychain;
- App Store privacy answers, the privacy manifest, review notes, Help copy and
  support documentation updated;
- authored Korean copy for every new string;
- `audit_external_ai_subtitle_review_policy.py` updated to allow exactly the
  transport owner to name a provider host, and passing.
