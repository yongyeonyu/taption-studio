# Taption 00.01.82 (184)

- Release app version: `00.01.82`
- Document version: `00.01.82-ios`
- App build number: `184`
- Engine source contract: `TaptionCoreEngine 01.24.00`
- Video-output source contract: `TaptionVideoOutputKit 01.00.00`
- Frozen full-engine binary artifact: `01.18.00`
- WebM codec bridge: `TaptionWebMCodecs 1.1.0`
- Waveform library: `TaptionWaveformRuntime 01.09.00`
- Cut-analysis runtime: `TaptionCutAnalysisRuntime 1.3.0`
- Bottom-menu library: `TaptionBottomMenuKit 01.01.00`

## Changes

- Adds permissive AV1-in-WebM import through the pinned WebM bridge and the
  existing dav1d decoder, with content- and policy-bound atomic derivative
  caching. AV1 encoding and AV1 export remain unavailable.
- Rejects duplicate subtitle identities before canonical presentation restore
  and masks diagnostic source/reason fields before either JSONL logger writes.
- Adds the read-only AI Settings category with fixed Providers, Subtitle
  Learning and Correction Notes tabs, localized status copy and one
  parent-owned Apply/Cancel correction draft.
- Adds a provider-neutral, fail-closed subtitle translation proposal validator;
  no external provider, credential, network request or automatic mutation is
  connected.
- Adds deterministic 12 fps Touch Widget Help gesture illustrations with
  Reduce Motion handling, plus a real-component theme preview and corrupt
  custom-catalog recovery.
- Adds bounded engine-only WebRTC audio enhancement and exact ALAC derivative
  readback without connecting a project, player, waveform, export or UI route.
- Adds the transport-free `TaptionCoreEngine 01.24.00` edit-command planner for
  immutable dry-run proposals, locked/stale rejection and exact receipts. App
  Apply, Undo and save integration remain unavailable.
- Adds the fail-closed QE source-surface manifest generator and focused tests.

## Evidence status

- Diagnostic/privacy and duplicate-identity focused tests pass `109 / 109`;
  AV1/WebM route tests pass `42 / 42`.
- The clean-room edit planner Swift Testing suite passes `12 / 12`; QE manifest
  Python tests pass `12 / 12`, with `484` rows, `234` actionable rows and `53`
  named XCUITest mappings. Group reconciliation is still open, rendered iPad
  hierarchy is unverified and physical execution is not run.
- Candidate-focused Simulator XCTest passes `216 / 216`, including the version
  checkpoint; xcresult summary and the 216-minimum zero-execution gate pass.
  Localization generation/check, documentation validation, version agreement
  and `git diff --check` pass.
- Installed candidate app source commit:
  `fdfcb134fd3ef947fed240082bc49bb08bc0aaa5`. The signed Release embeds that
  exact clean provenance as `main@fdfcb134fd3e`; bundle metadata reads
  `com.taption.studio`, `00.01.82 (184)`, and strict code-sign verification
  passes. Executable SHA-256 is
  `965d0a13d04b57cba98343de48c4d57bb0addb9878baa5ad8ad7a39fc4ccff4c`.
- iPad Pro (12.9-inch) (6th generation) direct install, installed-app readback
  and launch pass at `00.01.82 (184)`, `builtByDeveloper=true`, PID `11510`.
  iPhone 14 Pro passes the same three gates with the identical Release app at
  PID `22287`. Device installed-app metadata does not independently expose the
  embedded source commit or executable hash, so no device-side SHA claim is
  made.
- Owner-finger touch, actual render, keyboard, VoiceOver, thermal, sustained
  performance and output-pixel gates remain separate and unproved.
- TestFlight upload, processing and Internal-group visibility are not requested
  and remain unproved for this candidate.
