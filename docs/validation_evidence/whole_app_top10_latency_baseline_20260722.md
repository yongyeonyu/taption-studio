# Whole-app top-10 latency baseline — 2026-07-22

## Status

PROVISIONAL RANKING. This seeds the continuous optimization loop from retained
physical-device evidence. It is not a current-source PASS and must be replaced
by an exact-SHA rerun after the project-open/waveform candidate is accepted.

## Fixed optimization fixture

- Device class: connected iPad Pro 12.9-inch (6th generation), 120 Hz.
- Video: `taption-perf-30m.mp4`, HEVC/AAC, 1280x720, 60000/1001 fps,
  1800.021333 seconds, 1,865,556,934 bytes.
- Video SHA-256:
  `230239ebfb408d04ba1fae3edc15e64818448d9f606937b3742b2ff8ed350dae`.
- Subtitle: `taption-perf-30m.srt`, exactly 1,000 cues, 94,893 bytes.
- Subtitle SHA-256:
  `24e8386eaa6b9643cb17ff4f5d46378ac7393756e408bbb5d92100a59c30c82d`.
- Source evidence:
  `ios/Reports/BetaDeviceTest/release-01.03.73-405-interaction-performance-30m-1000-optimized-final/collected/optimized-beta-device-test.jsonl`.
- Retained run version/build: `01.03.73 (405)`. Current-source rerun pending.

## Provisional top 10

The ranking first separates large end-to-end waits, then orders interaction
cases by event-to-next-display-link input p95. A single root may appear in more
than one user-visible stage; optimization attribution must use exclusive
signposts before changing code.

| Rank | User-visible operation | p95 / elapsed | Longest stall | Other signal |
|---:|---|---:|---:|---|
| 1 | Waveform load to first render | 45,131.68 ms elapsed | 13,955.23 ms | CPU p95 99.4%; waveform did not settle |
| 2 | Project open to first interactive timeline | 45,131.68 ms observed gate | 13,955.23 ms | overlaps waveform root; launch was already active |
| 3 | Preview-playhead root-state fan-out proxy (02:00 ↔ 27:30; **not** AVPlayer seek completion) | 902.98 ms input-to-next-display-link p95 | 1,271.16 ms | 5 dropped frames; 4/8 probe timeouts; synchronous request p95 0.82 ms |
| 4 | Rapid play/pause/play toggling | 443.97 ms input p95 | 606.02 ms | 7 dropped frames |
| 5 | Scrub release commit | 377.66 ms input p95 | 290.81 ms | computation p95 6.21 ms |
| 6 | Global-canvas scrub | 368.85 ms input p95 | 561.80 ms | 30 dropped frames |
| 7 | Five-minute mixed editing macro | 315.93 ms input p95 | 495.56 ms | 2,043 drops; CPU p95 99.2%; RSS peak 275,169,280 B |
| 8 | Portrait waveform scrub drag | 306.75 ms input p95 | 528.27 ms | 31 dropped frames |
| 9 | Timeline navigation scrub drag | 300.31 ms input p95 | 357.99 ms | 30 dropped frames |
| 10 | Add a subtitle cue | 281.70 ms input p95 | 281.71 ms | computation p95 19.12 ms |

Near-cut candidates that can enter the top 10 after the rerun: undo after edit
(`263.04 ms` input p95, `32.29 ms` computation p95), delete cue (`245.99 ms`
input p95), enter edit mode (`245.55 ms` input p95), merge cues (`216.34 ms`
input p95), and tap cue to select (`209.85 ms` input p95).

## Rank-3 interpretation correction

The retained B3 case does **not** call `seek(toFrame:)`, `scrubSeek`, or wait for
an `AVPlayer` seek completion. It alternates `previewTimelinePosition()` between
120 s and 1,650 s, then the Tier-B probe measures the age of each pending input
when the next `CADisplayLink` fires. A 250 ms probe timeout leaves that input in
the pending array, so a later display-link tick can resolve several older inputs
together. The retained `902.98 ms` p95 is therefore render/main-thread backlog
age, not an exclusive codec or player-seek cost. The synchronous request work was
only `0.82 ms` p95.

Before changing player or codec code, split this case into independent metrics:

- request-handler wall time;
- request to first retained/leaf playhead display;
- actual AVPlayer seek request to completion;
- pending-input depth and timeout lower bound;
- root-state/body-evaluation fan-out.

The next bounded interaction optimization after the project-open/waveform gate
is the global-canvas-only selection fan-out: during an overview drag, defer
`selectedSubtitleID` and `selectedNLEClipID` publication together with the
existing deferred root `videoState` commit, then publish each at most once on
release. Waveform scrub and detailed navigation must retain their current live
selection semantics. Required connected-iPad A/B on the fixed 30-minute/1,000-
subtitle fixture: 36 intermediate inputs with zero root video/subtitle/NLE
selection publishes, one exact release commit, no Tier-B timeouts, warm input to
leaf display p95 no more than 16.67 ms, max no more than 33.33 ms, and at least a
50% body-evaluation reduction without D1/D2 regression beyond 10%.

## Current owner-project corroboration

The installed `01.03.88 (420)` Photos-backed owner project independently shows
the same dominant root: project restore 14 ms, Photos runtime attach 338 ms,
composition build 402 ms, actual player ready 21.715 s and waveform visible
51.607 s. Evidence:
`ios/Reports/Automation/owner-current-file-open-delay-20260722/20260722-012913-ipad-current-file-open-delay-latest.jsonl`.

The latest available iCloud diagnostics package independently retains the same
ordering on installed `01.03.85 (417)`: `waveform_loaded elapsed_ms=40,090`,
while the NLE multisource composition rebuild is `193 ms`. The `40.09 s`
waveform wait is therefore a real end-to-end dominant cost, not the composition
builder itself. Evidence:
`~/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260721-222116.txt.gz`
(`generated_at=2026-07-21T13:21:16.126Z`). Long `touch_down_elapsed_ms`
values in that package describe whole gesture duration; the separate first-
preview and move-to-visual fields remain the interaction-latency evidence.

## Next measurement gate

1. Verify both fixture hashes before staging.
2. Install/read back the exact accepted candidate SHA.
3. Run the same 35-case interaction plan plus cold/warm open, waveform, player
   readiness and project-switch cancellation.
4. Preserve raw JSONL, launch provenance, installed metadata, CPU/RSS/thermal,
   cache provenance and xcresult counts.
5. Replace this ranking with current evidence, then assign only rank 1 to the
   next bounded KPD optimization PR.
