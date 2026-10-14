import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from analyze_editing_latency_matrix import CASE_IDS, build_summary, load_case_records, ordered_rows


class AnalyzeEditingLatencyMatrixTests(unittest.TestCase):
    def test_full_catalog_is_ordered_and_summarized(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "proof.jsonl"
            events = []
            for offset, case_id in enumerate(reversed(CASE_IDS)):
                events.append({
                    "event": "editing_latency_case",
                    "case_id": case_id,
                    "verdict": "OPEN" if case_id == "E8" else "PASS",
                    "felt_lag_signal_tier_a_pass_tier_b_drop": case_id == "D1",
                    "d1_full_rebuild_count": 1 if case_id == "E8" else 0,
                    "tier_c_rss_start_bytes": 1_048_576,
                    "tier_c_rss_end_bytes": 2_097_152 + offset,
                })
            path.write_text("\n".join(json.dumps(event) for event in events), encoding="utf-8")

            records = load_case_records(path)
            summary = build_summary(records)
            rows = list(ordered_rows(records))

            self.assertEqual([row["case_id"] for row in rows], list(CASE_IDS))
            self.assertEqual(summary["recorded_case_count"], 39)
            self.assertEqual(summary["open_case_count"], 1)
            self.assertEqual(summary["felt_lag_signal_case_count"], 1)
            self.assertEqual(summary["d1_rebuild_case_ids"], ["E8"])

    def test_duplicate_case_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "proof.jsonl"
            event = {"event": "editing_latency_case", "case_id": "A1"}
            path.write_text(f"{json.dumps(event)}\n{json.dumps(event)}\n", encoding="utf-8")

            with self.assertRaisesRegex(ValueError, "duplicate"):
                load_case_records(path)


if __name__ == "__main__":
    unittest.main()
