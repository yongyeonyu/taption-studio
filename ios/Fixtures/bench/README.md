# Dense-subtitle benchmark fixture

Decision: **Q11 = A** — the fixture is produced by a script and the small text
artifact is committed; the media is pinned by a command instead of being stored.

`interaction_performance` requires **exactly 1,000 non-gap subtitles** over a
**180 s** timeline (`BetaDeviceTestRunner+InteractionPerformance.swift`,
`subtitleCountPassed`). Before this fixture existed, the run could not be
executed at all: the SRT was missing, so the assertion failed on
`subtitle_count = 3` (the synthetic fallback) instead of exercising the document.

## Committed artifacts

| Path | Size | Notes |
|---|---|---|
| `taption-bench-180s-1000.srt` | ~75 KB | 1,000 cues, spans 0 → 179.95 s |

Not committed: the 180 s media (~146 MB). It is regenerated on demand — see below.

## Regenerate

```bash
# SRT (deterministic; identical bytes every time)
python3 ios/Scripts/generate_bench_subtitle_fixture.py \
    --count 1000 --duration 180 \
    --output ios/Fixtures/bench/taption-bench-180s-1000.srt

# fail if the committed file drifted from the generator
python3 ios/Scripts/generate_bench_subtitle_fixture.py --check \
    ios/Fixtures/bench/taption-bench-180s-1000.srt
```

## Media

```bash
python3 ios/Scripts/generate_bench_subtitle_fixture.py --print-media-command
# then run the printed ffmpeg command, e.g.:
ffmpeg -y -f lavfi -i "testsrc2=size=1920x1080:rate=30:duration=180" \
       -f lavfi -i "sine=frequency=440:sample_rate=48000:duration=180" \
       -c:v libx264 -preset medium -crf 23 -pix_fmt yuv420p \
       -c:a aac -b:a 128k -shortest -movflags +faststart \
       /tmp/taption-bench-180s.mp4
```

1080p30 H.264 is deliberate: a smaller frame would make the app's decode cost
lower than a real project and flatter the frame budget.

### Observed on this machine (2026-10-24)

| Item | Value |
|---|---|
| media size | 146,933,874 B (140 MB) |
| media duration | 180.000000 s (`ffprobe format=duration`) |
| media streams | h264 1920x1080 30/1 + aac |
| media sha256 | `dd575f43697298fab05a7e2d962c0ab19114c377ec257ed6e0a9e3b81f21e361` |
| SRT sha256 | `381d64c5107af1181f3a3553bdb97dc77317052c163af9df0b994775633800da` |

The media checksum is a reference, not a contract: it depends on the local
ffmpeg build. The SRT checksum **is** a contract — `--check` enforces it.

## Run the measurement

```bash
cd ios
MEDIA_PATH=/tmp/taption-bench-180s.mp4 \
SUBTITLE_PATH="$PWD/Fixtures/bench/taption-bench-180s-1000.srt" \
TEST_PLAN=interaction_performance \
DURATION_SECONDS=180 \
Scripts/run_beta_device_test.sh
```

Passing `SUBTITLE_PATH` also turns on `STAGE_PAIRED_SUBTITLE` automatically
(`run_beta_device_test.sh`), and the staged copy is verified by readback
(`ui_test_host_stage_readback_verify`, Q10 = A) before the app is launched.

## Invariants (pinned by tests)

`python3 -m unittest ios/Scripts/test_generate_bench_subtitle_fixture.py`

- exactly 1,000 blank-line separated blocks — `SRTParser.parse` emits one
  segment per block and applies no minimum-duration filter, so the parsed
  non-gap count is 1,000;
- first cue starts at 0, last cue ends at 179.95 s (inside the media);
- strictly increasing, non-overlapping, no empty text;
- committed file is byte-identical to the generator output;
- stride 0.18 s for (1000, 180) — above the runner's 0.10 s floor
  ("fewer than ~3 frames at 30 fps");
- the existing 48- and 320-cue probes keep their 0.45 s dense clustering.

## Why 0.18 s and not 0.45 s

1,000 cues × 0.45 s would need 450 s of timeline. The runner's dense generator
compresses to `duration / count` when the clustering does not fit, and refuses
to go below 0.10 s. This fixture follows the same rule, so a
`DENSE_SUBTITLE_COUNT=1000 DURATION_SECONDS=180` run and this committed file
describe the identical document.
