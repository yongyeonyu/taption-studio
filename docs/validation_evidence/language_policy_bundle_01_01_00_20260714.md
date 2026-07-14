# Language policy bundle 01.01.00

Date: 2026-07-14
Implementation: `61105025f`

## Contract

- Canonical owner: AI Subtitle Studio
  `core/subtitle_policy/profiles/language_policy_manifest.json`.
- Active identity: `01.01.00`, bundle SHA-256
  `a3c30b3adaacaff2d8e51d2a4b4a92c3b1182e0ecbfe4af32f5df2e9ed4dbd48`.
- Korean aliases (`ko`, `ko-KR`, `kor`, `korean`) resolve to
  `kor_lora+kor_dl`.
- Unknown/non-Korean language tags resolve to `generic_policy`; Korean LoRA,
  DL and boundary lexicon are not loaded. Generic character limits are 1.5x
  Korean: target `24...30`, hard `39`, natural break `14`, orphan `6`.
- `cut_exact` is first and immutable; gap bridge cannot cross a cut. Korean DL
  cannot mutate STT text.
- Shared `symbol_policy` removes exactly one terminal ASCII period per subtitle
  line while preserving decimal/version/URL/email internal periods, ellipsis
  and non-ASCII periods.
- The remaining 44/52 truth inputs can produce a reviewed `01.02.00` candidate;
  no watcher or runtime auto-replacement is present.

## Implementation

- `TaptionSubtitlePolicy` copies the canonical JSON bundle into app resources.
- The Swift decoder verifies every file SHA, the canonical bundle SHA,
  schema/version/profile identity and policy invariants before routing.
- Auto Caption propagates the resolved locale through progressive, single-pass
  and STT2 assembly paths. Packaging, merge, split, near-contiguous bridge and
  line-break lexicon selection use the resolved profile.
- Help and FCPXML project metadata consume the same version and bundle hash.

## Verification

- Python canonical byte/hash/routing parity: PASS.
- Python parity unit tests: `2/2 PASS`.
- Swift Package tests: `6/6 PASS`.
- Focused iPad Air 11-inch (M4) simulator app tests: `25/25 PASS`.
- `Scripts/validate_version.sh`: PASS.
- Generic iOS Debug build: PASS.
- Generic iOS Release build: PASS.
- `git diff --check`: PASS.

No device was reinstalled for this source-only policy batch. Help visual proof
and Korean/non-Korean physical Auto Caption output remain separate OPEN gates.
