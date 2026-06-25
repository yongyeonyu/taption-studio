#!/usr/bin/env python3
import json
import subprocess
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("compare_phase8_metrics.py")


class ComparePhase8MetricsTests(unittest.TestCase):
    def write_metric(self, directory: Path, name: str, **overrides: object) -> Path:
        payload = {
            "test_name": "timeline_playback_60s",
            "backend": "metal",
            "sample_count": 30,
            "cpu_p95": 58.7,
            "rss_p95": 498_368_512,
            "frame_drop_count": 0,
            "frame_drop_p95_ms": 0,
            "max_elapsed_ms": 58_626,
        }
        payload.update(overrides)
        path = directory / name
        path.write_text(json.dumps(payload), encoding="utf-8")
        return path

    def run_compare(
        self,
        baseline: Path,
        candidate: Path,
        *extra_args: str,
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(SCRIPT), str(baseline), str(candidate), *extra_args],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_passes_when_candidate_is_equal_or_better(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(root, "baseline.json")
            candidate = self.write_metric(
                root,
                "candidate.json",
                cpu_p95=57.0,
                rss_p95=497_000_000,
            )

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("status=pass", result.stdout)

    def test_fails_cpu_regression(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(root, "baseline.json")
            candidate = self.write_metric(root, "candidate.json", cpu_p95=62.8)

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL cpu_p95", result.stdout)

    def test_fails_frame_drop_regression(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(root, "baseline.json")
            candidate = self.write_metric(
                root,
                "candidate.json",
                frame_drop_count=1,
                frame_drop_p95_ms=12.5,
            )

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL frame_drop_count", result.stdout)
        self.assertIn("FAIL frame_drop_p95_ms", result.stdout)

    def test_fails_rss_regression(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(root, "baseline.json")
            candidate = self.write_metric(root, "candidate.json", rss_p95=500_000_000)

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL rss_p95", result.stdout)

    def test_fails_sample_count_shortfall(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(root, "baseline.json", sample_count=30)
            candidate = self.write_metric(root, "candidate.json", sample_count=28)

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL sample_count_shortfall", result.stdout)

    def test_fails_optional_trace_counter_regression_when_present(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(
                root,
                "baseline.json",
                metal_command_buffer_commit_count_max=120,
            )
            candidate = self.write_metric(
                root,
                "candidate.json",
                metal_command_buffer_commit_count_max=135,
            )

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL metal_command_buffer_commit_count_max", result.stdout)

    def test_allows_small_counter_jitter_at_metric_window_boundary(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(
                root,
                "baseline.json",
                timeline_render_packet_sample_count=59,
                timeline_packet_invalidation_trace_count=58,
                timeline_render_cadence_trace_count=59,
                timeline_metal_frame_trace_count=1_813,
                metal_command_buffer_commit_count_max=1_751,
                metal_static_geometry_rebuild_count_max=1_751,
            )
            candidate = self.write_metric(
                root,
                "candidate.json",
                timeline_render_packet_sample_count=60,
                timeline_packet_invalidation_trace_count=59,
                timeline_render_cadence_trace_count=60,
                timeline_metal_frame_trace_count=1_818,
                metal_command_buffer_commit_count_max=1_756,
                metal_static_geometry_rebuild_count_max=1_755,
            )

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("PASS timeline_metal_frame_trace_count", result.stdout)
        self.assertIn("tolerance=10.000", result.stdout)
        self.assertIn("WARN tolerated_regression timeline_metal_frame_trace_count", result.stdout)
        self.assertIn("WARN tolerated_regression metal_command_buffer_commit_count_max", result.stdout)

    def test_fails_subtitle_surface_counter_regression_when_present(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(
                root,
                "baseline.json",
                subtitle_surface_static_geometry_rebuild_count_max=5,
            )
            candidate = self.write_metric(
                root,
                "candidate.json",
                subtitle_surface_static_geometry_rebuild_count_max=8,
            )

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 1)
        self.assertIn(
            "FAIL subtitle_surface_static_geometry_rebuild_count_max",
            result.stdout,
        )

    def test_skips_optional_trace_counter_when_missing_from_older_files(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(root, "baseline.json")
            candidate = self.write_metric(
                root,
                "candidate.json",
                metal_command_buffer_commit_count_max=135,
            )

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertNotIn("metal_command_buffer_commit_count_max", result.stdout)

    def test_fails_drawable_skip_shortfall_when_present(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(
                root,
                "baseline.json",
                metal_drawable_skip_count_max=3,
            )
            candidate = self.write_metric(
                root,
                "candidate.json",
                metal_drawable_skip_count_max=1,
            )

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL metal_drawable_skip_count_max_shortfall", result.stdout)

    def test_passes_drawable_skip_increase_when_present(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(
                root,
                "baseline.json",
                metal_drawable_skip_count_max=3,
            )
            candidate = self.write_metric(
                root,
                "candidate.json",
                metal_drawable_skip_count_max=5,
            )

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("PASS metal_drawable_skip_count_max_shortfall", result.stdout)

    def test_missing_required_metric_is_input_error(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            baseline = self.write_metric(root, "baseline.json")
            candidate = self.write_metric(root, "candidate.json")
            payload = json.loads(candidate.read_text(encoding="utf-8"))
            del payload["rss_p95"]
            candidate.write_text(json.dumps(payload), encoding="utf-8")

            result = self.run_compare(baseline, candidate)

        self.assertEqual(result.returncode, 2)
        self.assertIn("missing numeric metric: rss_p95", result.stderr)


if __name__ == "__main__":
    unittest.main()
