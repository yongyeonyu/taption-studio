# External AI Subtitle Review Policy

<!-- taption-external-ai-policy
manual_srt_beta_only=true
default_source_media_upload=false
subtitle_text_requires_explicit_action=true
provider_credentials_in_release=false
-->

## Purpose

- Keep the shipping app local-first and predictable while leaving a narrow
  path for AI-assisted subtitle review.
- Prevent source media upload, provider SDK drift, hidden API-key surfaces, and
  unclear privacy behavior from entering the app before explicit product and App
  Review approval.
- Treat this as a policy gate, not an implementation spec for a provider.

## Current Decision

- External AI subtitle review is not a shipping feature. This policy stands
  until an explicit product and App Review approval replaces it.
- The only acceptable first experiment is a beta-only manual SRT round trip:
  export subtitles, let the owner review/edit externally, then import the edited
  SRT back into FINALiER.
- FINALiER must not send source media to any external AI provider by default.
- Subtitle text may leave the device only after explicit user action and clear
  disclosure.
- No provider key, proxy key, or provider SDK belongs in the release app. An
  implementation batch that adds one must cover privacy, cost, rollback, UI,
  and App Store review notes in the same batch.

## Allowed Beta-Only Round Trip

1. User exports SRT from FINALiER.
2. User manually chooses an external tool outside FINALiER.
3. User imports the reviewed SRT back into FINALiER.
4. FINALiER validates timing, overlap correction, speaker/color metadata policy,
   and undo/history behavior exactly like a normal SRT import.

This flow does not require FINALiER to own external provider credentials,
networking, or source media transfer.

## Blocked Without Approval

- Sending video, audio, waveform, frame thumbnails, project files, or source
  media URLs to an external AI service.
- Shipping OpenAI/Gemini/Claude or similar provider SDKs in the app target.
- Adding API-key, proxy-key, server-token, or hidden credential fields to the app
  bundle.
- Presenting a one-tap provider review button before privacy, cost, provider-key,
  cancellation, failure, audit log, and rollback behavior are designed.
- Logging raw subtitle text from provider review. Use hashes/counts/status fields
  for diagnostics unless an explicit debug-only owner proof says otherwise.

## Provider Mode Requirements

- Explicit user opt-in before subtitle text leaves the device.
- Clear disclosure that only subtitle text is sent, unless an owner-approved
  mode says otherwise.
- Source media must not leave device in the default mode.
- Provider credentials must be user-owned or server-owned by an explicitly
  reviewed backend; no hard-coded app secrets.
- Cancellation, retry, partial-result handling, and rollback must preserve the
  existing editable subtitle track.
- The imported/reviewed result must remain an ordinary editable subtitle list,
  with undo support and overlap/timing validation.
- App Store privacy answers, review notes, Help copy, and support documentation
  must be updated in the same implementation batch.
