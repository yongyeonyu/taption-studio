# Export performance proof — 01.01.51 (183)

Date: 2026-07-12
Device: iPad Pro 12.9-inch (6th generation), iPadOS 26.5
Source: `taption-heydealer-first180s.mp4` (actual duration `60.010667s`,
`59.94005994fps`, `3597` frames; the legacy filename is misleading)

## Subtitle-only VFR

- Export PASS: `1.789s`, `2010.19fps`, 11,803 bytes.
- Duration PASS: `60.0100s`; source delta `0.0007s`, below one source frame
  (`0.0167s`).
- Sparse append PASS: `3597 -> 4` frames, collapse ratio `0.0011`.
- Exact cue boundary PASS: output PTS `0`, `2.001667`, `4.003333` matched SRT
  boundaries `0`, `2`, `4` with maximum error `3.333ms`.
- Throughput improved from the prior `180s / 5.8s = 31.03x` real time to
  `60.0107s / 1.789s = 33.54x`, approximately `8.1%` faster normalized.

## Burned subtitles

- Export PASS: `24.118s`, 95,956,878 bytes; Photos save `status=ok`.
- Duration/frame PASS: `60.0100s`, delta `0.0007s`, `3597` frames at
  `60000/1001`.
- Full ffmpeg decode completed without errors; AVFoundation reported
  `playable=true`, loaded duration/tracks successfully, and exposed two tracks.
- Cue visuals PASS: frame `1s` shows subtitle 1, `3s` shows subtitle 2, and
  `5s` has no subtitle. Text is upright and non-mirrored.
- Normalized elapsed per source second improved about `3.7%` versus the prior
  `75.133s / 180.05s` run. The renderer remains AVAssetExportSession-owned;
  no hand-written audio/video queue split is justified by this profile.

## External compatibility

- QuickTime Player opened both recovered files; `lsof` confirmed each process
  held the exact output file descriptor.
- AVFoundation marked both assets playable with loaded duration/tracks and no
  error. The burned file was also accepted by the iPad Photos library.
- An initial AppleScript document-query attempt timed out and is not counted as
  proof; the later direct QuickTime file-open/file-descriptor check is the
  accepted external-app evidence.

## Automation and evidence

- `ios/Scripts/analyze_export_output.py` now accepts `--srt` and fails closed
  when a cue start/end lacks an output PTS within the requested source-frame
  budget. Duration tolerance is now one source frame plus only 1ms rounding
  epsilon, rather than an extra 50ms.
- Analyzer unit tests: `11/11` PASS.
- Subtitle-only evidence:
  `ios/Reports/BetaDeviceTest/export-perf-183-subtitle/`.
- Burned evidence:
  `ios/Reports/BetaDeviceTest/export-perf-183-burned-r2/`.
- External-open evidence:
  `ios/Reports/BetaDeviceTest/export-perf-183-external-open.tsv` and
  `ios/Reports/BetaDeviceTest/export-perf-183-avfoundation-open.txt`.
