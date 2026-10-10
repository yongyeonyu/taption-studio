# Taption 00.02.99 (303)

- Release app version: `00.02.99`
- Document version: `00.02.99-ios`
- App build number: `303`
- Request: `DEV010P372`; source scope `CUT010L369`, `OPT010C370`, `OPT010B371`.
- Source: reviewed optimization changes based on main9f8f4c371, followed by this candidate cut. Record the exact clean candidate revision in Reports/DEV010P372/candidate-303.json before building or installing; archive/generated provenance must match it. Later evidence-only commits remain separate.
- Delivery: the owner explicitly approved the prepared candidate local main commit, iPhone 11 install and physical validation. No new remote push or TestFlight upload is part of this cycle.

## Changes

- Analyze long video in bounded overlapping windows while preserving source FPS, exact cut frames and the sealed cut engine. Keep the default at4096 owned frames;8192 remains an explicit experiment.
- Coalesce preparation of the same Whisper model, preserve cancellation/invalidation, and avoid a duplicate full checksum pass during passive prewarm while retaining verification at recognition handoff.
- Record per-job speech costs and per-window cut costs to separate model waits, recognition time and partial progress.

## Evidence status

- CUT010L369: exact22 Simulator selectors passed, including frame ownership, original FPS and encoded seam cases. Reports/CUT010L369/selector-verdict-r5.json.
- OPT010C370:46 unique focused tests passed across the documented runs. Model cache/cancellation and cumulative costs are covered; product source has not changed since that source freeze. Reports/OPT010C370/final-verdict.json.
- OPT010B371: exact2/2 Simulator selectors passed; all four8704-frame fixtures produced the authored cuts. Later paired8192 run finished5.31% sooner but delayed first publication1.93 times; default4096 retained. Reports/OPT010B371/verdict.json. This is not iPhone or iPad performance evidence.
- DEV010P372 preflight: iPhone11 Pro connected, paired, unlocked with Developer Mode enabled; installed registry reports00.02.98/302. Candidate303 build/install/test/readback remain unproved.

## Candidate-specific unproved gates

- Admit a clean candidate revision; validate versions, execute the exact checkpoint and focused tests on iPhone, then install the normal candidate and read back version/build/source.
- On iPhone, compare4096/8192 authored cuts, first-result latency, full completion and sampled peak RSS; preserve pre-existing data.
- Actual Whisper cold/warm inference requires available model and representative audio. Prepared-resource unit tests alone do not prove inference, output quality or energy reduction.
- The iPad159291-frame original, real gradual transitions, cancellation/background behavior, concurrent editing and save/reopen remain independent gates. Synthetic iPhone fixtures do not close them.
- No TestFlight upload, Internal visibility, client install or listening verdict is implied.
