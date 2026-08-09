# TaptionCutAnalysisKit

Native Swift cut-boundary analysis shared by Taption and the macOS benchmark
lab. The package has no third-party dependencies.

Run the focused package proof:

```sh
swift test --package-path ios/Packages/TaptionCutAnalysisKit
```

Run all 21 levels from one reusable feature cache for fast accuracy tuning:

```sh
swift run --package-path ios/Packages/TaptionCutAnalysisKit TaptionCutLab tune \
  --video "/path/to/level-ladder.mp4" \
  --fixture-identity taption_cut_analysis_level_ladder_v1 \
  --repetitions 3 \
  --output "/path/to/results.json"
```

This shared-cache mode is exploratory and is not speed-seal evidence. The
canonical seal run uses a release executable, cold mode without `--level` and
exactly seven repetitions:

```sh
swift build -c release --package-path ios/Packages/TaptionCutAnalysisKit
ios/Packages/TaptionCutAnalysisKit/.build/release/TaptionCutLab cold \
  --video "/path/to/taption-cut-analysis-level-ladder-v1.mp4" \
  --fixture-identity taption_cut_analysis_level_ladder_v1 \
  --package-root ios/Packages/TaptionCutAnalysisKit \
  --repetitions 7 \
  --output "/path/to/results.json"
python3 ios/Scripts/evaluate_cut_analysis_level_ladder.py \
  "/path/to/taption-cut-analysis-level-ladder-v1.ground-truth.json" \
  "/path/to/results.json" \
  --output-dir "/path/to/report"
```

Measure a real cold level, including its level-specific decode/feature plan:

```sh
swift run --package-path ios/Packages/TaptionCutAnalysisKit TaptionCutLab cold \
  --video "/path/to/level-ladder.mp4" --level 0 --repetitions 3
```

The output schema is `taption_cut_analysis_results_v1`. Each run includes the
level, repetition, detected frames and boundary evidence plus decode, feature,
candidate, refinement, verification, total time and peak RSS. It also records
decoded, candidate, verified and rejected counts. The source path, source and
executable SHA-256, package-source SHA-256, profile SHA-256, run order and
fixture identity make the benchmark input auditable.
