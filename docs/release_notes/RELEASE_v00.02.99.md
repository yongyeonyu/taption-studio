# Taption 00.02.99 (303)

- Release app version: `00.02.99`
- Document version: `00.02.99-ios`
- App build number: `303`
- Request: `DEV010P372`; source scope `CUT010L369`, `OPT010C370`, `OPT010B371`.
- Source: clean candidate `44f953b72ca47d29dded54873d22d7c4ac7e8f57`, admitted in Reports/DEV010P372/candidate-303.json. Normal device artifact provenance matches it. Later evidence-only commits remain separate.
- Delivery: the owner explicitly approved the prepared candidate local main commit, iPhone 11 install and physical validation. No new remote push or TestFlight upload is part of this cycle.
- Follow-up DEV010I374: the owner now requests main commit/push and connected iPad installation/testing. The unchanged303 artifact admits the connected iPad in its provisioning profile. The SNP010L373 post-analysis toggle gap is still present; install/readback and behavior must be reported separately. No TestFlight upload was requested for this follow-up.

## Changes

- Analyze long video in bounded overlapping windows while preserving source FPS, exact cut frames and the sealed cut engine. Keep the default at4096 owned frames;8192 remains an explicit experiment.
- Coalesce preparation of the same Whisper model, preserve cancellation/invalidation, and avoid a duplicate full checksum pass during passive prewarm while retaining verification at recognition handoff.
- Record per-job speech costs and per-window cut costs to separate model waits, recognition time and partial progress.

## Evidence status

- CUT010L369: exact22 Simulator selectors passed, including frame ownership, original FPS and encoded seam cases. Reports/CUT010L369/selector-verdict-r5.json.
- OPT010C370:46 unique focused tests passed across the documented runs. Model cache/cancellation and cumulative costs are covered; product source has not changed since that source freeze. Reports/OPT010C370/final-verdict.json.
- OPT010B371: exact2/2 Simulator selectors passed; all four8704-frame fixtures produced the authored cuts. Later paired8192 run finished5.31% sooner but delayed first publication1.93 times; default4096 retained. Reports/OPT010B371/verdict.json. This is not iPhone or iPad performance evidence.
- DEV010P372: canonical iPhone build, deep signature and candidate provenance passed. Physical48 exact selectors executed:43 passed,5 source-only tests failed because their absolute Mac repository paths are inaccessible on iPhone. Preserve the aggregate Failed result; all43 runtime selectors passed. Prior Simulator/source evidence covers the5 host-only contracts, and no passed tests were rerun.
- Four physical8704-frame A/B trials matched the authored cuts exactly.4096 first-publication77.9/94.6seconds;8192 first-publication157.6/163.9seconds. Default4096 retained. All trials ended at serious thermal state; sequential wall-time/RSS differences are not a causal speedup or energy verdict. Reports/DEV010P372/verdict.json.
- Normal app303 was restored after UI testing and launched; installed registry version/build and generated full source provenance agree. Korean Home was observed. All11 pre-existing document files remain byte-identical and the original editor preference value is preserved. All4 preference/access-record values from immediately before the UI retry are unchanged, with no added keys. Reports/DEV010P372/delivery-verdict.json and preservation-ui-r2-verdict.json.
- After the owner enabled UI Automation and unlocked the iPhone, the unchanged candidate's RemoteControl selector executed1/passed1/failed0/skipped0/missing0. Direct Help details displayed00.02.99/303 and full SHA44f953b72ca47d29dded54873d22d7c4ac7e8f57. Help close, Project browser open/empty state/close, and stable Home after cold launch were observed. Reports/DEV010P372/ui-verdict-r2.json, ui-r2.xcresult and commands/. The prior runner-initialization failure is retained separately; accepted tap receipts alone were not counted as navigation proof.
- DEV010P372's install/readback/native verdict/menu checks are complete and handoff/.last_tested_sha records the exact candidate. The independent media/performance gates below remain open.

## Candidate-specific unproved gates

- Actual Whisper cold/warm inference requires available model and representative audio. Prepared-resource unit tests alone do not prove inference, output quality or energy reduction.
- The iPad159291-frame original, real gradual transitions, cancellation/background behavior, concurrent editing and save/reopen remain independent gates. Synthetic iPhone fixtures do not close them.
- No TestFlight upload, Internal visibility, client install or listening verdict is implied.
