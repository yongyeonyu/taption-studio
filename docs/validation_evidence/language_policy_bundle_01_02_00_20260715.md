# Language Policy Bundle 01.02.00 Evidence

- Date: `2026-07-15 KST`
- Canonical owner: AI Subtitle Studio
- Active profile: `kor_lora+kor_dl`
- Policy version: `01.02.00`
- Canonical bundle SHA-256:
  `efbcab2136e186e93e9384fbd2c1eee4a58b45d46b0c9b7a2c3f3071bd7b02ad`
- Source revision:
  `55cf75c11ca95f64e4f83e3cedae62af3544074e929e992dbe310d99bc1c9e3f`
- Training completion: `52/52`, `30,240` unique truth rows, `194` media,
  `707` deterministic non-overlapping windows
- Korean boundary lexicon: preferred-after `40`, avoid-after `40`,
  preferred-context `32`

## Vendored Files

- `generic_policy.json`
- `kor_dl.json`
- `kor_lora.json`
- `language_policy_manifest.json`
- `language_policy_registry_v1.json`
- `symbol_policy.json`

All six files are byte-identical to the canonical AI Subtitle Studio source.
The manifest verifies the five payload files fail-closed; the manifest itself
is included in the canonical bundle hash.

## Verification

- Python canonical parity command reports `status=PASS`,
  `canonical_byte_parity=true`, `policy_version=01.02.00`, and the bundle hash
  above.
- Python parity tests: `2/2 PASS`.
- `swift test --package-path ios/Packages/TaptionSubtitlePolicy`:
  `6/6 PASS`.
- Generic iOS Debug build with signing disabled: `BUILD SUCCEEDED`.
- Runtime watcher and automatic policy replacement remain disabled.

## Open Proof

- No physical iPhone/iPad install or visual behavior proof is claimed by this
  source-only transfer.
- On the next requested device proof, verify Help shows
  `LoRA Policy v01.02.00`, Korean routes to `kor_lora+kor_dl`, non-Korean input
  routes to generic policy, and exact cut edges remain immutable.
