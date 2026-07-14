# Subtitle-learning Python/Swift parity fixture

`fit_parity_v1.json` is the shared contract for the on-device packaging fit.
Both the Swift fitter (`SubtitlePackagingPolicyFitter`) and the AISS Python
trainer must reproduce this fixture exactly before any custom policy is allowed
to promote (`SubtitleLearningPolicyCandidate.requiresPythonSwiftParity`).

## compact_chars definition (pinned)

`compact_chars(text)` =
1. NFC-normalize `text` (Unicode canonical composition — Swift
   `precomposedStringWithCanonicalMapping`; Python
   `unicodedata.normalize("NFC", text)`).
2. Count **extended grapheme clusters** that are NOT Unicode whitespace.

Python note: iterate grapheme clusters (e.g. the `regex` module's `\X`, or
`grapheme`), not `str` code points, and exclude `str.isspace()` characters.
The `compact_char_cases` array pins concrete expected values.

## Packaging fit (must match `expected_packaging`)

Given `captions` (each `{text, start, end}`) and `tuning.min_samples`:

- Use only captions with non-blank text and `end > start`. If fewer than
  `min_samples`, the fit is ineligible (no policy).
- Let `chars` = sorted `compact_chars` per caption, `durations` = sorted
  `end-start`, `cps` = sorted `chars/duration`.
- Nearest-rank percentile: `idx = round((n-1) * p)`, clamped to `0..n-1`.
- `target_compact_chars_min = P25(chars)`, `target_compact_chars_max =
  max(P75(chars), min)`.
- `hard_max_compact_chars = min(60, max(P95(chars), target_max + 2))`.
- `min_duration_sec = max(0.3, P05(durations))`.
- `hard_max_duration_sec = min(10.0, max(min_duration + 0.1, P90(durations)))`.
- `max_cps = min(25.0, max(5.0, P90(cps)))`.
- `max_display_lines = max(1, median(line counts))` (lines split on Unicode
  newlines).
- Carried constants: `orphan_line_max_chars = 4`, `word_gap_break_sec = 0.65`.
- Durations/CPS rounded to 2 decimals. `sample_count` = usable caption count.

Field names are the `aiss_taption.language_lora_policy.v1` `packaging` keys so a
fitted result serializes straight into a `custom_<lang>_lora` block.
