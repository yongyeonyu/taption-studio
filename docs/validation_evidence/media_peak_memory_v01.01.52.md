# Media peak-memory evidence — v01.01.52

- Date: 2026-07-12
- Device: iPad Pro 12.9-inch (6th generation)
- Device identifier: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- Installed app: `01.01.52 (184)`
- Fixture: generated 4K 3840x2160, 30fps, 10s AV1 (`av01`), 300 frames
- Route: software AV1 decode -> Apple VideoToolbox HEVC encode
- Analyzer: `ios/Scripts/analyze_media_memory_proof.py`
- Analyzer unit tests: `5/5` PASS
- Five-run analyzer result: PASS

## AV1 -> HEVC

| Run | Result | Elapsed | Samples | RSS start | RSS peak | RSS end | Pressure peak | Thermal end |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- | --- |
| cold | PASS | 13.104s | 26 | 118.9MB | 507.0MB | 320.2MB | warning | nominal |
| warm | PASS | 13.087s | 25 | 118.7MB | 509.3MB | 320.5MB | critical | nominal |
| cancel | PASS | 3.201s | 10 | 116.2MB | 476.9MB | 268.2MB | critical | nominal |

- Both completed runs produced `hvc1`, 10.0s, 300-frame outputs and loaded the
  player.
- The cancel run stopped at progress `0.0392` and left `0` new temp files.
- `critical` is retained honestly: it was driven by device-wide available
  memory falling below the policy boundary, not by a jetsam or thermal failure.

## Large HEVC open/playback

| Run | Result | Samples | RSS peak | Pressure stages | Player |
| --- | --- | ---: | ---: | --- | --- |
| cold | PASS | 56 | 400.6MB | warning | ready/keep-up |
| warm | PASS | 62 | 400.6MB | warning | ready/keep-up |

- Both runs used the 44MB 4K HEVC output and completed with two valid paired
  subtitles and anomaly count `0`.
- An earlier cold attempt used the default synthetic subtitle generator, which
  created overlapping rows for the 10-second fixture. That run is excluded as
  a fixture failure; it is not counted as a media-open product failure.

## Artifacts

- `ios/Reports/BetaDeviceTest/perf-memory-av1-4k-cold-184/`
- `ios/Reports/BetaDeviceTest/perf-memory-av1-4k-warm-184/`
- `ios/Reports/BetaDeviceTest/perf-memory-av1-4k-cancel-184/`
- `ios/Reports/BetaDeviceTest/perf-memory-hevc-4k-cold-r2-184/`
- `ios/Reports/BetaDeviceTest/perf-memory-hevc-4k-warm-184/`
- `ios/Reports/BetaDeviceTest/perf-memory-184-analysis.json`
