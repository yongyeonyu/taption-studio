import importlib.util
import unittest
from pathlib import Path


MODULE_PATH = Path(__file__).resolve().with_name("check_shared_subtitle_policy_update.py")
SPEC = importlib.util.spec_from_file_location("policy_update", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class SharedSubtitlePolicyUpdateTests(unittest.TestCase):
    def manifest(self):
        return {
            "library_schema": "aiss_taption.subtitle_policy_library.v1",
            "library_version": "1.1.0",
            "policy_schema": "aiss_taption.subtitle_learning_policy.v1",
            "profile_id": "korean_lora_deep_v1",
            "source_sha256": "a" * 64,
            "learning_batch_ready": True,
            "parity_passed": True,
            "timing_priority": {
                "highest": "cut_exact",
                "forbid_gap_bridge_across_exact_cut": True,
                "preserve_exact_cut_after_packaging": True,
            },
        }

    def test_ready_newer_verified_library_triggers_alert(self):
        self.assertEqual(
            MODULE.update_decision("1.0.0", self.manifest()),
            (True, "update_available"),
        )

    def test_learning_batch_must_be_ready(self):
        manifest = self.manifest()
        manifest["learning_batch_ready"] = False
        self.assertEqual(
            MODULE.update_decision("1.0.0", manifest),
            (False, "learning_batch_not_ready"),
        )

    def test_exact_cut_priority_and_parity_fail_closed(self):
        manifest = self.manifest()
        manifest["timing_priority"]["highest"] = "vad"
        self.assertEqual(
            MODULE.update_decision("1.0.0", manifest),
            (False, "exact_cut_priority_missing"),
        )


if __name__ == "__main__":
    unittest.main()
