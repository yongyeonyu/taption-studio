#!/usr/bin/env python3
from __future__ import annotations

from pathlib import Path
import re
import subprocess
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/run_nle_text_visible_playback_probe.sh"


def current_project_version() -> tuple[str, str]:
    text = (REPO_ROOT / "ios/taption.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    version = re.search(r"\bMARKETING_VERSION = ([^;]+);", text)
    build = re.search(r"\bCURRENT_PROJECT_VERSION = ([^;]+);", text)
    assert version is not None
    assert build is not None
    return version.group(1).strip(), build.group(1).strip()


class NLETextVisiblePlaybackProbeTests(unittest.TestCase):
    def test_script_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_dry_run_contains_text_visible_c117_gate_without_c114_gate(self) -> None:
        result = subprocess.run(
            [
                "env",
                "DRY_RUN=1",
                "DEVICE_ID=test-ipad",
                "RUN_ID=c105b-text-visible-dry-run",
                str(SCRIPT),
            ],
            cwd=REPO_ROOT,
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE=100", result.stdout)
        expected_version, expected_build = current_project_version()
        self.assertIn(f"--expected-version {expected_version}", result.stdout)
        self.assertIn(f"--expected-build {expected_build}", result.stdout)
        self.assertIn("--min-c105-text-measurement-static-block-count 1", result.stdout)
        self.assertIn("--min-c105-text-measurement-line-count 1", result.stdout)
        self.assertIn("--min-c105-text-measurement-character-count 1", result.stdout)
        self.assertIn("--max-playback-cache-rebuild-events 3", result.stdout)
        self.assertIn("--max-cpu-p95 80", result.stdout)
        self.assertIn("--require-c115-text-measurement-cache-evidence", result.stdout)
        self.assertIn("--max-visible-subtitle-render-node-count 72", result.stdout)
        self.assertIn("--min-subtitle-render-node-skipped-count 48", result.stdout)
        self.assertIn("--min-c115-text-measurement-cache-hit-count 1", result.stdout)
        self.assertIn(
            "--min-c115-playback-text-measurement-cache-hit-count 1",
            result.stdout,
        )
        self.assertIn("--require-c116-retained-static-text-layer-evidence", result.stdout)
        self.assertIn("--max-c116-swiftui-static-text-body-count 0", result.stdout)
        self.assertIn(
            "--min-c116-playback-static-text-raster-layer-cache-hit-count 1",
            result.stdout,
        )
        self.assertIn(
            "--max-c116-playback-static-text-raster-layer-cache-miss-count 0",
            result.stdout,
        )
        self.assertIn(
            "--max-c116-playback-static-text-raster-layer-rebuild-count 0",
            result.stdout,
        )
        self.assertIn(
            "--max-c116-playback-static-text-raster-layer-fallback-render-count 0",
            result.stdout,
        )
        self.assertIn(
            "--max-c116-playback-static-text-raster-layer-stability-key-changes 8",
            result.stdout,
        )
        self.assertIn(
            "--require-c117-boundary-position-publish-reducer-evidence",
            result.stdout,
        )
        self.assertIn(
            "--min-c117-boundary-position-publish-suppressed-count 1",
            result.stdout,
        )
        self.assertIn(
            "--max-c117-boundary-position-publish-sent-count 0",
            result.stdout,
        )
        self.assertIn("--require-c117-render-clock-surface-evidence", result.stdout)
        self.assertIn("--require-c117-compositor-attribution-evidence", result.stdout)
        self.assertIn(
            "--require-c118-high-zoom-render-clock-budget-evidence",
            result.stdout,
        )
        self.assertIn("--min-c118-high-zoom-scale 50", result.stdout)
        self.assertIn("--max-c118-render-clock-publish-rate-hz 45", result.stdout)
        self.assertIn("--require-c119-static-text-surface-cache-evidence", result.stdout)
        self.assertIn("--max-c119-static-text-composited-draw-count 24", result.stdout)
        self.assertIn("--min-c119-static-text-tile-draw-reduction-count 20", result.stdout)
        self.assertIn("--min-c119-static-text-tile-draw-reduction-ratio 0.5", result.stdout)
        self.assertIn("--max-c119-playback-static-text-surface-cache-miss-count 0", result.stdout)
        self.assertIn("--max-c119-playback-static-text-surface-cache-rebuild-count 0", result.stdout)
        self.assertIn(
            "--max-c119-playback-static-text-surface-cache-fallback-render-count 0",
            result.stdout,
        )
        self.assertIn("--max-c119-static-text-surface-stability-key-changes 8", result.stdout)
        self.assertIn("--require-c120-viewport-overdraw-evidence", result.stdout)
        self.assertIn("--min-c120-content-to-viewport-width-ratio 20", result.stdout)
        self.assertIn("--min-c120-full-width-layer-draw-area-ratio 60", result.stdout)
        self.assertIn("--require-c121-viewport-layer-clipping-evidence", result.stdout)
        self.assertIn("--min-c121-layer-width-reduction-ratio 0.9", result.stdout)
        self.assertIn("--min-c121-full-width-draw-area-reduction-ratio 0.9", result.stdout)
        self.assertIn("--max-c121-full-width-timeline-layer-count-after 0", result.stdout)
        self.assertIn("--max-c121-viewport-layer-draw-area-ratio 8", result.stdout)
        self.assertIn("--min-c121-visible-content-coverage-ratio 0.99", result.stdout)
        self.assertIn(
            "--min-c121-viewport-layer-clipping-active-record-ratio 0.8",
            result.stdout,
        )
        self.assertIn(
            "--require-c122-static-canvas-paint-cache-attribution-evidence",
            result.stdout,
        )
        self.assertIn(
            "--min-c122-playback-static-canvas-source-fill-primitive-count 60",
            result.stdout,
        )
        self.assertIn(
            "--max-c122-playback-static-canvas-painted-fill-primitive-count 24",
            result.stdout,
        )
        self.assertIn(
            "--min-c122-static-canvas-fill-paint-reduction-count 60",
            result.stdout,
        )
        self.assertIn(
            "--min-c122-static-canvas-fill-paint-reduction-ratio 0.75",
            result.stdout,
        )
        self.assertIn(
            "--min-c122-playback-static-canvas-cache-hit-count 1",
            result.stdout,
        )
        self.assertIn(
            "--max-c122-playback-static-canvas-cache-miss-count 0",
            result.stdout,
        )
        self.assertIn(
            "--max-c122-playback-static-canvas-cache-rebuild-count 0",
            result.stdout,
        )
        self.assertIn(
            "--max-c122-playback-static-canvas-cache-fallback-render-count 0",
            result.stdout,
        )
        self.assertIn(
            "--max-c122-static-canvas-cache-stability-key-changes 3",
            result.stdout,
        )
        self.assertIn(
            "--min-c122-static-canvas-paint-cache-active-record-ratio 0.8",
            result.stdout,
        )
        self.assertIn(
            "--require-c123-viewport-static-canvas-surface-pruning-evidence",
            result.stdout,
        )
        self.assertIn(
            "--min-c123-playback-static-canvas-resolved-surface-count 16",
            result.stdout,
        )
        self.assertIn(
            "--min-c123-playback-static-canvas-drawn-surface-count 1",
            result.stdout,
        )
        self.assertIn(
            "--max-c123-playback-static-canvas-drawn-surface-count 4",
            result.stdout,
        )
        self.assertIn(
            "--min-c123-static-canvas-pruned-surface-count 14",
            result.stdout,
        )
        self.assertIn(
            "--min-c123-static-canvas-surface-pruned-ratio 0.75",
            result.stdout,
        )
        self.assertIn(
            "--min-c123-viewport-static-canvas-surface-pruning-active-record-ratio 0.5",
            result.stdout,
        )
        self.assertIn(
            "--require-c124-viewport-static-text-surface-pruning-evidence",
            result.stdout,
        )
        self.assertIn(
            "--min-c124-playback-static-text-resolved-surface-count 2",
            result.stdout,
        )
        self.assertIn(
            "--min-c124-playback-static-text-drawn-surface-count 1",
            result.stdout,
        )
        self.assertIn(
            "--max-c124-playback-static-text-drawn-surface-count 2",
            result.stdout,
        )
        self.assertIn(
            "--min-c124-static-text-pruned-surface-count 1",
            result.stdout,
        )
        self.assertIn(
            "--min-c124-static-text-surface-pruned-ratio 0.25",
            result.stdout,
        )
        self.assertIn(
            "--min-c124-viewport-static-text-surface-pruning-active-record-ratio 0.5",
            result.stdout,
        )
        self.assertIn(
            "--require-c125-viewport-static-text-source-pruning-evidence",
            result.stdout,
        )
        self.assertIn(
            "--min-c125-playback-static-text-baseline-source-block-count 20",
            result.stdout,
        )
        self.assertIn(
            "--max-c125-playback-static-text-prepared-source-block-count 24",
            result.stdout,
        )
        self.assertIn(
            "--min-c125-static-text-source-block-skipped-count 10",
            result.stdout,
        )
        self.assertIn(
            "--min-c125-static-text-source-block-skipped-ratio 0.3",
            result.stdout,
        )
        self.assertIn(
            "--min-c125-viewport-static-text-source-pruning-active-record-ratio 0.8",
            result.stdout,
        )
        self.assertIn(
            "--require-c132-retained-visible-window-layout-cache-evidence",
            result.stdout,
        )
        self.assertIn(
            "--min-c132-retained-visible-window-layout-cache-active-record-ratio 0.8",
            result.stdout,
        )
        self.assertIn(
            "--min-c132-playback-retained-visible-window-layout-cache-lookup-count 1",
            result.stdout,
        )
        self.assertIn(
            "--min-c132-playback-retained-visible-window-layout-cache-hit-count 1",
            result.stdout,
        )
        self.assertIn(
            "--min-c132-playback-retained-visible-window-layout-cache-block-count 1",
            result.stdout,
        )
        self.assertIn(
            "--min-c132-playback-retained-visible-window-layout-cache-frame-span 1",
            result.stdout,
        )
        self.assertIn("--require-c106-overlay-ownership-evidence", result.stdout)
        self.assertNotIn(
            "--require-c114-dense-subtitle-track-primitive-reducer-evidence",
            result.stdout,
        )


if __name__ == "__main__":
    unittest.main()
