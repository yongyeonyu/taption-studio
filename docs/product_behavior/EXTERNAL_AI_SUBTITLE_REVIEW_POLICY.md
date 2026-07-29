# External AI Subtitle Review Policy

## Purpose

- Keep the first public release local-first and predictable while leaving a
  narrow future path for AI-assisted subtitle review.
- Prevent source media upload, provider SDK drift, hidden API-key surfaces, and
  unclear privacy behavior from entering the app before explicit product and App
  Review approval.
- Treat this as a policy gate, not an implementation spec for a provider.

## Current Decision

- External AI subtitle review is not a first-public-release feature.
- The only acceptable first experiment is a beta-only manual SRT round trip:
  export subtitles, let the owner review/edit externally, then import the edited
  SRT back into Taption.
- Taption must not send source media to any external AI provider by default.
- Subtitle text may leave the device only after explicit user action and clear
  disclosure.
- No provider key, proxy key, or provider SDK belongs in the release app until a
  future implementation batch covers privacy, cost, rollback, UI, and App Store
  review notes.

## Allowed Beta-Only Round Trip

1. User exports SRT from Taption.
2. User manually chooses an external tool outside Taption.
3. User imports the reviewed SRT back into Taption.
4. Taption validates timing, overlap correction, speaker/color metadata policy,
   and undo/history behavior exactly like a normal SRT import.

This flow does not require Taption to own external provider credentials,
networking, or source media transfer.

## Blocked Until Future Approval

- Sending video, audio, waveform, frame thumbnails, project files, or source
  media URLs to an external AI service.
- Shipping OpenAI/Gemini/Claude or similar provider SDKs in the app target.
- Adding API-key, proxy-key, server-token, or hidden credential fields to the app
  bundle.
- Presenting a one-tap provider review button before privacy, cost, provider-key,
  cancellation, failure, audit log, and rollback behavior are designed.
- Logging raw subtitle text from provider review. Use hashes/counts/status fields
  for diagnostics unless an explicit debug-only owner proof says otherwise.

## Future Provider Mode Requirements

- Explicit user opt-in before subtitle text leaves the device.
- Clear disclosure that only subtitle text is sent, unless a future owner-approved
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

## Source-Surface Audit

Run:

```bash
python3 ios/Scripts/audit_external_ai_subtitle_review_policy.py --require-pass
```

The audit is intentionally narrow:

- It allows local Whisper model IDs such as `openai/whisper...`.
- It rejects provider SDK/package links, external AI API URLs, provider API-key
  literals, and provider SDK imports in the release app source.
- It requires this policy document to keep the beta-only manual SRT boundary and
  no-source-media-upload contract visible.

### Editing guard for this file

`ios/Scripts/audit_external_ai_subtitle_review_policy.py` hard-codes this file's
path and greps it (case-insensitively) for four phrases. Rewording any of them
turns the audit red, so keep these substrings intact:

- `beta-only manual SRT`
- `must not send source media`
- `only after explicit user action`
- `no provider key`

Verified 2026-07-29: the audit runs green — all five gates
(`policy_document_present`, `manual_srt_policy_documented`,
`no_default_source_media_upload_contract`, `no_external_ai_provider_sdk_packages`,
`no_external_ai_runtime_api_surface`) report `true` with zero findings, so no
provider SDK, API-key literal, or external AI runtime surface exists in the app
source today.
