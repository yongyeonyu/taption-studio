#!/usr/bin/env python3
"""Unit tests for build_console_lane_summary.py (KPD-219)."""

import json
import tempfile
import unittest
from pathlib import Path

import build_console_lane_summary as b


def _make_run(root: Path, name: str) -> Path:
    d = root / name
    d.mkdir()
    (d / "run.json").write_text("{}")
    return d


class FindRunDirsTests(unittest.TestCase):
    def test_only_dirs_with_run_json(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _make_run(root, "run-a")
            _make_run(root, "run-b")
            (root / "loose.txt").write_text("x")
            (root / "no-manifest").mkdir()
            dirs = b.find_run_dirs(root)
            self.assertEqual([d.name for d in dirs], ["run-a", "run-b"])

    def test_missing_reports_dir(self):
        self.assertEqual(b.find_run_dirs(Path("/nonexistent/xyz")), [])


class SummarizeTests(unittest.TestCase):
    def test_mixed_verdicts(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _make_run(root, "run-pass")
            _make_run(root, "run-fail")

            def fake_verify(run_dir: Path):
                return run_dir.name, run_dir.name.endswith("pass")

            summary = b.summarize(root, verifier=fake_verify)
            self.assertEqual(summary["lane"], "console-autorun")
            self.assertEqual(summary["counts"], {"passed": 1, "failed": 1, "skipped": 0, "unknown": 0})
            names = {e["name"]: e["outcome"] for e in summary["per_test"]}
            self.assertEqual(names, {"run-pass": "passed", "run-fail": "failed"})

    def test_verifier_exception_is_fail_closed(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            _make_run(root, "run-boom")

            def boom(run_dir: Path):
                raise RuntimeError("cannot verify")

            summary = b.summarize(root, verifier=boom)
            self.assertEqual(summary["counts"]["failed"], 1)
            self.assertEqual(summary["per_test"][0], {"name": "run-boom", "outcome": "failed"})

    def test_empty_store(self):
        with tempfile.TemporaryDirectory() as tmp:
            summary = b.summarize(Path(tmp), verifier=lambda d: (d.name, True))
            self.assertEqual(summary["per_test"], [])
            self.assertEqual(summary["counts"]["passed"], 0)

    def test_main_writes_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            reports = root / "TaptionTests"
            reports.mkdir()
            _make_run(reports, "run-a")
            out = root / "console-lane-summary.json"
            # patch the module default verifier for a deterministic write
            orig = b._default_verifier
            b._default_verifier = lambda d: (d.name, True)  # type: ignore
            try:
                rc = b.main(["--reports-dir", str(reports), "--out", str(out)])
            finally:
                b._default_verifier = orig  # type: ignore
            self.assertEqual(rc, 0)
            data = json.loads(out.read_text())
            self.assertEqual(data["lane"], "console-autorun")
            self.assertEqual(data["counts"]["passed"], 1)


if __name__ == "__main__":
    unittest.main()
