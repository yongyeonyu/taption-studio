# Taption 00.02.72 (276)

- Release app version: `00.02.72`
- Document version: `00.02.72-ios`
- App build number: `276`
- Request: `COR004L313` / `COR004F310` / `ALL004E311` continuation.
- Candidate source: `d1719147402b6171cd39c01e467c79c1373b924d`, recorded after source freeze in `ios/Reports/COR004L313/candidate-source.json`; evidence-only commits are separate from installed source.

## Changes

- Prefer fixed wording over placeholder-name length when selecting a dynamic localization template. Generic `{value1} {value2}` no longer masks the authored Korean `Rules ({value1})` heading.
- Keep precompiled regexes, exact-key lookup, English fallback, queue width/styles and correction-learning/project data behavior.

## Evidence status

- Production catalog probe: the same authored catalog and production declaration reproduce incorrect Korean counts0/1/42/1234 before the change and all four correct counts after it. The initial full-file standalone compile lacked unrelated cache dependencies; the isolated catalog prerequisite resolved it. This probe is not named-test or physical UI proof.
- Exact AppUILocalizationTests13/13 passed on iPad Pro12.9(6th)/iOS27.0.1, failed0/skipped0; both new regression selectors appeared, zero-execution gate passed and frozen source hashes matched. Catalog generation check, documentation and diff checks passed.
- Candidate276: exact version checkpoint1/1 passed, failed0/skipped0, selector/zero gate matched. Clean canonical Debug build, signing, developer install/launch and actual full-SHA readback passed. Expanded Swift5/sandbox/Lifetimes/regex/indexNO arguments matched. Normal main push succeeded; actual branch protection=false and CI check/status lists0, no bypass.
- Physical heading: original user data exposed the correct Korean zero-count AX label below the long recommendation list. A controlled small UI list proved visible `규칙 (0)`/`규칙 (1)` and manual draft discard/reopen0. RemoteControlUITests/testRemoteControlSession() executed1/passed1/failed0/skipped0 in each of physical-r1/r2; host success is separate from product observations. This does not prove learned correction, Apple quality or persisted-rule application/Undo.
- Preservation: after both UI hosts ended and released their locks, real recommendation738/old-dismissal10 data was restored byte-for-byte. No rule file was saved. Queue and recommendations remained byte-identical after app relaunch; stopped/ready23/archived20 remained intact. Evidence: Reports/COR004L313/physical-observation.json and fixture-restoration-verdict.json.
- NOT_RUN276: archive/export/upload/ASC/Internal/TestFlight delivery. The title-specific COR004L313 task is complete; broader correction/queue/output/resource gates remain OPEN.
- Prior275 TestFlight delivery remains recorded in test.md QUE004W312 and Reports/QUE004W312/candidate-275; it does not prove276 behavior.
- OPEN: real original recognition save/reopen, learned correction/application/Undo and Korean/English AI quality, group edited-child roundtrip, active queue cancel/archive/recovery, external output/source bytes, lossless A/V, performance/memory/thermal/background and human editing/listening.
- Deferred by owner: help/iPhone and unavailable original21 camera MP4. Preserve source media, queue results, real correction notes and prior failure evidence.
