# Taption 00.02.72 (276)

- Release app version: `00.02.72`
- Document version: `00.02.72-ios`
- App build number: `276`
- Request: `COR004L313` / `COR004F310` / `ALL004E311` continuation.
- Candidate source: recorded after source freeze in `ios/Reports/COR004L313/candidate-source.json`; evidence-only commits are separate from installed source.

## Changes

- Prefer fixed wording over placeholder-name length when selecting a dynamic localization template. Generic `{value1} {value2}` no longer masks the authored Korean `Rules ({value1})` heading.
- Keep precompiled regexes, exact-key lookup, English fallback, queue width/styles and correction-learning/project data behavior.

## Evidence status

- Production catalog probe: the same authored catalog and production declaration reproduce incorrect Korean counts0/1/42/1234 before the change and all four correct counts after it. The initial full-file standalone compile lacked unrelated cache dependencies; the isolated catalog prerequisite resolved it. This probe is not named-test or physical UI proof.
- Exact AppUILocalizationTests13/13 passed on iPad Pro12.9(6th)/iOS27.0.1, failed0/skipped0; both new regression selectors appeared, zero-execution gate passed and frozen source hashes matched. Catalog generation check, documentation and diff checks passed.
- OPEN276: version checkpoint execution, clean candidate build/signature/install/full-SHA and actual Korean correction heading0/1/draft cancellation. Archive/export/upload/ASC/Internal/TestFlight276 are not run.
- Prior275 TestFlight delivery remains recorded in test.md QUE004W312 and Reports/QUE004W312/candidate-275; it does not prove276 behavior.
- OPEN: real original recognition save/reopen, learned correction/application/Undo and Korean/English AI quality, group edited-child roundtrip, active queue cancel/archive/recovery, external output/source bytes, lossless A/V, performance/memory/thermal/background and human editing/listening.
- Deferred by owner: help/iPhone and unavailable original21 camera MP4. Preserve source media, queue results, real correction notes and prior failure evidence.
