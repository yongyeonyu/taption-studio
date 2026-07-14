# RELEASE v01.02.38

Release app version: `01.02.38`
Document version: `01.02.38-ios`
App build number: `270`

## Changes

- Adds per-language Subtitle Learning and a versioned Word Correction Note,
  including opt-in post-recognition application and persistent edit-derived
  rule suggestions.
- Connects shipped language-policy availability to the bundled registry and
  keeps custom policies fail-closed behind held-out validation, enablement and
  the pinned Python/Swift parity receipt.
- Adds editor lint highlighting using the resolved custom, built-in or generic
  packaging policy. Local edits lint only the D1 changed span; bulk publishes
  use the intentional full-document fallback.
- Implements on-device spell checking, capability-gated Foundation Models
  grammar rewriting, and Apple Translation sessions for bilingual SRT/FCPXML
  export. Unsupported devices or language packs preserve the original text.
- Keeps every enhancement text-only and outside the timeline interaction path;
  subtitle timing and frame-grid seams remain unchanged.

## Validation

- Python/Swift canonical parity: compact-character cases and packaging fit both
  byte-identical; receipt SHA-256
  `686420b508d18d58bda37be6a5c1bc09c59dbc6c1f71af92b7b613f6d71d1822`.
- Focused subtitle-learning plus adjacent timeline/frame-grid/undo suites:
  `147/147 PASS`, failures `0`, skipped `0`. Settings → Subtitle Learning →
  Correction Note simulator navigation: `1/1 PASS`.
- `git diff --check`, version validation and generic Debug/Release builds PASS.
- Connected-iPad Debug install/launch/readback PASS at `01.02.38 (270)`.
  The direct framework probe passed spell correction, installed-pack Korean to
  English translation and capability-gated grammar rewrite with actual changed
  output. Evidence:
  `ios/Reports/Automation/20260715-035156-subtitle-learning-probe-final-latest.jsonl`.
- Physical XCUI navigation could not start because Xcode timed out enabling
  device Automation Mode; no product assertion failed. No TestFlight upload is
  claimed for this build.
