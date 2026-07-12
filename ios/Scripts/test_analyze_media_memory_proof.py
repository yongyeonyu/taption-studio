#!/usr/bin/env python3

import unittest

from analyze_media_memory_proof import evaluate_av1, evaluate_hevc


class MediaMemoryProofTests(unittest.TestCase):
    def av1(self):
        return {
            "status": "ok",
            "memory_sample_count": 10,
            "memory_rss_start_bytes": 100,
            "memory_rss_peak_bytes": 500,
            "memory_rss_end_bytes": 300,
            "memory_available_min_bytes": 1_000,
            "memory_pressure_peak_stage": "warning",
            "codec_route_decode_backend": "av1_software_decode",
            "codec_route_encode_backend": "apple_videotoolbox",
            "codec_route_execution_kind": "mixed",
            "output_codec_fourcc": "hvc1",
            "player_ready": True,
            "new_temp_file_count_after_cancel": 0,
        }

    def test_av1_route_passes_with_observed_peak_and_explicit_route(self):
        self.assertTrue(evaluate_av1(self.av1())["passed"])

    def test_av1_rejects_peak_inferred_below_endpoint(self):
        record = self.av1()
        record["memory_rss_peak_bytes"] = 50
        self.assertFalse(evaluate_av1(record)["passed"])

    def test_av1_cancel_requires_zero_temp_files(self):
        record = self.av1()
        record["new_temp_file_count_after_cancel"] = 1
        self.assertFalse(evaluate_av1(record, cancellation=True)["passed"])

    def test_hevc_passes_with_samples_and_ready_player(self):
        completed = {
            "status": "ok",
            "player_ready": True,
            "item_status": "ready_to_play",
            "item_likely_to_keep_up": True,
            "anomaly_count": 0,
        }
        samples = [
            {"process_rss_bytes": 100, "pressure_stage": "normal"},
            {"process_rss_bytes": 300, "pressure_stage": "warning"},
            {"process_rss_bytes": 200, "pressure_stage": "warning"},
        ]
        result = evaluate_hevc(completed, samples)
        self.assertTrue(result["passed"])
        self.assertEqual(result["metrics"]["rss_peak_bytes"], 300)

    def test_hevc_rejects_missing_samples(self):
        completed = {
            "status": "ok",
            "player_ready": True,
            "item_status": "ready_to_play",
            "item_likely_to_keep_up": True,
            "anomaly_count": 0,
        }
        self.assertFalse(evaluate_hevc(completed, [])["passed"])


if __name__ == "__main__":
    unittest.main()
