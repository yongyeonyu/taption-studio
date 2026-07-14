# iPhone background Auto Caption prewarm diagnosis — 2026-07-14

## Artifact

- iCloud log:
  `/Users/u_mo_c/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260714-122104.txt.gz`
- app: `01.02.23 (255)`
- device log family / OS: `iPhone` / `26.5`
- automation session: `7D3F3B47-4916-47DD-BC45-D2FE9958A079`

## Timeline and attribution

- `03:10:11.254Z`: continued-processing handler registered with
  `registered=true`.
- `03:10:11.256Z`: request submitted through `continued_processing`.
- `03:10:11.266Z`: Auto Caption started with installed Small, CPU + Neural
  Engine for mel/audio encoder/text decoder, no background GPU dependency.
- `03:10:11.760Z`: recognition background lane started and then stopped at
  `whisper_menu_model_prewarm_await_started`.
- Combined progress remained `0.333`; no model-prepare completion, first STT
  packet, VAD completion, explicit expiration, cancellation or failure followed.
- `03:20:42.098Z`: a new automation session logged `app_launched`, proving a new
  process lifecycle rather than successful continuation of the original job.

The product-side blocking owner is the recognition path reusing and indefinitely
awaiting a passive menu prewarm created at Swift task priority `.background`.
The artifact alone cannot distinguish system resource termination from a manual
force-quit because an abruptly terminated process cannot emit its expiration
handler. Force-quit remains unsupported.

## Source correction

- Passive menu/model/cache-restoration prewarm is disabled on Phone.
- Pad retains its proven cache-hit prewarm path, promoted from `.background` to
  `.utility` priority.
- If a Phone recognition run encounters a residual matching prewarm, it cancels
  the passive task without awaiting its value and enters direct recognition-owned
  model preparation.
- Continued-analysis Auto Caption progress advances at five actual milestones:
  model resolved, preparation started, model prepared, shared audio prepared and
  STT started. Progressive packet progress remains authoritative afterward.
- Existing CPU + Neural Engine compute policy and no-background-GPU contract are
  unchanged.

## Validation

- iPhone 17 Pro Max simulator / iOS 26.5 focused tests: `6/6 PASS`.
  - no background GPU compute policy
  - partial model rejection
  - proof-launch prewarm exclusion
  - editor-ready opt-in policy
  - Phone passive-prewarm exclusion
  - monotonic bounded continued preparation progress
- `Scripts/validate_version.sh`: PASS for `01.02.31`.
- generic iOS build: PASS.
- Release generic iOS build: PASS.
- `git diff --check`: PASS.

## Open device gate

The physical iPhone was `unavailable`, so this source batch does not claim
background behavior closure. Install `01.02.32 (264)` or later and run combined
Auto Caption + Clip Analysis through Home, lock and app switching. Required log
proof is prepare completion, advancing STT packet progress, final Auto Caption
completion and no intervening new `app_launched` session.
