# ACTION_ITEMS.md

Taption의 남은 작업만 기록하는 live queue입니다. 완료 항목은 이 파일에
남기지 않습니다. 완료 증거는 `docs/validation_evidence/`, release note,
`docs/quality_validation/`, `ios/Reports/`, Git 이력에서 확인합니다.

## Current truth

- canonical branch: `main`
- current source/device candidate: `01.02.61 (293)`
- current source candidate: `01.02.61 (293)`
- current release-source checkpoint: `01.02.61` displayed-0...50% timeline/
  subtitle/NLE-block suppression and connected-iPad focused/build/install
  baseline at Git `HEAD`; `01.02.56` retains the read-only dismiss-loop proof;
  `01.02.55` retains the fixed-center playhead-widget sync hotfix;
  `01.02.54` retains playback subtitle-boundary root isolation; final
  `01.02.48` KPD drag/move
  micro-optimization migration remains the preceding product checkpoint;
  scrub-videoState coalescing checkpoint
  `55675f8f0`; language-policy checkpoint
  `61105025f`; editor-windowing checkpoint `12b603fff`; waveform-isolation checkpoint
  `f723c682b`; LoRA candidate checkpoint `7b9bc8d5d`; interaction-performance
  checkpoint `c14da0081`; static subtitle-track
  preparation cache `06bc7f367`; frame-grid write-back completion
  `edc2360bd`; STT1-to-STT2 sequential residency fix `a02f26a05`
- current candidate implementation: each resolved precision cut is split into the NLE timeline and its cut-aligned subtitle timing is published immediately; conflicting short captions are merged before cut-edge alignment, and expensive composition rebuild/undo registration is batched once at scan completion
- latest owner docs/code 정리 커밋: `a48fefadb` (Shift+왼쪽/오른쪽 덮어쓰기 단축키 정규화, 컷 스냅 임계값 `0.5`초→`3.0`초).
- latest device-validated candidate: `01.02.61 (293)` for the connected-iPad
  low-zoom block-suppression focused `107/107` tests and
  Debug/Release/install/launch gate. Candidate runtime JSON/PNG retrieval and
  owner-visible finger-drag feel remain separate. `01.02.56 (288)` retains the
  read-only timeline dismiss-loop focused `19/19` tests and
  Debug/Release/install gate. Controlled fit-to-view session
  `5007154D-6502-4C80-8A6A-471FF5156373` has normal-mode dismiss requests `0`,
  responder resigns `0` and stable content width `1366`; original-project
  owner-visible observation remains separate. `01.02.55 (287)` retains the fixed-center
  playhead-widget automated proof. `01.02.51 (283)` retains the connected-iPad
  35-case Tier A/B/C editing-latency matrix; all 35 performance cases remain
  OPEN, including 24
  Tier-A-pass/Tier-B-drop signals. `01.02.48 (280)` retains the connected-iPad
  1,800-second / 1,000-subtitle / 300-clip boundary and whole-move computation
  gate plus install/launch; all triangle p95 values remained below `8.33 ms`.
  `01.02.47 (279)` retains focused scrub/playback/VAD/APM/cache/burned-export
  gates; `01.02.46 (278)` retains connected-iPad focused NLE/import/
  Whisper/keyboard/trackpad policy gates; `01.02.41 (273)` retains the cold-timeline/
  triangle-zoom computation A/B; `01.02.38 (270)` retains connected-iPad
  Subtitle Learning spell/translation/grammar framework behavior and install;
  `01.02.37 (269)` retains the consolidated timeline interaction source/build
  gate while real-finger feel remains open; `01.02.33 (265)` retains the
  editor/timeline viewport windowing A/B; `01.02.31 (263)` retains waveform/P2/P3
  automation and Release install proof plus the unchanged `01.02.28`
  30-minute/1,000-subtitle interaction automation;
  `01.02.25 (257)` remains the STT2, video-analysis and codec automation proof;
  retained `01.02.14 (246)` cut-snap/packaging/popup-state proof remains the
  large-project baseline, with real boundary-crossing popup/full visual proof
  still open
- connected iPad: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- installed app checkpoint: `01.02.61 (293)` Debug on the connected iPad,
  install/launch/readback PASS (`com.taption.app`). The connected iPhone retains
  `01.02.23 (255)` until a Phone-specific physical batch requires reinstall.
- latest TestFlight: `01.02.31 (263)` / `VALID` / `INTERNAL_ONLY`, delivery
  UUID `20243e51-a8a0-4284-ae70-8e714fc83b32`
- current candidate Auto Caption proof: focused connected-iPad tests `29/29`
  PASS; runtime automation `11/11` assertions, recognition progress visible at
  `0.12` and advanced to `0.28`, workflow failures `0`.
- current candidate basic-feature proof: `23/23` assertions, four visual
  snapshots and workflow failures `0`; this does not replace the full
  `01.01.65 (197)` behavior baseline.
- current candidate WebRTC APM proof: focused physical tests `3/3 PASS`; real 180.05-second media processed in `1,804 ms` with `177` speech ranges and APM detector provenance. Visual/runtime evidence is in `docs/validation_evidence/webrtc_apm_vad_noise_suppression_20260712.md`.
- current `01.02.24` iPad automation: touch-keyboard fixture PASS, editor
  workflow `11/11 PASS`, STT menu actions `19/19 PASS`; physical XCUITest key
  injection did not start because iPad Automation Mode enablement timed out.
- `01.02.25` iPad DEBUG automation: selective STT2 and Full STT2 Comparison
  actual Turbo inference PASS; video-analysis assertions `10/10 PASS`; AV1
  route `7/7 PASS`; VP8 and VP9 transcode `5/5 PASS` each. Current-iPad
  session-filtered reactive-body/RSS A/B PASS, while SwiftUI Instruments trace
  capture remains invalid and does not close the oldest-iPad gate.
- `01.02.27` performance source uses a 30-minute HEVC/AAC fixture with exactly
  1,000 subtitles. Against the pre-cache baseline on the same connected iPad,
  30-second playback reduced post-warmup CPU median/p95 `152.4/176.4% ->
  125.2/141.5%` and RSS p95/max `198.48/200.13 MB -> 183.14/183.77 MB`, with
  body evaluations `42/42`, main-hop allocations `0/0`, dropped frames `0/0`
  and observed minimum refresh `120/120`. This closes the current-iPad app-log
  A/B only; SwiftUI Instruments and oldest-device proof remain OPEN.
- `01.02.28` deterministic interaction automation uses the same 30-minute /
  1,000-subtitle scale plus 300 clip blocks and five triangle-to-maximum zoom
  samples. Clip materialization fell `300 -> 2...5`, parent keyboard publishes
  `400 -> 0`, cold timeline p95 fell `17.564 -> 14.760 ms`, and final boundary
  drag p95 was `6.075 ms` at triangle zoom and `5.917 ms` at maximum zoom. All
  zoom samples stayed below the 120Hz `8.33 ms` p95 budget; cancel changed no
  document state. This closes the deterministic connected-iPad computation
  lane, not real-finger touch-to-photon, valid Instruments or oldest-device
  proof.
- next physical gate: original-project owner-visible fit-to-view confirmation,
  live human-speech Voice Input recording-to-transcription,
  direct-finger portrait/landscape waveform/timeline/minimap scrub feel,
  actual-keyboard matrix, Home/lock background completion, iPhone codec/STT2
  behavior and external application compatibility. TestFlight/install evidence
  does not close those behavior gates.
- next iPad/iPhone physical install: `01.02.62 (294)` or later.
  Automation-only reruns of the unchanged interaction source do not increment
  version.
- paid-upfront public release, no ads
- public v1 device scope: iPad + iPhone; algorithms and UX scenarios are
  shared, with device-specific layout only
- current implementation/final integrator: KPD. KPD owns code, merge/rebase,
  branch lifecycle, version bump, main commit/push and worktree cleanup. Dex
  uses explicit repository-script one-shot requests for download, compile,
  tests, device verification and evidence reporting; heartbeat/outbox
  watcher/automation is disabled.
- current completed-proof baseline:
  `docs/validation_evidence/current_candidate_proof_v01.01.65.md`

## Rescued phase feature re-integration onto main (rescue/phase*) — 2026-07-23

Queued implementation workstream (owner: Dex); not a Priority-1 device gate — sequence at owner discretion. On 2026-07-23 the 9 un-merged phase feature tips (orphaned when an old kpd-main was reset to `b856d766a`) were recovered from dangling objects into `rescue/phase*` local branches (GC-safe) and backed up on GitHub as `origin/rescue/all-phases` (single octopus anchor `8dde78cb3` with the 9 tips as parents — remote backup only, not an integration). **None of these 9 are in main**; phase1/2/6 already landed and are excluded. All bases are 2026-07-16 while main is now `01.04.03` (the rev418–431 NLE overhaul + PR#14–18 + FCP bundle export sit in between).

**Principle: do not merge/rebase these stale branches.** Re-graft each phase's net diff (`base..tip`) onto the then-current main as a small, verified, independently revertible landing.

| phase | rescue branch | tip | base | commits | tier · area |
|---|---|---|---|---|---|
| phase15 | `rescue/phase15` | `e16f53037` | `56fc2dd7a` | 1 | A · release-readiness doc |
| phase14 | `rescue/phase14` | `19b66d31e` | `56fc2dd7a` | 4 | A · TTS N1–N13 (Core/Release) |
| phase11 | `rescue/phase11` | `6c818010d` | `eca81db11` | 5 | A · diarization FluidAudio J1–J6 |
| phase10 | `rescue/phase10` | `525737612` | `eca81db11` | 4 | A · Batch Studio A2/A3 |
| phase8 | `rescue/phase8` | `cf12b5438` | `eca81db11` | 7 | B · speech R1–R8 |
| phase3 | `rescue/phase3` | `b4b46031c` | `56fc2dd7a` | 7 | B · lasso/translate buttons |
| phase4 | `rescue/phase4` | `ded57196d` | `044709fec` | 1 | B · search/chapter/presets |
| phase5 | `rescue/phase5` | `6077d5a8d` | `eca81db11` | 1 | C · clip/subtitle move I1–I6 |
| phase12 | `rescue/phase12` | `f36f49095` | `eca81db11` | 6 | C · storage/sync T1/Q8/Q3/Q5/Q6 |

Order (low-collision first → architecture-collision last):
- **Tier A** (isolated, Core-heavy): phase10 → phase11 → phase14 → phase15. Do phase10 before phase8-R4 / phase14-N12 (Batch Studio queue inheritance).
- **Tier B** (editor UI, shared-file conflicts): phase8 (engine isolated, UI/Release wiring conflicts), phase3, phase4. **phase3/4 already have partial grafts in main** (A4/A5/Q7 buttons; search/chapter wiring) — diff vs main and re-land only the missing parts (lasso, English translate, full style presets).
- **Tier C** (design review before porting): phase5 vs the rev418–431 NLE/clip overhaul; phase12 vs rev430 project-bundle/sidecar + PR#17 project format + rev431 media relocation.

Per-phase recipe: `b=$(git merge-base rescue/phaseN main); git worktree add /tmp/reland-phaseN main && cd /tmp/reland-phaseN && git cherry-pick $b..rescue/phaseN` → resolve shared-file conflicts to the current architecture → build + focused test + device verify → one small commit/PR + release patch/build bump per landing. Serialize landings (main advances continuously; re-graft onto then-current main each time; serial builds per disk-pressure policy). Keep `rescue/*` local branches (mirrored on GitHub via `origin/rescue/all-phases`) until each phase lands.

## Priority 1 — current-session device inputs

### Owner-reported project reopen, waveform/global-canvas and long-video clip-cut batch — 2026-07-22

- Queue-only capture from the owner; no source implementation or verification has
  started. Owner screenshot: `IMG_0325.heic` (28:12 media, no subtitles,
  `Loading waveform...`).
- Persisted clip-cut deletion: after creating clip cuts, closing the project and
  reopening it, every persisted cut boundary must restore its visible `X` delete
  control and the boundary must be deletable. Reopen must restore the same
  boundary identity/deletion capability, not only the split clip geometry.
- Pre-waveform ruler alignment: when a project has no subtitles and waveform
  loading is still pending, the waveform ruler, time ticks, playhead and empty
  waveform grid must already share the same frame-to-X transform. The owner
  screenshot shows the pre-load ruler/grid origins and tick spacing visibly
  misaligned; loading completion currently makes them align and must not be the
  first point at which geometry becomes correct.
- Global Canvas interaction: the entire global-canvas surface, including empty
  regions away from materialized items, must support two-finger pinch zoom and
  drag panning. The ruler, NLE clip segments and subtitle segments must expose
  the same pinch/pan gestures when the touch begins directly on them; their tap,
  selection, trim and edit hit regions must not swallow an actual two-finger
  transform or canvas pan. Gesture availability must not depend on touching a
  subtitle, clip, marker or other rendered node.
- Physical clip-trim/subtitle-sync gate: drag the selected clip's leading and
  trailing arrows with a real finger in both shorten and extend directions.
  Require the clip boundary and only the subtitle touching that edited edge to
  move together; every unrelated subtitle's index/text/start/end checksum must
  remain identical, a touched zero-length result must delete only that subtitle,
  and clip plus subtitle must undo/redo as exactly one history operation while
  preserving the playhead. Save, exit and reopen, then compare semantic clip
  source/timeline ranges and subtitle text/timing. Existing forced-model and
  synthetic XCUI drag paths do not enter the real SwiftUI arrow gesture and
  cannot close this physical gate by themselves.
- Bottom status/log placement: when the bottom status/log message is presented
  near the upper edge of its region, its text must not be clipped by the border.
  Move the message downward into the region's safe interior while preserving
  the current log content and behavior.
- Project menu wording and routes:
  - rename the upper `Export Project` action to `Export`;
  - rename the current `Import Project` action to `Open`;
  - add a separate `Import` action that presents the Files browser and accepts a
    selected folder when it has the Taption project format, then loads that
    project through the canonical project reader;
  - keep `Open` for the existing project-opening route and do not silently
    reinterpret arbitrary folders as Taption projects.
- Long-video clip-cut latency: on the owner's approximately 28-minute media,
  requesting a clip cut currently leaves a long delay before the cut appears.
  Investigate waveform recomputation/reload and any full-timeline rebuild as
  candidate causes. Reuse the already prepared waveform and NLE timeline state;
  publish the lightweight split immediately, and coalesce or defer expensive
  composition, derived-layout and persistence work rather than recomputing the
  waveform for each cut.
- Current-iPad log-backed cost benchmark: the owner observes additional severe
  delays in the physical-device runtime log. Preserve the exact same owner media
  shown in `IMG_0325.heic` as the baseline/candidate fixture instead of replacing
  it with a synthetic or shorter sample. Capture a fresh current-session USB-iPad
  app/iCloud log on the exact tested SHA and correlate each visible stall with
  monotonic start/end signposts, duration and invocation count.
- Current local-container evidence was collected from the paired iPad Pro 12.9-inch
  (6th generation) on installed `01.03.88 (420)` at `2026-07-22 01:17 KST`:
  - automation/runtime log: `ios/Reports/Automation/owner-current-local-log-20260722/20260722-011743-ipad-current-local-log-latest.jsonl`
    (`5,345` records / `3,083,902` bytes, SHA-256
    `dbb2e3da5c62409eb708eb0baacbaf21ffe369b0721154709f30f733fb22db3f`);
  - physical input log: `ios/Reports/Automation/owner-current-local-log-20260722/20260722-011743-ipad-current-local-log-input.jsonl`
    (`1,738` records / `5,702,489` bytes, SHA-256
    `a05c3bd3528ba54ca7d80cfe10eda5d68b87199ad8c1df126053db6b815cdcde`);
  - app metadata uses the same output prefix and reads back
    `com.taption.app 01.03.88 (420)`. The log does not embed a Git SHA, so the
    exact source SHA remains a required link in the controlled rerun. No current
    iCloud `TaptionLogs-*.txt` was present; this evidence is the directly copied
    app-container log.
- Fixed benchmark project: use the exact `test` project exercised by the latest
  logs, not a recreated or synthetic project. A read-only post-session snapshot
  was copied from the iPad app container at `Documents/project/test` to
  `ios/Reports/Automation/owner-current-local-log-20260722/test-project-fixture/`.
  Its canonical file is `test.fcpxml` (`14 clips`, 60 fps, `1722.583333 s`,
  `103355` analysis frames; SHA-256
  `94efeff9a267d67ca7c5eaa50248a1fbf33cee2d459001ff10a81730132fa585`).
  Keep this snapshot immutable and run every baseline/candidate trial on a fresh
  duplicate or restored copy so the owner's on-device project is never mutated.
  The media is Photos-backed and is not bundled in the copied project folder;
  fail closed if its recorded Photos asset identifier or source duration/frame
  rate cannot be resolved on the test iPad. Preserve the project snapshot,
  manifest hashes, exact tested SHA and installed version/build with every result.
- Exercise this fixed project for cold open, unchanged warm reopen, cut while
  waveform extraction is in flight, cut after the waveform is warm, save/close/
  reopen and restored-boundary `X` deletion. Use the same project for global-
  canvas pinch/pan and two-finger slice latency measurements so functional and
  performance results remain directly comparable to the latest log.
- Caption-generation benchmark and retained result: the fixed seed currently has
  no subtitles. Preserve that no-subtitle seed for pre-waveform geometry and
  cold-start comparisons, then create a fresh duplicate and run the canonical
  public Auto Caption/STT1 route over the complete `1722.583333 s` timeline.
  Measure download/model-load, audio preparation, inference, incremental first-
  subtitle publication, final assembly, cut-alignment reconciliation and final
  project/SRT save separately, recording wall time, CPU, peak RSS, thermal state,
  generated subtitle count and peak in-memory model residency on the exact tested
  SHA and installed version/build. Do not enable STT2 unless a separately labelled
  comparison is explicitly requested.
- After the caption run, save the generated subtitles into a new captioned-project
  fixture without overwriting the immutable no-subtitle seed. Close and reopen
  that saved derivative and prove subtitle IDs, text/order, frame timings, cut
  alignment, selected state, canonical FCPXML, SRT and manifest hashes round-trip
  unchanged. Preserve the captioned project folder, raw current-session iPad log,
  benchmark report and exact model/policy version together so later large-project
  editing, save/reopen and performance regressions can reuse the same result.
- Latest file-open delay evidence (`01.03.88 (420)`, connected iPad, collected at
  `2026-07-22 01:29 KST`) is preserved at
  `ios/Reports/Automation/owner-current-file-open-delay-20260722/20260722-012913-ipad-current-file-open-delay-latest.jsonl`
  with the matching `-input.jsonl` and app metadata. Opening
  `taption-heydealer-first180s_1.fcpxml` parsed/restored the 4-clip, 25-subtitle
  project in `14 ms`, attached the Photos runtime by `338 ms` and completed the
  NLE composition by `402 ms`, but actual `ready_to_play` arrived only after
  `21.715 s`; the composition waveform completed after `51.607 s`
  (`elapsed_ms=51136`, `cache_hit=false`). The project reader is not the measured
  bottleneck. Treat player readiness and waveform completion as independent
  asynchronous states and do not block project-open interaction on either.
- File-open responsiveness improvement: publish the decoded project/timeline as
  soon as canonical restore and runtime attachment are valid, show an explicit
  lightweight player/waveform loading state, and keep menus, timeline navigation
  and non-media editing responsive while AVPlayer and waveform work continue.
  Do not report `is_player_ready=true` while `item_status=unknown`; the current log
  does so at runtime attachment even though the later authoritative
  `nle_multisource_player_ready` event is `21.377 s` away. Instrument
  open-request-to-project-visible, first-interactive-frame, runtime-attached,
  actual-ready-to-play and waveform-visible as separate milestones.
- Project-switch cancellation/reuse: this slow open began about `15.7 s` after a
  previous 14-clip project had started its own uncached full waveform extraction.
  The log contains no explicit terminal cancellation/completion for that prior
  extraction before the new project starts another extraction. On project switch,
  cancel and release stale project-specific composition/player work, but retain
  reusable source-asset waveform work keyed by stable Photos/source identity;
  generation-gate every completion so stale work cannot mutate the new project.
  Log requested/cancelled/reused/completed byte/work counts and prove that only
  the active project owns player/composition publication. Record memory-pressure
  stage as a covariate—the device had recently moved from critical to warning—but
  do not claim it as the cause without a controlled normal-pressure comparison.
- Confirmed 420 long-video cost finding: the actual NLE split is not the slow
  operation. At `16:07:59.462Z` the 14th clip split completed in `1 ms`; its
  player composition rebuild completed in `52 ms`, but the split immediately
  requested `waveform_only_preserving_speech_region` with
  `deferred_expensive_media_refresh=false`, and the resulting full
  `nle_multisource_composition` waveform extraction completed only after
  `43,969 ms` with `cache_hit=false`. Across the collected log, clip split p95
  is `10 ms`, composition rebuild max/p95 is `193 ms`, while waveform load
  max/p95 is `44,825 ms`. Treat cut visibility and waveform completion as
  independent product states; the lightweight cut must appear immediately.
- Confirmed cache failure: the exact same 13-clip composition cache key was
  requested at `16:02:00.627Z` and again at `16:07:40.331Z` (length `3,840`,
  independently hashed to the same prefix `c9b5fa0fad0a87ce`). The first
  extraction took `41,523 ms`; the unchanged project reopen did not reuse it and
  started another cache-miss extraction. Adding one cut changed the topology key
  to length `4,171` and caused another `43,969 ms` cache miss. A reopened
  unchanged composition must hit persistent/resident waveform data, while a cut
  over the same source media must remap existing source peaks rather than decode
  the complete composition again.
- Confirmed in-flight restart: on the `test` project reopen, an original-media
  waveform load and a composition waveform load started near `16:07:40Z`.
  Nineteen seconds later the cut path cancelled/replaced the still-loading
  waveform and began another full extraction; only the final request completed.
  Preserve an in-flight source extraction across topology-only edits, make stale
  request cancellation/completion observable, and apply the completed source
  peaks to the newest NLE segment map instead of discarding work.
- Confirmed touch-latency split: post-decision movement-to-visual work is fast
  (`2.74 ms` p95, `3.42 ms` max), but touch-down-to-first-preview is `71.01 ms`
  p95 and `94.10 ms` max. By gesture kind, first-preview p95 is approximately
  `51 ms` for pan, `72 ms` for pinch and `94 ms` for two-finger slice. One
  physical slice waited `59.92 ms` for arbitration and `93.58 ms` from pending
  to mode lock. Optimize gesture intent classification/first provisional preview
  rather than the already-fast post-lock render path.
- Viewport publication fan-out is a measured secondary candidate. In 56 physical
  drag summaries, the log reports `694` visual-callback model commits and `738`
  SwiftUI publishes. One 49-move pan reported 50 commits and 41 publishes. These
  are viewport-state changes rather than proven subtitle-document mutations, so
  first verify subscribers and main-thread cost, then coalesce to display-link or
  changed-value cadence without reducing finger tracking fidelity.
- Project persistence is a separate correctness/I/O concern. Four
  `fcpxml_project_save_failed` records report `Open a Files video before exporting
  FCPXML.` from both debounce and explicit save paths. The latest session also
  emitted 20 successful project saves, including multiple saves during rapid
  cut work. Add elapsed/bytes/writer-reason signposts before calling this a
  performance root, fix the Photos/project route failure, and batch redundant
  full manifest/SRT/project writes while preserving crash durability.
- Benchmark cold project open and warmed repeat operation separately. At minimum,
  measure project decode/restore, waveform cache lookup/load/generation, clip-cut
  detection and split publication, subtitle/cut reconciliation, NLE clip-cache
  mutation, global-canvas/timeline derived-layout rebuild, player-composition
  rebuild and project autosave. Record wall time, main-thread time, invocation
  count, p50/p95/max, CPU, peak RSS and thermal state across repeatable runs.
- Rank optimization work by measured exclusive cost and user-visible blocking
  time. The current log proves waveform extraction/restart as the dominant
  explicit elapsed cost; CPU/RSS, exact visible-cut publication latency and
  save I/O cost remain unmeasured and must not be inferred. Promote changes only
  when the same-media baseline/candidate comparison reduces the targeted cost
  without changing cut frames, waveform samples, restored project state, undo
  behavior or export output; retain raw logs and the benchmark command/report
  with the result.
- Optimization order for this lane:
  1. decouple visible NLE cut publication from waveform completion;
  2. extract/cache the underlying source waveform once and represent NLE output
     as lightweight source-range mappings;
  3. make unchanged project reopen a real memory/disk cache hit;
  4. preserve or reuse in-flight/partial extraction across a topology-only cut;
  5. reduce gesture first-decision/first-preview latency toward one display frame;
  6. measure and coalesce viewport-state publication fan-out;
  7. instrument, then batch project autosave I/O without weakening durability.
- Planned execution split: Dex owns the functional restore/menu/gesture/layout
  implementation, integration and exact-SHA USB-iPad gate. KPD owns the bounded
  long-running cost map and core clip-cut/NLE/waveform algorithm optimization,
  with baseline/candidate measurements and staged PRs; KPD optimization must not
  change cut frames, project format, undo meaning, waveform truth or export
  output.
- Current PR #19 gate (`2026-07-22`): revision-4 head
  `19c863585b2a7e8d66c546d9d0dea7f724afcd53` remains **STATIC FAIL** before
  USB installation. The true final focused bundle is
  `pr19-rev4-focused-20260722T035450.xcresult` (`43/43 PASS`) and the adjacent
  bundle is `pr19-rev4-adjacent-20260722T035552.xcresult` (`22/22 PASS`); the
  handoff's cited `...035215.xcresult` is stale and actually failed `42/43`.
  Passing counts do not close the lane: revision 4 can mis-tag an in-flight
  composition decode as the primary source task, has zero-terminal cancellation
  exits and incomplete close/deinit cleanup, stretches ceil-rounded 29.97/59.94
  source peak coordinates, publishes unproven conservative edge buckets, cannot
  cancel detached synthesis promptly, records reuse time as `0 ms`, drops PPS on
  the synthesized result and cannot persist the canonical `172,800`-peak source
  because the disk-cache limit remains `96,000`. Revision 5 is assigned to KPD;
  it must prove actual production-function ordering, task provenance, exact-once
  lifecycle terminals, exact time-axis mapping, safe coalescing of contiguous
  same-source cuts, conservative fallback, bounded cancellation/memory/cache and
  real A/B timing before the exact-SHA USB gate opens.
- Required proof when execution is approved:
  - create multiple cuts, save/close/reopen, confirm every `X` is visible and
    delete each restored boundary;
  - capture pre-load and post-load geometry on a no-subtitle project and prove
    ruler/grid/playhead alignment in both states;
  - exercise pinch zoom and drag pan from multiple empty points and with touch
    down directly on the ruler, an NLE clip segment and a subtitle segment;
    confirm one-finger selection/trim/edit remains unchanged and two-finger
    transforms are not captured by those child surfaces;
  - run all four selected-clip leading/trailing shorten/extend real-finger drags,
    a touched-subtitle deletion case, one-step undo/redo and save/exit/reopen;
    preserve pre/mid/post screenshots, a screen recording, production gesture
    events and a machine-readable before/after semantic frame comparison;
  - visually confirm the status/log line is not border-clipped and confirm the
    `Export` / `Open` / `Import` menu routes, including valid/invalid folder
    handling;
  - on the same approximately 28-minute fixture, record cut-request-to-visible-
    split p50/p95, waveform recomputation count, timeline/composition rebuild
    counts, CPU and peak RSS before/after. A warmed source must not recompute the
    waveform merely because one cut is added;
  - keep focused project round-trip, cut deletion/undo, shared viewport-transform,
    global-canvas gesture arbitration, project import and export-equivalence
    tests separate from the final real-device visual/performance gate.

### Photos-backed video LumaFusion export — owner blocker, 2026-07-22

- Owner report: when the currently opened video comes from the iPad Photos
  library, `LumaFusion Export` does not reach a usable save-location picker or
  produce an importable `.lfpackage`. Files-backed fixtures are not sufficient
  proof for this item.
- Reproduce on the connected USB iPad with a real Photos-backed video that is
  already present in the album. Preserve the exact tested Git SHA, installed
  version/build, Photos asset identifier (redacted/hash form is acceptable),
  source duration/frame rate, current-session automation/input log and the
  bottom status-message text from the failed attempt.
- Trace the complete route separately: Photos asset resolution/security access,
  local media materialization, package preparation, package/file existence and
  byte count, next-runloop picker presentation, picker completion/cancellation,
  and LumaFusion import/open result. A picker that appears without a valid
  package, or a valid package that cannot be imported by LumaFusion, is not PASS.
- Current-root evidence: `fallbackFinalCutProjectExportVideo` omits `fileURL`
  for a Photos source and `prepareLumaNewProjectExport` intentionally returns
  `lumaProjectPhotosUnsupportedMessage`; the existing package writer requires
  readable local URLs. Replace that unsupported contract rather than merely
  bypassing the guard.
- Do not require the owner to first export the album video to Files. If
  LumaFusion requires a file URL, materialize a bounded temporary local copy from
  the Photos asset, keep progress/cancellation visible, use the canonical media
  compatibility route, and delete temporary package/media artifacts only after
  picker completion or explicit cancellation. Never mutate or delete the album
  asset.
- Materialize every unique Photos-backed NLE source once, then remap every
  matching package clip to that owned local URL while preserving clip order,
  timeline/source start, duration, cut/trim semantics and subtitle rows. One
  primary-video copy is insufficient when mapped clips retain `ph://` sources.
  Two Photos assets with the same display filename must receive collision-safe
  package names and remain associated with the correct clips.
- Use a generation-scoped, owned Luma preparation transaction. It must clean the
  package directory, staged media and partial files on authorization failure,
  materialization/package error, explicit cancellation, stale generation,
  project switch, picker completion and picker cancellation. Stale generation A
  must neither present nor remove generation B. Add visible bounded progress and
  make the existing export Cancel action cancel this transaction, not only
  subtitle-video export.
- Preflight storage for the temporary media copy plus package copy, validate
  nonzero output/video track/duration before packaging, and fail explicitly for
  ZIP32 entry/package limits instead of creating a corrupt package. Update the
  Photos privacy copy to explain that normal playback remains direct while an
  explicitly requested Luma export uses a bounded temporary copy.
- Keep the `01.03.86 (418)` next-runloop presentation deferral for both
  LumaFusion and Final Cut Pro paths. Diagnose whether the remaining blocker is
  Photos authorization/asset availability, package preparation, premature
  temporary-file cleanup, or presentation-state overlap; do not add arbitrary
  delays or silently fall back to an empty package.
- Required focused tests: one Photos source split into multiple clips is
  materialized once with exact timing; same-named distinct Photos assets remain
  distinct; authorization/asset-unavailable/zero-byte/no-video/insufficient-space
  and ZIP32 failures remain explicit; package artifacts survive through picker
  completion; cancellation and every failed/stale path clean bounded temporary
  artifacts; stale export generations cannot present a picker or delete current
  work; default/explicit cancellation progress is monotonic; privacy wording is
  updated; and existing Files-backed Luma/FCPXML export behavior remains
  unchanged. Preserve a source assertion for the next-runloop presentation
  deferral.
- Required physical PASS: on the exact candidate SHA, build/install/readback on
  the connected iPad; open the album video; request LumaFusion export; observe
  the save-location picker; save the `.lfpackage`; import/open it in the installed
  LumaFusion app; and verify media duration, clip order/cuts and subtitle overlay
  rows against Taption. Owner real-touch confirmation remains the final behavior
  gate even when XCUI proves the pre-picker/package path.
- The current 28-minute owner project has no subtitles, and the Luma request
  rejects empty-subtitle projects before reaching Photos handling. For the Luma
  device gate, first use the controlled subtitle that this benchmark is required
  to generate/save (or another nonempty controlled subtitle); otherwise the run
  proves only `no_subtitles`, not Photos materialization or Luma import.

### Continuous whole-app top-10 latency loop — owner directive, 2026-07-22

- Continue until the owner explicitly stops the loop. Measure the complete app
  workflow, keep a ranked top-10 table of user-visible delays, and improve the
  largest exclusive cost first. After each accepted optimization, rerun the same
  matrix and replace the ranking with current evidence; do not keep optimizing a
  formerly expensive path after another path becomes the dominant delay.
- Canonical optimization fixture is exactly 30 minutes with 1,000 subtitles:
  `ios/Reports/BetaDeviceTest/release-01.03.73-405-interaction-performance-30m-1000-baseline/staging/test/taption-perf-30m.mp4`
  (`HEVC/AAC`, 1280x720, 60000/1001 fps, `1800.021333 s`,
  `1,865,556,934` bytes, SHA-256
  `230239ebfb408d04ba1fae3edc15e64818448d9f606937b3742b2ff8ed350dae`)
  paired with `taption-perf-30m.srt` (exactly `1,000` cues,
  `94,893` bytes, SHA-256
  `24e8386eaa6b9643cb17ff4f5d46378ac7393756e408bbb5d92100a59c30c82d`).
  Preserve this pair unchanged and verify both hashes before every run.
- The 28-minute Photos-backed no-subtitle owner project remains a separate cold
  open/waveform/Luma reproduction fixture. It may find a bug or establish the
  causal path, but an optimization is not promoted until it also passes the
  canonical 30-minute/1,000-subtitle comparison without changing subtitle text,
  order, frame timing, waveform truth, cut boundaries, project round-trip,
  playback or export output.
- The top-10 table must cover at least: cold/warm project open, player ready,
  waveform first render, timeline cold materialization, cue selection, scrub,
  pan/pinch/two-finger slice first preview, split/merge/trim/move, typing/commit,
  undo/redo, save/reopen, auto-caption stages and export preparation. Record
  wall time, main-thread time, invocation count, p50/p95/max, CPU, peak RSS,
  thermal state, dropped frames, body evaluations and cache hit/miss provenance.
- Execution loop: Dex freezes the baseline, acceptance criteria and exact
  device/fixture; KPD performs one bounded core-cost optimization in an isolated
  clean branch and opens a labelled PR; Dex reviews the exact head, proves
  focused counts, builds/installs/reads back on the USB iPad and runs the same
  A/B. PASS-only merge; FAIL returns to KPD with the failed assertion and raw
  evidence. One PR addresses one ranked cost so rollback and attribution remain
  unambiguous.
- Measurement correction for the provisional rank-3 `902.98 ms` result: the B3
  harness calls `previewTimelinePosition()` only and measures pending-input age
  at the next `CADisplayLink`; it does not issue or await an AVPlayer seek. A
  timed-out input remains pending and can be resolved by a later tick, so this
  number is render/root-state backlog rather than exclusive decoder or player
  cost. Split subsequent runs into request wall time, leaf-playhead display,
  actual player seek completion, pending depth/timeouts and root body-evaluation
  fan-out before assigning an owner.
- Next bounded interaction candidate after the project-open/waveform PR: for the
  global-canvas overview path only, defer subtitle and NLE clip selection
  publication during drag just as root `videoState` is already intended to be
  deferred; publish the final video/subtitle/NLE selection at most once on
  release. Do not alter waveform scrub or detailed timeline navigation live
  selection. On the fixed 30-minute/1,000-subtitle iPad fixture require 36
  intermediate inputs with zero root video/subtitle/NLE selection publishes,
  one exact release commit, zero Tier-B timeouts, warm input-to-leaf-display p95
  `<=16.67 ms`, max `<=33.33 ms`, at least 50% fewer body evaluations and D1/D2
  latency/body-evaluation non-regression within 10%.

### 8–60초 read-only 밴드 정적 텍스트 미표시 (의도적 보류) — 2026-07-17

- v337이 밴드에서 세그먼트를 고대비 aggregated bar로 복구했지만, 정적 텍스트
  타일은 여전히 물질화되지 않는다(`materializesTextAndEditBodies`가
  `allowsTimelineEditing` 게이트). 자막-only 프로젝트는 같은 줌에서 텍스트가
  보이므로 오너가 차이를 체감할 수 있다.
- 밴드는 `usesLowZoomFullRangeRenderWindow`로 렌더 윈도가 0…totalFrames라
  전 블록 텍스트 물질화는 비용 폭발 — 후속 시 밴드 전용 렌더 윈도 협착을
  동반해야 한다. 오너가 바 표시로 부족하다고 하면 착수.

### project browser Cancel이 iPad에서 sheet를 안 닫음 (선재 의심) — 2026-07-17

- `testProjectBrowserSharedPopupChromePreservesActionsAndCancel` iPad 2회 연속 FAIL
  (Cancel tap 후 sheet 유지). v289에서 iPhone 1/1 PASS, iPad는 당시 automation 실패로 미검증.
- 335+336 diff는 home/browser/ContentView 무접촉 → 이번 배치 회귀 아님.
- 증거: `ios/Reports/XCResult/v336-main-dc6b26b66-project-browser-cancel-r2-20260717T120227Z.xcresult`


### 캐논 SRT가 매니페스트 밖에서 재저장되는 오염원 (선재) — 2026-07-17

- 증거: `내 프로젝트 3` 매니페스트 mismatch 엔트리 = `내 프로젝트 3-mp4.srt`(캐논 SRT).
  어떤 저장 경로가 `<stem>.srt`를 다시 쓰면서 manifest.json 해시를 갱신하지 않는다
  (SRT 단독 저장·자동 저장 계열 의심). 그 순간 프로젝트가 stale이 된다.
- v334가 강등 열기+자가치유(다음 전체 저장이 매니페스트 재생성)로 사용자 피해는 차단.
  근본 수정 = SRT를 쓰는 모든 경로가 매니페스트 엔트리를 함께 갱신하거나 전체 writer를 경유.
- 진단 로그: `fcpxml_project_asset_state_reset`의 error 필드에 mismatch 경로가 찍힌다.


### AISS import full-suite crash + empty-model failure family (선재, main) — 2026-07-17

- v332 검증에서 발견, v331 baseline `90556feea`에서 동일 재현 확정(v332 책임 아님).
- `ContentViewModelTests+Import.swift:677` `projectReferenceTracks[0]` 크래시가 full
  `TaptionTests`를 매 실행 700+건 낙진 FAIL로 만든다. 같은 실행에서 AISS 임포트 계열
  10~18건이 "빈 모델" 증상(soft FAIL)으로 비결정 발생 — 병렬 실행 오염 의심.
- 용의 구간: 임포트 분리(`6b8279100`) · 자막 영속화(`f1d591a2a`) · VAD asset(`78bc011c9`)
  이후 full-suite 실행 기록이 없어 도입 시점 미상. 이분 탐색 필요.
- 증거: `ios/Reports/XCResult/v331-baseline-90556feea-full-20260717T065416Z.xcresult`,
  `ios/Reports/XCResult/v332-71dd5d541-full-20260717T070047Z.xcresult`.
- 1차 완화 후보: 677행 첨자를 `#require`/first-기반으로 바꿔 크래시→soft FAIL 강등
  (낙진 700건 제거, 진짜 실패만 남김). 근본 원인(임포트 빈 모델)은 별도 수정.

### real-device step 09 `edit_mode_subtitle_editor_focus` 플레이크 (선재) — 2026-07-17

- v331 재설치 재생에서 동일 FAIL(`expected_surface=subtitleEditor`, `probe_surface=normal`)
  확정. 2026-07-15 handoff의 "unrelated shared edit-mode probe failure" 기록과 일치.
- `real_device_basic_validation` 14 assertions 중 이 1건만 반복 FAIL — 프로브가 실제
  UX 결함을 가리키는지(편집모드 진입 실패) 하네스 결함인지 판별 필요.
- 증거: `/tmp/taption-v331-baseline-20260717/ios/Reports/BetaDeviceTest/v331-90556feea-step09-replay/beta-device-test.jsonl`.

### 30-minute / 1,000-subtitle felt-latency remediation — 2026-07-15

- Measurement implementation and final `01.02.51 (283)` device run are
  complete: `35/35` records, missing `0`, `PASS 0 / OPEN 35`, with 24
  Tier-A-pass/Tier-B-drop cases. Canonical evidence is
  `docs/validation_evidence/editing_latency_matrix_20260715.md`.
- First fix gate: restore STEP1 runtime behavior. D1/D2/D3 mid-scrub root
  `videoState` publishes must fall from `14/21/19` to `0/0/0`; D4 release must
  fall from `2` to at most one. Re-run D1-D4 and the real-touch scrub lane.
- Second fix gate: make gap-add one canonical publish so E8 D1 rebuild falls
  from `1` to `0`, then address structural Tier-A p95 in order: E9 multi-move
  `33.15`, F3 undo `20.21`, E8 add `14.80`, E5 split `13.47`, E6 merge `11.90`,
  F4 redo `10.24`, F2 commit `10.03`, E7 delete `9.23 ms`.
- Third fix gate: bound `TimelineViewportCanvas` body-evaluation cascades and
  repeat C2/H1/H2 CPU/frame-health measurements. Keep the current matrix as the
  pre-fix baseline.
- Physical XCUI initialization timed out twice before test execution. Real
  portrait waveform scrub, boundary drag, typing and high-speed-camera
  finger-to-photon proof remain OPEN.

### Owner-approved consolidated timeline interaction batch — 2026-07-15

- Execution is approved as one coordinated batch. Preserve the shipping D1
  timeline-cache splice/windowing path and split only narrowly owned pure
  policies or UI components from the existing long files.
- Gesture contract: red/green beans remain; the green bean rests at the common
  playhead center regardless of clip/subtitle selection. Handle and two-finger
  paths share one 0.5-second temporal detent. A 50% hold promotes to the
  destructive delete/join edge, a pre-dwell hard sweep stays pinned, and a
  direction reversal catches at the center for 0.5 seconds. Releasing at that
  center is a no-op; only continuing after the dwell starts the opposite edit.
- Clip contract: selected-clip trim arrows remain, are vertically centered and
  perform normal leading/trailing trim or extension. A trim changes only the
  subtitle touching that edited boundary; unrelated subtitles stay fixed and a
  touched subtitle shorter than the minimum duration is deleted. Clip and
  subtitle changes share one undo entry, while undo/redo preserves the current
  playhead frame. Analysis-created clip boundaries must be joinable.
- Presentation contract: remove the playhead pill visual, playhead cut-boundary
  arrow pair, analysis boundary pins/markers, selected-clip green waveform and
  yellow selection border, subtitle-track outer box and waveform outer box.
  Keep red/green beans and hit regions. Only the clip under the playhead uses a
  yellow waveform. Subtitle-segment text has no fixed 45-second visibility
  cutoff. If the complete subtitle text does not fit inside its current segment
  width, reduce only that segment's display font through bounded legible steps
  until the text fits; do not change the document text, timing, row height,
  selection hit region or export rendering. Represent every source newline with
  a compact fluorescent-red-family leading newline marker at the corresponding
  visual break so the owner can see that the following text starts after a line
  break. The marker is presentation-only and must not be inserted into copied,
  edited, saved, imported or exported subtitle text. At the minimum supported
  display font, preserve deterministic clipping/ellipsis rather than allowing
  text or the marker to overlap adjacent segments.
- Marker/project contract: user markers use red fill with a yellow outline;
  keyboard `M` and ruler creation share one path. Tap edits a memo, long press
  deletes, and memo content persists in the project asset. Persist selected
  subtitle, playhead, zoom, viewport, subtitle-list anchor and last editing
  target in `taption-project.json`; reopen restores the state with a nearest-
  subtitle fallback. Do not publish/autosave on playback ticks.
- Keyboard/UI contract: `<<` / `>>` text navigation must not physically collapse
  and re-show the software keyboard. Explicit keyboard hide suppresses automatic
  edit re-entry until a direct edit action. Preserve shortcut wording while
  adding an intuitive keyboard emoji. Standardize visible text-button height
  and font through shared metrics without shrinking the 44-point hit target.
- Validation gate: focused gesture, keyboard, NLE trim/subtitle sync, undo/redo,
  marker/project round-trip, adaptive subtitle-segment font fitting, newline-
  marker presentation and copy/save/export text equivalence tests; generic
  Debug/Release builds; then connected-iPad install and physical/log proof for
  both gesture paths, keyboard behavior, trim/undo, short/long/multiline segment
  text at narrow and wide zoom, marker memo/reopen, 120 Hz, dropped frames and
  RSS. Only after this gate may the next TestFlight upload proceed.

### Integrated edit-mode interaction — physical proof only

- Source, focused tests, build, TestFlight and the non-key-injection iPad
  automation batch are complete in `01.02.24 (256)` and moved to
  `complete_action_item.md`.
- OPEN physical behavior proof: confirm handle/red-green grips, the 50% + 1s
  detent, live editor/timeline caret, mode-transition frame retention, hold scan,
  boundary-arrow double tap, popup keyboard control and ESC/Space/Shift on the
  actual external keyboard. Record edit-mode touch p50/p95 and body/RSS A/B.
- The attempted physical XCUITest was blocked before test launch by iPad
  Automation Mode enablement timeout; do not count that as product PASS/FAIL.

### Permissive AV1 codec cutover

- Owner direction on 2026-07-13: remove SwiftVLC/libVLC from every shipping
  target and package resolution surface. Import only separately auditable,
  permissively licensed codec sources from Codex task
  `019f2d34-14ee-7a11-937a-c88a78316618`; no FFmpeg or VLC binary/source is
  allowed in this cutover.
- AV1 is the first priority. Pin `dav1d 1.5.2` as a standalone BSD-2-Clause
  decoder, reproduce both its copyright/license and AOM Patent License, and
  connect only the compressed AV1 decode stage to the existing
  AVFoundation/Core Media/VideoToolbox H.265 conversion pipeline. Apple
  frameworks remain authoritative for container IO, audio, output and normal
  hardware paths.
- Preserve already-generated valid `_enc` HEVC cache reuse. WebM is demuxed by
  pinned `libwebm 1.0.0.32`; VP8/VP9 are decoded by decoder-only
  `libvpx 1.15.2`, and Opus audio is decoded by `Opus 1.5.2`. The decoded
  video/audio is written only through AVFoundation/Core Media/VideoToolbox as
  HEVC/AAC. The source archives, notices, patent grants and reproducible build
  scripts are vendored independently from VLC and FFmpeg.
- Remove the libVLC frame/audio decoder owners, SwiftVLC package pin/link
  products and app/test-console routes that claim a VLC fallback. Retain
  historical release evidence as historical proof only.
- Validation gate: pinned dav1d/libwebm/libvpx/Opus source and binary hashes and
  notices are present; no
  `SwiftVLC`, `CLibVLC`, `libvlc` or FFmpeg reference exists in the current app
  target/package graph; focused codec/AV1/media-open/help/license tests PASS;
  generic iOS build PASS; built app has no VLC/FFmpeg symbol or bundled
  artifact. Physical AV1 behavior remains a separate device proof.
- Current source proof: iPhone simulator route/inspection/help and real
  AV1/VP8/VP9 fixture decode/transcode `34/34 PASS`, fixture-relocation codec
  subset `4/4 PASS`, Python release/license/support audits `32/32 PASS`, and
  generic device Release build PASS. Built-app inspection has VLC/FFmpeg bundle
  names `0`, forbidden symbols `0`, WebM test fixtures `0`, and new notice files
  `7`.
- Both source build scripts produce byte-identical device/simulator framework
  hashes across two consecutive clean rebuilds; the dav1d simulator cross-build
  also proves its prefixed ARM NEON symbols at link and runtime.
- Connected iPad Pro 12.9-inch (6th generation) Release build/install/launch and
  installed metadata `com.taption.app` / `01.02.22 (254)` PASS. This closes only
  the install gate, not physical codec behavior or thermal proof.
- App Store packaging follow-up: both vendored framework bundles now include
  required version metadata on device and simulator slices. The archive and IPA
  were inspected directly, strict code-sign PASS, and `01.02.23 (255)` reached
  App Store Connect `VALID / INTERNAL_ONLY`. This closes packaging acceptance,
  not codec behavior or legal/product approval.
- Current iPad functional route proof is complete: AV1 decode/HEVC conversion
  `7/7 PASS`, VP8 and VP9 WebM decode/HEVC conversion `5/5 PASS` each, with no
  workflow failures. Evidence is under
  `ios/Reports/BetaDeviceTest/01.02.24-256-{av1-route,vp8-transcode,vp9-transcode}-physical/`.
- OPEN before release: fresh legal/product, binary-size and App Store risk
  approvals plus iPhone AV1/VP8/VP9 behavior and longer thermal/peak-memory
  soak. The prior VLC-era approval packet is not accepted for this runtime.

### iPhone public Release + FCPXML assets project contract

- Implemented candidate `01.02.16 (248)`: Release target includes iPad+iPhone;
  iPhone keeps the shared algorithms/UX and uses only the Phone layout.
- Phone UI: subtitle editor viewport is capped at three standard rows; the
  video-player close X remains top-right; a new hamburger menu sits before
  Canvas with the shared project/editor actions and Exit at the highest video
  overlay touch priority. The top main playback widget owns a separate 64pt
  lane and no longer overlaps the global canvas/zoom toolbar/touchpad.
- Sole project format: `<VideoName>.fcpxml` plus
  `<VideoName>.assets/<VideoName>.srt`, `manifest.json`, and
  `taption-project.json`. Legacy `.aissproj` is excluded from picker, managed
  listing, recent history and delete/open routing.
- FCPXML authority: Clip Analysis boundaries become actual same-source clip
  splits; subtitle titles are embedded in FCPXML. JSON stores non-FCPXML editor,
  VAD/STT, LoRA identity, cut evidence, speech ranges, style and graph state.
- Current proof: generic Release build PASS; earlier connected-iPad focused
  suites `29 PASS` with `7` removed legacy tests skipped; iPad Air 11-inch
  (M4) simulator rerun `21 PASS`, `7 SKIP`, failures `0`; iPhone layout/policy
  plus overlay/no-overlap UI `42/42 PASS`; iPad Canvas UI smoke `1/1 PASS`
  after classifying one simulator
  runner Busy preflight as runner noise and rerunning cleanly.
- OPEN: reconnect iPhone/iPad, install/launch Release `01.02.21 (253)` or later, verify
  installed metadata, capture the phone hamburger/Canvas/X/three-row layout,
  and execute one saved-project round trip from the live app.
- AI Subtitle Studio parity remains OPEN until its current dirty benchmark
  batch closes and the same FCPXML/assets fixture plus Taption cut policy port
  passes there.

### Language policy physical behavior proof

- Active source is the owner-promoted `01.02.00` language-policy bundle,
  profile `kor_lora+kor_dl`, SHA-256
  `efbcab2136e186e93e9384fbd2c1eee4a58b45d46b0c9b7a2c3f3071bd7b02ad`.
  It is vendored byte-for-byte from AI Subtitle Studio's completed `52/52`
  corpus (`30,240` truth rows, `194` media, `707` windows); Python parity and
  Swift Package tests pass.
- OPEN device proof: after the next requested install, visually confirm Help
  shows `LoRA Policy v01.02.00`; run Korean and non-Korean Auto Caption samples
  to confirm Korean boundary-lexicon isolation, generic 1.5x packaging,
  terminal-period preservation, exact-cut immutability and zero cut-crossing
  bridge behavior.
- Runtime watcher/auto-replace stays prohibited. Future owner policy updates
  require another explicit versioned vendoring and parity review.

### 자막학습 (user subtitle-learning) menu — owner feature (design locked)

Owner 2026-07-15: ship the owner-trained policies as the default and let users
train a per-language custom policy from `(video, subtitle)` pairs. Full design,
phasing and guardrails: `docs/planning_queue/subtitle_learning_feature_design_20260715.md`.

- Locked decisions: on-device statistical fit **+ MLX neural adapter**;
  import/export capable (owner also trains externally); base disable **per
  lora/dl** (reuses `language_specific_lora_enabled`/`_dl_enabled`).
- Extends the existing `language_policy_registry_v1` `extension_contract`
  (`<lang>_lora`/`<lang>_dl`, ISO_639_3 key = the 3-letter prefix) with a
  user-scoped custom overlay; resolution `custom_<lang>` → `builtin_<lang>` →
  `generic`, fail-closed (failing custom auto-rolls back).
- **Implemented in `01.02.38 (270)`:** registry overlay and fail-closed
  resolution, pair extraction, statistical fit and byte-identical Python/Swift
  parity, import/export bundle seams, menu UI, correction-note auto-apply,
  persistent edit-derived suggestions, lint highlighting, learning guidance and
  bilingual SRT/FCPXML.
- **OPEN only as a separate optional batch:** P3 MLX adapter (Dex device,
  thermal/battery/charge+idle/120Hz gated, low-end excluded). No MLX dependency
  is present in `270`.
- Guardrails: do not modify the AISS repo; MLX is MIT (confirm before adding);
  runtime auto-replace stays owner-gated.
- Companion A — **단어교정노트 (word correction note)**: user-maintained
  `{from→to}` term-correction map (distinct from `boundary_lexicon`), same
  versioned+registry+import/export+fail-closed pattern; post-STT auto-apply +
  editor re-apply; `text`-only (frame-grid untouched); correction pairs also
  feed the learning fit. Mostly device-free (KPD).
- Companion B — **on-device text-enhancement harness (spell/translate)**:
  iOS forbids CLIs/subprocesses — the "harness" is an in-app Swift service chain
  `note → UITextChecker spell → FoundationModels grammar (opt, gated) →
  Translation (opt)`. Translation already integrated (`HelpScreenView`
  `TranslationSession`); extend to captions. Cloud AI deferred (opt-in only,
  never default). AISS desktop CLIs cannot run on iPad; import their DATA only.
- Full design incl. both companions: `subtitle_learning_feature_design_20260715.md`.
- Validation: learning/timeline/frame-grid/undo `147/147 PASS`, navigation
  `1/1 PASS`, generic Debug/Release PASS, and connected-iPad spell/translation/
  grammar framework probe changed all three test strings. Physical XCUI menu
  automation was infrastructure-blocked before assertions by Automation Mode
  enablement timeout; direct device logs are retained separately.

### Selective STT2 Turbo refinement — remaining phone/cold-download gate

- Current source implements a downloadable STT2 Turbo 632 MB model, `Use STT2`
  check and explicit `Full STT2 Comparison` check in Auto Caption. The controls
  are visible and actionable on the internal/TestFlight channel without Admin
  Mode; public App Store builds remain hidden and fail-closed. STT1 publishes
  progressively first; mobile displays only one final assembled subtitle track.
- Desktop-parity selective planning covers STT1 omissions, speech-backed long
  gaps and confidence `<= 0.64`, with 0.45-second padding, 8-range / 45-second
  budgets and minimum replacement improvement `0.02`. Replacement preserves
  the STT1 row identity/timing; exact cut-aligned edges remain immutable.
- Turbo loading is deferred until STT1 completes. The STT1 cache is released at
  lane handoff and the Turbo cache is released after STT2 so both Core ML models
  do not remain resident on mobile.
- Public App Store builds remain off. iPhone is selective-only. Full comparison requires
  a high-tier iPad, at least 7 GB memory, nominal thermal state, external power,
  Low Power Mode off and safe memory pressure.
- Local proof: policy `4/4 PASS`, menu/catalog adjacency `5/5 PASS`; the focused
  iPhone internal-channel/Admin-off regression suite `6/6 PASS`; generic iOS
  build PASS. Evidence:
  `docs/validation_evidence/selective_stt2_turbo_20260713.md`.
- Connected high-tier iPad proof is complete in `01.02.25 (257)`. Selective
  Turbo inference passed after STT1 stream/cache release and bounded memory
  recovery: 181.05s, two inserted rows and one final publish. Full comparison
  passed on a six-second track in 181.92s. Both lanes ended `complete` with
  workflow failures `0`; reports are
  `ios/Reports/BetaDeviceTest/01.02.25-257-stt2-selective-physical-r2/` and
  `ios/Reports/BetaDeviceTest/01.02.25-257-stt2-full-physical-r2/`.
- OPEN: prove a cold network Turbo download and the selective lane on an
  iPhone, including latency/thermal/final-track evidence. Public App Store
  enablement remains a separate owner decision.

### Large-project cut alignment, popup and visible-window performance proof

#### Imported subtitle timing alignment and unified transport navigation

- Owner-approved batch: when an external SRT/TXT subtitle track is imported
  after cut analysis, align nearby subtitle edges to existing exact clip/cut
  boundaries before publishing the imported document.
- Close every imported gap shorter than 1.0 second at one shared frame. Target
  priority is `cut_exact`, then a VAD range edge inside the gap, then the
  frame-quantized 50:50 midpoint. Preserve subtitle IDs, text, source order,
  speaker metadata and minimum frame duration; produce no overlap.
- Each newly confirmed Clip Analysis boundary applies the same policy and
  publishes the changed subtitle rows immediately. The expensive player
  composition rebuild, undo registration and autosave remain one completion
  batch.
- Auto Caption adds an explicit `Align Cuts & Gaps` command. It applies the
  current exact-cut/VAD/midpoint policy in one undoable document commit and is
  idempotent when no timing changes remain.
- Main playback `<<` / `>>` stay yellow whenever video transport is enabled and
  ignore clip/subtitle selection as a navigation input. They move through the
  sorted, deduplicated union of every real subtitle start/end, every video clip
  start/end and the timeline endpoints, using the playhead as the directional
  cursor.
- Required proof: pure priority/one-second/identity/overlap tests, import-time
  integration, progressive-cut display publication, one-shot menu commit and
  idempotence, selection-independent transport ordering, phone/pad yellow
  presentation and generic iOS build.
- Current source implementation complete: external subtitle import applies the
  common frame policy before its first document publish; the common target
  order is `cut_exact > VAD > 50:50 midpoint`, exact-aligned edges are
  immutable, and only gaps strictly shorter than 1.0 second are closed.
  Progressive cut callbacks reuse the same policy while retaining one heavy
  completion commit. Auto Caption exposes `Align Cuts & Gaps` as an idempotent,
  one-undo command.
- Connected-iPad focused policy/import/progressive-display/manual-command/
  transport/Help tests: `19/19 PASS`, failures `0`, skipped `0`. Host UI
  contract check confirms two permanent yellow boundary controls, no selected-
  clip routing in the main jump handler, and the Auto Caption command callback.
  Generic iOS build PASS. Logs:
  `ios/Reports/Logs/approved-subtitle-alignment-focused-device-tests-rerun.log`
  and
  `ios/Reports/Logs/approved-subtitle-alignment-generic-build-final.log`.
- OPEN visual proof: on the current iPad and iPhone build, import an SRT after
  cuts exist, watch one later cut arrive during analysis, invoke Align Cuts &
  Gaps, and press yellow `<<` / `>>` across interleaved subtitle/clip edges.
  This visual/touch gate does not block the source implementation result.
- Current-iPad automated video-analysis rerun on `01.02.25 (257)` passed all
  ten app assertions with workflow failures `0`, including progressive result,
  VAD/cut state and storage audit. This closes the automated lane only; the
  visible in-flight movement and boundary-popup observation above stays OPEN.

- Implementation in `01.02.14 (246)`: compatible short captions merge before
  cut-edge snapping; boundary overwrite requires the action popup; progressive
  cut publication defers composition rebuild/undo registration to one batch;
  boundary-drag proposals no longer copy all preview subtitles.
- Dex proof complete: connected-iPad focused tests `13/13 PASS`, install/launch
  metadata `01.02.14 (246)`, popup host-source guard `1/1 PASS`.
- OPEN owner/device proof: on the representative large project, cross a real
  subtitle boundary and visually confirm the popup; run clip analysis once and
  confirm global-canvas/timeline/editor movement stays synchronized, generated
  SRT overlap count is zero, and composition rebuild starts once at completion.
- Final Cut validation is intentionally deferred by owner direction.
- 2026-07-13 owner interaction-range contract implemented in the current source
  candidate: subtitle timeline editing is enabled only from the triangle
  visible-duration preset (default 8 seconds) through maximum zoom. Wider zoom
  levels and fit-to-view keep the static overview surfaces but materialize no
  per-segment edit bodies, boundary handles or track hit-test overlay. Crossing
  below the threshold cancels local previews and text focus without committing
  a document mutation. Pure zoom-policy and adjacent static-render-cache tests,
  plus generic iOS build, pass. Focused iPhone 16 and iPad Air 11-inch (M4)
  simulator UI tests both confirm read-only -> triangle editing -> read-only.

#### Visible-window local preview — automated physical A/B complete, tactile gate open

- Current source and deterministic device automation complete the computation
  phase. Boundary drag,
  whole-segment move and multi-selection move capture one immutable source
  context, keep full reconciliation ranges private to the gesture manager and
  publish only the changed row/neighbor frame ranges to the SwiftUI preview
  clock. The full subtitle document remains unchanged until release.
- Goal: during subtitle boundary drag, whole-segment move and length adjustment,
  update only the visible viewport plus the directly affected neighboring rows.
  Do not republish the full subtitle document or rebuild global derived surfaces
  on every gesture tick.
- Interaction contract:
  1. Gesture begin captures one immutable document snapshot and reuses sorted
     frame ranges, ID indexes, snap candidates and cut candidates.
  2. Gesture updates write only a local preview overlay for the active row,
     covered neighbors and current visible window.
  3. Gesture release performs one full-document overwrite/merge/snap
     reconciliation, then publishes subtitles, undo, unsaved state and autosave
     exactly once.
  4. Gesture cancellation discards the preview with zero document mutation.
- Clip Analysis contract: confirmed cut records remain incrementally durable and
  completed clips remain visible immediately. Every resolved boundary also
  publishes cut-aligned subtitle timing in the same main-actor callback. If the
  clip was already split before the current subtitle snapshot, the callback
  re-runs exact-cut subtitle alignment instead of treating the duplicate split
  as finished. Only visible-window presentation updates synchronously;
  offscreen derived layout and player composition are coalesced into bounded
  batches or the completion commit.
- Current source proof for progressive clip/subtitle publication: iPad Air
  11-inch (M4) simulator focused runtime/source tests `3/3 PASS` and generic iOS
  build PASS. Connected-iPad deterministic interaction proof now runs at
  representative 30-minute/1,000-subtitle scale in `01.02.28 (260)`.
- Local-preview proof: focused iPhone simulator policy/manager/model tests cover
  a 100-row document, segment move, selection move, commit and cancellation.
  The scheduled preview overlay is limited to the changed rows while the
  immutable source context retains the complete range map. Cancellation keeps
  the document and undo depth unchanged. Final counts and build evidence are in
  `docs/validation_evidence/optimize2_execution_20260713.md`.
- Data-structure policy: prefer contiguous arrays, binary search over ordered
  frame ranges, ID dictionaries and retained viewport caches. Use Accelerate /
  SIMD only for measured numeric kernels; do not blanket-vectorize SwiftUI or
  document mutation code.
- Primary owners:
  `SubtitleFrameTrackGestureManager+Drag.swift`,
  `ContentViewModel+SubtitleDrag.swift`, `SubtitleBoundaryDragging.swift`,
  `SubtitleSegmentMergeProposal.swift`, `ContentViewModel+NLEMulticlip.swift`,
  `SubtitleFrameTrackView.swift`.
- Acceptance evidence:
  - drag-tick full `subtitles` publish count `0`;
  - drag-tick undo/autosave/global-cache invalidation count `0`;
  - release document publish and undo registration count `1/1`;
  - cancel model diff count `0`;
  - visible render-node count stays bounded by viewport + margin;
  - popup/overwrite/merge behavior and snap priority remain unchanged;
  - current large-project comparison records preview p50/p95, main-thread time,
    static-surface rebuild count and composition rebuild count.
- Device automation gate complete: session
  `F1A233B1-1D30-40CF-ADFB-8436DD92664A` passed at 120Hz with all five zoom
  levels under the `8.33 ms` p95 budget, visible clip materialization bounded
  to `2...5`, parent keyboard publishes `0`, and cancel document mutation `0`.
  Real-finger popup/touch-to-photon and the full Clip Analysis visual scan remain
  required; deterministic automation does not close those tactile/visual gates.

#### Optimize2 render/index/memory source pass

- Implemented: explicit equality boundaries for subtitle rows, timeline blocks
  and global canvas; revision-cached playhead subtitle/clip indexes; target-size
  AV1 image generation; autorelease-pooled/reusable cut-feature scratch memory.
- AI Subtitle Studio dense grouping is ported as visual-only static aggregation:
  maximum 4 device-pixel gaps, desktop ultra-dense thresholds, interaction IDs
  preserved, and disabled in the triangle-to-maximum editing range. Source
  subtitle text/order/timing and exact cut edges are never grouped or mutated.
- Proof: focused iPad Air 11-inch (M4) simulator suites `156/156 PASS`, generic
  iOS build PASS. Evidence:
  `docs/validation_evidence/optimize2_execution_20260713.md`.
- Current-iPad app-log A/B is complete with one identical 30-minute/1,000-row
  fixture: subtitle/body counts and 120Hz minimum refresh are preserved while
  CPU and peak RSS improve. Evidence:
  `ios/Reports/Instruments/01.02.25-257-30m-1000-baseline/` and
  `ios/Reports/Instruments/01.02.26-258-30m-1000-candidate/`. The candidate
  performance source is retained in `01.02.28 (260)`.
- Current-iPad deterministic boundary-drag computation is also complete at
  30-minute/1,000-subtitle scale: triangle p50/p95 `5.855/6.075 ms`, maximum
  p50/p95 `5.255/5.917 ms`, with every sampled p95 below `8.33 ms`.
- OPEN: real-finger touch-to-photon p50/p95, a valid SwiftUI Instruments trace
  and the oldest-supported-iPad performance matrix. These are not implied by
  the deterministic gesture-manager automation or app-log playback A/B.

### Manual same-direction two-finger touch latency

- Need one owner/manual same-direction two-finger slice on the installed build.
- Required fields: `touch_event_source=ui_touch`, physical slice mode, visual,
  request, drag summary, model commit and touch-to-photon p95.
- XCUITest pinch and deterministic slice replay remain useful but are not a
  substitute for this physical gesture.

### Keyboard owner repro

- 2026-07-13 iCloud log `TaptionLogs-20260713-121903.txt.gz` reproduces the
  no-subtitle/no-silence-row keyboard-hide loop on iPad `01.02.17 (249)`.
  UIKit did report `hidden_or_collapsed`, but `timeline_subtitle_count=0`
  coexisted with one synthetic full-duration editor gap and a stale editing
  target. `recent_timeline_focus_grace` repeatedly re-armed focus while active
  and focused text-input registrations were both false.
- Current source treats zero document-backed timeline rows as an explicit
  hide boundary before focus retention, clears deferred focus/retention and
  exits editing. Focused keyboard policy/controller tests `97/97 PASS`; generic
  iOS build PASS; `01.02.22 (254)` is installed. OPEN: confirm one real iPad
  software-keyboard hide produces `empty_timeline_editing_dismissed`, keyboard
  height 0 and editing -> normal without a refocus loop.

### Real external keyboard matrix

- Requires an actual connected hardware keyboard.
- 2026-07-12 `01.01.77 (209)` focused device gate: source/orientation policy
  tests `14/14` PASS, but the app reported `hardwareKeyboard 0`; the physical
  external-keyboard UI assertion correctly failed.
- 2026-07-12 `01.01.79 (211)` connected-keyboard proof closes the UI-layout
  contract: `hardwareKeyboard 1`, effective layout height `0`,
  `landscape_normal`, inline editing active, no software-keyboard landscape
  frame; focused result `15/15` PASS. Screenshot:
  `ios/Reports/XCResult/external-keyboard-normal-ui-211-attachments/A91CF137-EF93-497C-A1E4-E41AF24D8BF8.png`.
- The broader key-command matrix below remains separate from this closed layout
  regression.
- 2026-07-12 environment audit: `AULA F108 5.0` is connected to the Mac, not
  the iPad. Do not count the Mac Bluetooth state as iPad hardware-keyboard
  proof; pair a keyboard to the iPad before running this matrix.
- Prove Space, F2, Ctrl+Delete, Tab, arrow repeat, modifier-arrow boundary edit,
  Up/Down, Escape, Enter/Shift+Enter and text cursor/transfer routes.
- Prove inline subtitle edit retains focus without software-keyboard layout
  lift; also run a no-hardware control.
- 2026-07-13 iCloud log `TaptionLogs-20260713-121903.txt.gz` confirmed the
  reported regression: physical key events arrived while
  `hardware_keyboard_present=false`; the app synthesized `320pt` keyboard
  height, selected `landscape_keyboard_editing`, and ESC logged `pressed` but
  retained the editing session. Current source promotes real `UIPress`
  activity to hardware-keyboard presence, forces effective layout height 0,
  and routes ESC through explicit editing dismissal. Focused policy/responder/
  text-input tests `80/80 PASS` and generic iOS build PASS; a real connected
  keyboard rerun remains the behavior gate because simulator `typeKey(.escape)`
  does not exercise the physical iPad press route.

### Owner visual feel batch

- Cut-arrow ghost drag destination and zero-delta no-commit.
- Playhead/green-bean 50% detent and push-past delete feel.
- Single yellow highlight during drag and immediate playback handoff.
- VAD red-overlay dimming and ruler triangle-pin handling.
- Automated source/model proofs exist, but these tactile/visual judgments stay
  open until observed on the current build.

### Runtime optimization execution queue

This section is the sole active owner of the remaining runtime optimization
work. The former standalone worklist was consolidated here and deleted on
`2026-07-13`. Completed execution items were removed after checking current
source, Git history and retained validation artifacts. Re-add an item only when
a current-session regression or a new owner requirement reopens it.

#### Optimize2 migration completeness ledger

The standalone `docs/optimize2.md` no longer exists. Its complete semantic
content is retained here as live gates and operating constraints; implemented
source findings keep their detailed proof in
`docs/validation_evidence/optimize2_execution_20260713.md` rather than being
reopened as unfinished work.

- Implemented findings 1–8: immutable boundary-drag context reuse; equality
  gates for editor rows/timeline blocks/global canvas; revision-indexed
  frame-to-subtitle/clip lookup; nonvolatile snap-candidate caching; lazy drag
  diagnostics; target-size/autorelease-pooled AV1 frame generation; and
  autorelease-pooled reusable cut-analysis scratch memory. Current-iPad
  session-filtered A/B on the same dense fixture passed: every audited cache
  build/eval rate was non-regressing, main-hop allocations/tick were `0`, and
  RSS p95 improved `146.66 MB -> 143.16 MB`. The SwiftUI Instruments candidate
  trace contained no SwiftUI data after three capture attempts, so trace-based
  p50/p95 and oldest-device completion remain OPEN.
- Repeated-work policy: use revision-keyed memoization, sorted interval binary
  search, prefix sums/range summaries, neighbor-only incremental maintenance,
  two-pointer sweeps, retained multi-resolution data, integer frame arithmetic,
  one affine viewport transform and dirty-flag/coalesced publication. Preserve
  Swift Array as editable source truth unless a measured numeric kernel proves
  a different representation wins.
- Compute-placement policy: redundant scans, allocations and SwiftUI body work
  stay CPU algorithm problems; dense static visuals may use GPU rendering;
  pixels/compositing use Core Image/Metal/vImage; waveform DSP uses Accelerate;
  STT/denoise use Core ML/Neural Engine. Optimize in order: algorithm, memory
  locality, measured SIMD/numeric kernels, and almost never hand assembly.
- iPhone policy: profile the actual lowest supported phone; reduce preview
  resolution, cache limits, waveform/detail/effects and worker width before
  refresh rate; react early to thermal/memory pressure; keep the three-row Phone
  layout; never substitute the connected iPhone 14 Pro for the low-end gate.
- Decode/proxy rule: if `VTIsHardwareDecodeSupported` says the source is
  hardware-decodable, scrub the original with tolerant/keyframe seeking and
  bounded output size. If native decode is the bottleneck, create `_enc` HEVC
  once off-main and reuse it. Output downsampling does not make native AV1/HEVC
  decode cheaper by itself.
- Remaining axes are the seven profile-first items below: launch/first caption,
  document I/O, undo memory, export/burn-in, lifecycle, Observation/Combine and
  precise invalidation. Measurement, not additional speculative ideas, selects
  implementation.
- Device runbook order remains oldest supported iPad first, then a low-end
  supported iPhone. Use one representative dense/long/4K project plus AV1 and
  VP8/VP9 samples; capture SwiftUI, Time Profiler, Allocations/VM, scrub
  signposts, decode route and thermal state before/after on the same fixture.
  Record drag-tick main-thread time, range rebuild calls, body evaluations,
  frame-target lookup time, scrub FPS/hitch/CPU p95, peak RSS, hardware/software
  decode selection, time to thermal degradation and device-max refresh.

#### Acceptance baseline

- Source of truth for supported hardware:
  `docs/project_reference/COMPATIBLE_DEVICES.md`.
- Preserve the device's maximum refresh rate. Reduce preview resolution, LOD,
  effects, waveform detail and offscreen work before considering a frame-rate
  reduction. The only accepted exception is an OS-enforced limit such as Low
  Power Mode or a critical thermal state.
- Promote an optimization only when before/after evidence improves the target
  metric without breaking editing correctness, accessibility or export truth.

#### 1. Oldest-supported-iPad profile gate

- Run `ios/Scripts/run_oldest_ipad_instruments_ab.sh` on a real iPad 7th
  generation. A rehearsal on the current iPad Pro does not close this gate.
- Capture matching baseline/candidate SwiftUI and Time Profiler traces plus the
  retained scrub signposts and project-open/playback measurements.
- Classify the dominant cost before implementation:
  - SwiftUI per-segment layout or text measurement;
  - media decode/thumbnail/waveform work;
  - memory pressure;
  - another measured main-thread owner.
- Acceptance: scrub FPS up, hitch milliseconds per second down, CPU p95 down,
  open/playback remain smooth, and device-max refresh is held.
- Current connected iPad Pro 12.9-inch (6th generation) proves functional proxy
  generation/reuse and current-device regression safety, but is not the oldest
  supported hardware. The fail-closed harness and current-device rehearsal are
  recorded in
  `docs/validation_evidence/optimize_instruments_harness_rehearsal_20260713.md`.
  The rehearsal classified SwiftUI as dominant but rejected the candidate
  (`CPU +1.452pp`, main-thread `+0.332pp`, SwiftUI updates `+8,660`). Keep the
  final gate open until an iPad 7th generation (`iPad7,11` or `iPad7,12`) runs
  the same A/B plus retained scrub signpost and manual open/playback review.
  The independent adaptive presentation policy is implemented and retained in
  `docs/validation_evidence/optimize_adaptive_presentation_20260713.md`; it does
  not substitute for this oldest-device measurement gate.

#### 3. Conditional timeline render-surface work

Start only if the oldest-device profile identifies timeline rendering as the
dominant cost and a measured candidate improves it.

- Keep segments as sorted 1D frame intervals with one viewport transform.
- Cull visible intervals by binary search and draw dense segment visuals in one
  retained primitive pass. Reuse existing frame-X and render-surface owners.
- Keep Korean IME, selection, VoiceOver, Dynamic Type and RTL editing in native
  UIKit/SwiftUI controls; only dense non-editing visuals may move to Canvas or
  Metal.
- Add zoom LOD, local-origin rebasing and in-memory waveform/thumbnail tiles
  only where profiling identifies a measurable benefit.
- Do not convert the whole UI or dynamic segments into SVG/PDF assets.

#### 5. Touch and Apple Pencil latency

- Measure current physical touch-to-photon p50/p95 for scrub, boundary drag,
  selection and Pencil before changing capture behavior.
- Evaluate coalesced touches first; evaluate predicted touches only with
  correction-on-real-arrival and overshoot measurements.
- Keep touch handlers to local interaction state; document commit, undo,
  autosave and global cache work belongs at release.
- Use model-interval hit testing for dense tracks instead of expanding the view
  tree.
- Evaluate Pencil estimated properties and hover only on supported hardware and
  without changing direct-touch behavior.
- Acceptance includes gesture correctness, popup/snap behavior and zero model
  mutation on cancellation.

#### 6. Profile-first optimization axes

These remaining `optimize2.md` axes are now owned only by this queue. Do not
implement speculative rewrites before the named measurement identifies a real
cost; local analyzers and source tests may prepare the gate, but physical
latency, thermal and peak-RSS claims remain device evidence.

1. Launch and first-caption latency: measure cold launch and first Whisper
   result, then defer only the initializer/model work shown on the critical
   path.
2. Document I/O: profile autosave and large FCPXML/assets save/open; consider
   debounce, incremental serialization and background atomic write only after
   full-rewrite cost is demonstrated.
3. Undo/redo memory: measure retained history on a large project before moving
   any remaining full snapshots to command/diff storage.
4. Export/burn-in: profile Core Image passes, compositing and hardware encode;
   keep export truth unchanged and retain the AV1 reader/writer external gate.
5. App lifecycle: measure timers, cache residency and speculative prefetch
   across inactive/background transitions before adding release/pause policy.
6. Observation/Combine graph: count publisher fan-out and body invalidations,
   then coalesce only proven storms and retain progressive recognition updates.
7. Precise cache invalidation: instrument broad revision changes and narrow
   only keys that are proven to trigger unrelated recomputation.

Current non-device execution closes the highest-priority preview mutation path;
the repository already provides project-open/export analyzers and focused
source tests for later gates. None of the seven axes has enough current-session
measurement to justify another implementation in this batch.

#### Retained evidence

Historical completed proof remains in Git history, release notes and
`docs/validation_evidence/`. Current-device rehearsal and implemented media
paths are retained at:

- `docs/validation_evidence/optimize_instruments_harness_rehearsal_20260713.md`
- `docs/validation_evidence/optimize_adaptive_presentation_20260713.md`
- `docs/validation_evidence/optimize_array_cache_disposition_20260713.md`
- `docs/validation_evidence/optimize_media_scheduling_20260713.md`
- `docs/validation_evidence/optimize_preview_proxy_20260713.md`
- `docs/validation_evidence/optimize_av1_enc_cache_20260713.md`
- `docs/validation_evidence/optimize_vp8_vp9_inspection_20260713.md`
- `docs/validation_evidence/optimize_webm_hevc_execution_20260713.md`
- `docs/validation_evidence/optimize_empty_text_pass_experiment_20260713.md`

#### Verified iOS API references — deep research 2026-07-12

These concrete references back the media, adaptive and concurrency work above.
Re-verify against current Apple documentation before implementation.

- Proxy/low-resolution scrub: downscale via `AVAssetReader`/`AVAssetWriter`
  (`kCVPixelBufferWidthKey`/`kCVPixelBufferHeightKey`),
  `AVVideoComposition.renderSize`, or a low-resolution `AVAssetExportSession`
  preset. `AVPlayerItem.preferredMaximumResolution` is not a proxy mechanism;
  it limits download resolution over expensive networks.
- Off-main thumbnails:
  `AVAssetImageGenerator.generateCGImagesAsynchronously(forTimes:)` with
  `maximumSize`, loose `requestedTimeToleranceBefore/After`, and offscreen
  cancellation. For still images use `CGImageSourceCreateThumbnailAtIndex`
  with `kCGImageSourceThumbnailMaxPixelSize`.
- Hardware decode probe: `VTIsHardwareDecodeSupported(_:)`. Hardware AV1 decode
  exists only on approximately A17 Pro/M3 and later; older chips require the
  proxy/`_enc`/off-main path.
- Adaptive device-maximum FPS: `ProcessInfo.thermalState`,
  `thermalStateDidChangeNotification`, `isLowPowerModeEnabled`, and
  `CADisplayLink.preferredFrameRateRange`.
- Concurrency: user-interactive QoS for UI/touch, utility/background for
  media/export; `DispatchQueue.concurrentPerform` only for measured
  data-parallel batches with priority-inversion review; actors for shared state;
  AVFoundation reading/generation off-main.

Primary sources:
[generateCGImagesAsynchronously](https://developer.apple.com/documentation/avfoundation/avassetimagegenerator/generatecgimagesasynchronously(fortimes:completionhandler:)) ·
[AVAssetImageGenerator.maximumSize](https://developer.apple.com/documentation/avfoundation/avassetimagegenerator/maximumsize) ·
[VTIsHardwareDecodeSupported](https://developer.apple.com/documentation/videotoolbox/vtishardwaredecodesupported(_:)) ·
[ProcessInfo.thermalState](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.enum) ·
[isLowPowerModeEnabled](https://developer.apple.com/documentation/foundation/processinfo/islowpowermodeenabled) ·
[CADisplayLink.preferredFrameRateRange](https://developer.apple.com/documentation/quartzcore/cadisplaylink/preferredframeraterange) ·
[AVPlayerItem.preferredMaximumResolution](https://developer.apple.com/documentation/avfoundation/avplayeritem/preferredmaximumresolution) ·
[WWDC21 Swift concurrency: Behind the scenes](https://developer.apple.com/videos/play/wwdc2021/10254/) ·
[Apple AV1 support overview](https://bitmovin.com/blog/apple-av1-support/)

### Retained render-surface migration — only as a full SwiftUI-path replacement

The completed ledger names a "deeper retained CALayer/Metal surface migration" as
the next large CPU owner after C145/C147/C148. BUT `waste_action_item.md`
discarded `retained_tile_calayer_overlay_as_performance_fix`: retained CALayer
tiles **coexisted with** the SwiftUI path (did not remove it), adding overhead and
worsening CPU p95 `93.9 -> 97.8`, plus CJK / large-segment parity failures.

- Therefore pursue a retained / Metal surface ONLY if it **fully replaces** the
  SwiftUI text/waveform render for the target layer — no overlay coexistence, no
  byte-parity goal. Otherwise prefer the fan-out/windowing reducer above
  (higher-confidence, lower-risk).
- Treat as exploratory: prototype on a **separate branch** and measure against the
  discard's negative baseline before considering main.
- Priority: after the profile-driven reducer above.

### Editing/scrub performance — viewport update windowing + precompute-once cache

The app prunes off-screen render (C123–126) but still recomputes globally during
editing/scrub. Two coordinated methods guarantee no per-tick stutter; both hold the
device-max refresh and change no edit/document behavior.

**A. Precompute-once at gesture/edit start; per-tick is cache-only (no recompute, no
allocation).**

- On gesture/edit begin, capture one immutable document snapshot and build all derived
  data once into a session cache, keyed by `subtitlesRevision`: sorted 1D frame
  intervals, ID→index map, snap candidates, cut candidates, overlap set, and the
  `frame→x` scale. (The accepted "visible-window local preview" already mandates this
  snapshot.)
- Per tick (finger move / playback frame): cache reads only — binary search + one local
  preview-overlay write. Zero renumber/sort, zero dict rebuild, zero `filter`/`map`
  allocation, zero global publish (fixes the `optimize2` findings #1/#5/#6).
- On release: one full-document reconcile + subtitles/undo/autosave publish, exactly
  once. On cancel: discard the overlay with zero document mutation.
- Memory policy: session caches are bounded, revision-keyed and evictable (`NSCache`
  cost/count limits or purgeable memory), and released at gesture end so they never
  accumulate.

**B. Viewport update windowing — render AND update only the visible slice.**

- Model: a sorted array of 1D frame intervals + an ID→index map (single source,
  revision-keyed).
- Visible range: each scroll/zoom/tick derive `[v0, v1]` from the viewport transform
  plus a margin (~one screen width) for pre-materialization.
- Window: binary-search the sorted starts for the first/last interval overlapping
  `[v0−margin, v1+margin]` → a contiguous slice = the visible window.
- Materialize only the slice: off-screen segments have no view body, layout, boundary
  handles or hit-test overlay.
- Delta recycle: as the window slides, apply only entering/leaving segments and reuse
  nodes by stable ID; never rebuild the whole set.
- Window-scoped updates: on edit/tick, invalidate only segments intersecting the window
  plus directly-affected neighbors; publish a window-scoped (or per-row bus) change, not
  the whole `subtitles` array (ties to `optimize2` #2 Equatable rows/blocks); coalesce
  off-screen derived work into a bounded batch or defer until scrolled into view.
- Hit-test against the window's intervals by binary search, not the view tree.
- Margin + hysteresis at the window edge to avoid add/remove thrash; gate playhead work
  with `isPositionVisible`.
- Apply sites: editor row list (generalize the iPhone 3-row cap to a viewport window),
  timeline segment track / global canvas, thumbnail/waveform tiles (visible tiles only,
  zoom LOD), boundary-drag preview.

Acceptance:

- Visible render-node count bounded by viewport + margin, not O(document).
- Per gesture/tick: off-screen full-`subtitles` publish `0`, off-screen body-eval `0`,
  global-cache invalidation `0`, per-tick heap allocation `0`.
- Scrub fps up, hitch ms/s down, CPU p95 down, device-max refresh held; no
  behavior/accessibility/edit-correctness regression.
- Keep an optimization in the shipping path only when same-device A/B is outside
  measurement noise (working convention: about `2%` or more) **or** it crosses the
  applicable p95 budget line, with all focused regression tests unchanged. A smaller
  delta is still accepted when repeated A/B proves it is outside noise.
- A change that does not clear that gate is not discarded. Defer it to one bounded
  **micro-optimization batch** after the structural queue is exhausted, then apply
  tier-3 Swift/C-level techniques only to profiler top-N hot functions and measure the
  combined batch once on the same device.
- Ties to the accepted "visible-window local preview" and `optimize2` findings #1/#2/#3.

**`01.02.33 (265)` implementation checkpoint — structural path retained, cold
budget remains OPEN:**

- The editor list now binary-searches a stable-ID viewport slice with hysteresis,
  visible-only movement and direction-biased settle prewarm. Timeline edit bodies use
  the same movement/settle contract; overview zoom remains read-only.
- The 30-minute / 1,000-subtitle connected-iPad A/B reduced editor materialization
  `2,000 -> 75` rows and movement-time timeline materialization
  `27/14/7/7/7 -> 11/6/3/3/3`, exactly matching each visible subtitle count.
- Cold timeline p50/p95/max improved
  `13.323/13.793/15.037 -> 11.978/12.090/12.739 ms`
  (`-10.09/-12.35/-15.28%`). This is outside the `2%` noise convention, so the
  structural ordering/pass reduction is retained. The p95 still exceeds `8.33 ms`,
  therefore the remaining top-N cold-cache owner moves to the bounded
  micro-optimization batch instead of being claimed complete.
- All five boundary-drag p95 samples remained within the 120Hz frame budget
  (`5.069...5.336 ms`), maximum display refresh remained `120Hz`, and focused
  viewport/render-window/undo/gesture/VAD/cut/timeline-row/index regressions plus
  generic and Release builds passed.
- Evidence: `docs/validation_evidence/editor_viewport_windowing_20260714.md`.

**`01.02.43 (275)` top-N checkpoint — row optimization retained, cold budget
remains OPEN:**

- DEBUG substage profiling identified timeline-row construction as the first
  measured owner. Direct stable-UUID bytes plus row-capacity reservation reduced
  same-device cold p95 `12.120 -> 9.542 ms` (`21.3%`) and timeline-row p95
  `4.960 -> 2.538 ms`; the historical synthetic-silence IDs remain identical.
- The owner-requested triangle-zoom computation p95 values all passed `8.33 ms`:
  subtitle length `4.797`, subtitle drag `4.960`, edit entry `0.035`, text input
  `0.002`, edit-mode drag `4.979`, edit-mode length `5.037 ms`. SwiftUI focus and
  real-finger touch-to-photon remain separate physical gates.
- D1 supported edit full rebuild counts remain `0`; unsupported fallback remains
  `1`. A frame-index offset-map experiment regressed cold p95 to `10.091 ms` and
  was removed under the `2%` gate.
- Remaining p95 owners: timeline rows `2.538`, timeline frame index `2.493`,
  displayed frame index `1.265`, overlap `1.122`, index snapshot `1.101 ms`.
  The cold target therefore remains open at `9.542 > 8.33 ms`; do not blanket-
  rewrite these structures without a new measured top-N batch.
- Evidence: `docs/validation_evidence/timeline_cold_performance_20260715.md`.

**C. Array/matrix vectorization + numeric types (tier-3 — large batches only).**

- Struct-of-arrays: parallel `startFrames` / `endFrames` / `xs` / … arrays for cache
  locality and SIMD, instead of an array of structs.
- **Frame counts/indices: `Int32`.** Exact integer, 4 bytes, headroom ~2.1 billion —
  far above any real video (a 10-hour 120 fps clip is ~4.3M frames). Do **not** use
  `Int16` (max 32,767 ≈ only ~9 min at 60 fps → overflow/corruption) and do **not** use
  `Double` (8 bytes — larger, not smaller — and float drift at large frame counts / high
  zoom; frames are discrete counts and must stay integer). `Int32` over `Int64` also
  halves the array footprint → better cache/SIMD for large frame arrays.
- `frame→x` as one vectorized affine per zoom, cached: convert frames to `Float32` and
  compute `x[i] = frame[i]*scale + offset` via `vDSP_vsmsa`; keep the canonical frame
  value as `Int32` (Float only for sub-pixel position math).
- Numeric kernels only: waveform RMS/peak/decimation/FFT via `vDSP`; scene/pixel diff via
  `vImage`; cumulative/range queries via prefix-sum arrays (O(1)).
- Small fixed transforms/color via the `simd` module (`SIMD4`, `simd_float3x3/4x4`);
  large-N segment quads via Metal (one transform-matrix uniform + instance buffer).
- Priority: tier-3 (algorithm > memory/cache > SIMD/matrix > hand asm). Apply only where
  the batch is large (waveform, full-timeline `frame→x` precompute, pixels); keep the
  small per-frame visible window and SwiftUI/document code scalar — do not
  blanket-vectorize.

### Zoom-gated + load-on-settle segment materialization (owner design)

Stutter grows with total subtitle-segment count. Materialize only what is on screen,
and defer loading the rest until movement settles. Triggers are the playhead position
and the zoom ratio (viewport transform).

- **Zoom gate:** per-segment text and edit bodies load only from the triangle
  visible-duration preset (default 8 s) through 100% zoom — the existing
  interaction-range contract. At displayed `0...50%`, keep only ruler,
  waveform, playhead and navigation surfaces and materialize **no** subtitle or
  NLE clip blocks. At `51%` read-only block surfaces return; below the triangle
  still load **no** subtitle-segment edit bodies/text/handles. From the triangle
  onward, text becomes visible and segments materialize.
- **Visible-window focus:** within the edit range, materialize only the segments inside
  the current viewport window (from playhead position + zoom ratio → `[v0, v1] + margin`,
  binary-searched over the sorted intervals). Off-window segments are not loaded.
- **Load-on-settle:** during active pan/scroll/playhead motion, render only the visible
  window; defer materializing newly-entered / off-window segments until motion settles
  (debounced "movement confirmed"), so navigation stays fast. Optionally pre-warm a
  one-screen margin.

Acceptance:

- Navigation/scroll stays smooth regardless of total segment count; the materialized
  segment count is bounded by the viewport window, not the document.
- Entering the edit range from the triangle materializes only the visible window; below
  the triangle, materialized segment bodies = `0`.
- During motion, off-window materialization = `0`; it completes after settle.
- Device-max refresh held; no edit/behavior/accessibility regression.
- Ties to the Priority 1 interaction-range contract, the accepted visible-window local
  preview, and the "Editing/scrub performance — viewport update windowing" item above.
- Current `01.02.61 (293)` source implements the displayed `0...50%` block
  suppression before subtitle block-builder/spine work and NLE clip-cache/trim
  geometry work. Connected-iPad policy/cache tests are `107/107 PASS`; 10,000
  hidden-path iterations produce subtitle builder calls `0` and NLE clip cache
  rebuild/hit `0/0`. Build/install proof is complete. Owner-visible block
  disappearance/return and real-finger drag feel remain OPEN because CoreDevice
  did not return the candidate runtime JSON/PNG. Evidence:
  `docs/validation_evidence/low_zoom_block_suppression_20260716.md`.

### SRT load + identity convention

- Parse the full SRT into a **sorted in-memory array once** — SRT file order == time order,
  so trust it and verify with an is-sorted check to **skip re-sort**. Data loading is cheap;
  do not lazy-load subtitle text — window only the **view** materialization (see the
  zoom-gated item). Hold the set compactly (SoA / `Int32` frames).
- Identity: keep **UUID as the in-memory stable id**. The SRT sequence number is
  **save-time ordering only** (it renumbers on every insert/delete/move) — not an identity.
  Fast access = sorted-array position + ID→index dict.

## Priority 2 — external/legal/account gates

### Open-source license release gate (P0 HOLD) — permissive codecs + Whisper notices

- HOLD public App Store release of `01.02.23 (255)`. TestFlight `VALID` proves
  package acceptance, not legal compliance. This is not legal advice; owner/legal
  sign-off remains required before public release.
- **Resolved structurally — SwiftVLC/libVLC/FFmpeg:** SwiftVLC and both libVLC
  decoder owners are deleted from the current app/test graph and package resolution.
  The final signed app/IPA contain VLC/FFmpeg bundle names and forbidden symbols `0`.
  Do not reintroduce an LGPL/GPL fallback or carry forward any VLC-era approval.
- **P0 — current codec runtime approval:** the pinned runtime is
  `dav1d 1.5.2 + libwebm 1.0.0.32 + libvpx 1.15.2 + Opus 1.5.2`, used only for
  decode/demux before Apple HEVC/AAC output. BSD notices plus AOM/WebM patent grants
  are bundled and visible in Help. Owner/legal must still approve the notice set,
  patent-grant disposition and product use; `software_codec_release_gate.json`
  intentionally remains fail-closed.
- **P0 — release evidence still OPEN:** owner approval of the new notice set,
  archive/IPA size acceptance, App Store review-risk acceptance and current iPad +
  iPhone AV1/VP8/VP9 behavior/thermal/peak-memory proof. The initial missing framework
  bundle versions were fixed; all four slices now carry version metadata and build
  `255` reached App Store Connect `VALID / INTERNAL_ONLY`.
- **P1 — Whisper notices:** re-verify and bundle the required WhisperKit MIT and
  `swift-transformers` Apache-2.0 NOTICE material, and resolve the exact converted
  Whisper model artifact license/provenance. OpenAI Whisper's MIT base license does
  not by itself establish the converted-weight artifact license.
- Synthetic VP8/VP9 fixtures live only in `TaptionTests/Resources`; shipped WebM test
  fixtures are `0`. Keep any future media fixture test-only or provide owned/clearly
  licensed provenance.
- `ios/Scripts/audit_software_codec_release_gate.py` verifies pinned source/binary
  hashes, bundled notices, absence of VLC/FFmpeg references, required framework
  version metadata and structured approval evidence. It is an evidence guard, not a
  substitute for counsel or current real-device proof.

### Background analysis GPU capability and completion gate

- `01.01.88 (220)` on iPadOS 26.5 registers and starts a unique
  `BGContinuedProcessingTaskRequest`; the request reports progress and receives
  real `background` / `active` scene transitions.
- AVFoundation cut decoding advanced only briefly after Home and then stopped
  until foreground reactivation. Detached orchestration did not change the
  result, so MainActor inheritance is rejected as the primary cause.
- Adding `com.apple.developer.background-tasks.continued-processing.gpu`
  correctly made signing fail because the current `com.taption.app`
  provisioning profile lacks Background GPU Access. The unshippable entitlement
  was removed.
- 2026-07-13 iCloud build `01.02.17 (249)` evidence narrowed the user-visible
  failure: continued-processing registration and start succeeded, but Auto
  Caption's Whisper mel model requested GPU after Home and Core ML returned
  `kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted`. This is
  independent of the clip-analysis detector result.
- Current source removes GPU from the shipping WhisperKit compute
  graph: mel, audio encoder and text decoder all use CPU + Neural Engine from
  model load onward. The policy cannot switch only after background entry
  because a Core ML window may already be executing. Focused policy/start-log
  tests `2/2 PASS`; generic iOS build PASS.
- 2026-07-14 iPhone iCloud evidence from `01.02.23 (255)` proves registration,
  submission and attachment succeeded, then progress stopped at `0.333` on
  `whisper_menu_model_prewarm_await_started`. No prepare/STT/VAD completion or
  expiration event followed; a new `app_launched` session appeared about ten
  minutes later. The source owner was the recognition path indefinitely waiting
  for a menu-created `.background`-priority prewarm task.
- Current source disables passive model prewarm on Phone, promotes retained Pad
  prewarm to `.utility`, and makes Phone recognition own direct preparation
  instead of awaiting a passive task. Continued progress now advances at real
  model-resolved, prepare-started, model-prepared, audio-prepared and STT-started
  milestones. iPhone 26.5 simulator focused tests `6/6 PASS`; version, generic
  and Release builds PASS. Evidence:
  `docs/validation_evidence/iphone_background_autocaption_prewarm_20260714.md`.
- Background GPU Access is now an optional future acceleration gate rather than
  a correctness dependency. Completion proof remains OPEN: install the new
  `01.02.32 (264)` or later build on the currently unavailable iPhone and re-run
  combined Auto Caption + Clip Analysis through Home, lock and app switching.
  Keep force-quit explicitly unsupported.

### iPhone low-end release-quality gate

- Public v1 device scope is iPad + iPhone, and the Release target already
  includes both families with shared algorithms/UX and separate layouts.
- Current iPhone 14 Pro functional proof is complete, but it does not substitute
  for a low-end supported iPhone memory, Recognition, playback, thermal and
  touch-target run.
- Keep this as a release-quality gate only; do not disable the existing iPhone
  target or fork its algorithm/project contract.

### Medium model artifact and lifecycle gate — technical gate closed

- Runtime download is enabled for the pinned `openai_whisper-medium` artifact.
  The 20-file bundle is `1,529,654,233` bytes with `sha256-directory-v1`
  checksum `63ada5372665eb271989af35fab8399503fb3487640f6c9aaf3e95b53ffe6aae`.
- Provenance is pinned in
  `docs/validation_evidence/external_model_provenance_candidates_20260712.json`:
  OpenAI's upstream Medium weights state MIT; the exact converted-artifact model
  card still has no explicit license field, so public Release enablement remains
  a separate owner/legal gate.
- Connected iPad `01.01.74 (206)` proof:
  `ios/Reports/BetaDeviceTest/medium-lifecycle-206-fixture-20260712T080615Z/`
  passes download, checksum, Core ML prepare and real recognition with 2
  generated subtitles; `medium-lifecycle-relaunch-206-20260712T080955Z/`
  restores Small/Medium/Large with zero redownloads.

### FCPXML external compatibility

- Owner deferred this validation on 2026-07-12; do not resume until requested.
- Final Cut Pro 12.3 stops at the Creator Studio subscription screen before an
  editing library can open; LumaFusion is not installed on the connected iPad.
- When resumed, verify clip count, in/out, order, cuts, editable titles and
  round-trip loss in both real external apps. XML well-formedness is not enough.

### HEVC subtitled-video export optimization

Research + code audit (2026-07-15): `docs/validation_evidence/hevc_export_optimization_research_20260715.md`
(deep-research 25/25 verified vs Apple sources, cross-referenced against both
export renderers). Two distinct renderers: `BurnedSubtitleVideoExportRenderer`
(owner-goal HEVC-via-AVAssetExportSession-preset + CIFilters burn-in, aligned)
and `SubtitleVideoExportRenderer` (separate transparent overlay: hevcWithAlpha/
h264, no bitrate/color control).

- **P1 thermal-aware export throttle** — `thermalState` absent from both export
  paths despite being the heaviest sustained encoder work (conflicts with the
  120Hz/thermal-first invariant). Observe `thermalStateDidChangeNotification`,
  throttle at `.serious`, hard-pause `.critical`; reuse `AdaptiveResourceGovernor`.
  KPD can draft device-free; Dex device-measures.
- **P1 HEVC settings control** — presets give no `AverageBitRate` (use it, NOT
  `Quality` which HEVC HW ignores), no forced `hvc1`, no color tag. Evaluate the
  burned path on `AVAssetWriter`+`AVAssetReader` for control (owner call on scope).
- **P2** color/HDR (Main10 + `colr`) and Metal-backed `CIContext` verification.
- Unverified by research (Dex device-confirm): hvc1/hev1 tagging, HDR/colr,
  CEA-608/708 muxing.

### App Store closeout

- Owner/account work: paid pricing, metadata, privacy, screenshots, review
  notes, support URL and future-version validation.
- Local App Store Text for `01.01.65 (197)` is generated as
  `docs/validation_evidence/app_store_text_submission_packet_20260712.json` and
  passes local text/copy/screenshot presence and `2732x2048` dimension gates.
- The last account probe is historical `01.00.64 (121)` and must not be reused;
  the current packet intentionally has no delivery UUID or verified account
  fields.

### WebRTC APM embedded RNNoise low-end performance and recognition-quality gate

- WebRTC APM v2.1 source, commit, device/simulator archive checksums, WebRTC
  BSD/PATENTS, Abseil Apache-2.0 and embedded RNNoise BSD provenance are
  recorded in `ios/ThirdParty/WebRTCAPM/` and bundled notices.
- The default-OFF VAD path is implemented and proven on the connected iPad.
- `RNNoiseSharedCacheDriftPolicy` is test-only policy code, not an existing
  standalone RNNoise product pipeline. The shipped APM binary contains its own
  upstream RNNoise RNN-VAD symbols; do not describe that as a separately
  reusable Taption RNNoise filter.
- Current proof covers APM-filtered VAD-window derivation, not Whisper WER or
  APM-filtered recognition PCM. Before expanding the processing scope, require
  same-content OFF/ON transcription A/B on noisy and clean media with measured
  WER/no-harm, selected-window, latency and failure-rate evidence.
- Before changing the default to ON, require a low-end supported iPad CPU,
  memory, thermal, battery and Recognition-latency comparison.

### TransNetV2 legal gate

- Complete training-dataset/weights commercial-use diligence before any CoreML
  conversion spike; the code license alone is insufficient.
- The pinned revision, source archive, weight hashes and paper-reported training
  sources are recorded in
  `docs/validation_evidence/external_model_provenance_candidates_20260712.json`.
- The provenance gate requires this candidate to remain blocked and absent from
  the app target until owner/legal acceptance is recorded.

## Release rules

- Each newly installed Taption app increments patch by `00.00.01` and build by
  one. Never reinstall the same app version/build as a new release.
- Tests/build/install/runtime/visual proof are different evidence stages.
- Do not close owner-touch, external-keyboard, account, legal or App Store
  gates with simulator or synthetic evidence.
- Merge and push only validated changes; keep unrelated dirty files and
  `아이패드 로그/` out of commits.
