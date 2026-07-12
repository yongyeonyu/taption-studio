import json
import subprocess
import tempfile
import unittest
from pathlib import Path

import shard_xcui_test_filters as subject


class ShardXCUITestFiltersTests(unittest.TestCase):
    def test_longest_processing_time_balances_retained_durations(self) -> None:
        entries = [("A", 9.0), ("B", 6.0), ("C", 4.0), ("D", 3.0)]
        self.assertEqual(subject.balanced_shards(entries, 2), [["A", "D"], ["B", "C"]])

    def test_manifest_rejects_duplicate_identifiers(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            path = Path(temporary_directory) / "timings.json"
            path.write_text(
                json.dumps(
                    {
                        "tests": [
                            {"identifier": "A", "duration_seconds": 1},
                            {"identifier": "A", "duration_seconds": 2},
                        ]
                    }
                ),
                encoding="utf-8",
            )
            with self.assertRaisesRegex(ValueError, "duplicate test identifier"):
                subject.load_entries(path)

    def test_cli_prints_only_requested_shard(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            path = Path(temporary_directory) / "timings.json"
            path.write_text(
                json.dumps(
                    {
                        "tests": [
                            {"identifier": "Suite/slow", "duration_seconds": 10},
                            {"identifier": "Suite/fast", "duration_seconds": 1},
                        ]
                    }
                ),
                encoding="utf-8",
            )
            result = subprocess.run(
                [
                    "python3",
                    str(Path(__file__).with_name("shard_xcui_test_filters.py")),
                    "--manifest",
                    str(path),
                    "--shard-count",
                    "2",
                    "--shard-index",
                    "1",
                ],
                check=True,
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.stdout.strip(), "Suite/fast")


if __name__ == "__main__":
    unittest.main()
