import importlib.util
import json
import unittest
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
MODULE_PATH = SCRIPT_DIR / "generate_shared_subtitle_policy_snapshot.py"
SPEC = importlib.util.spec_from_file_location("shared_policy_snapshot", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class SharedSubtitlePolicySnapshotTests(unittest.TestCase):
    def setUp(self):
        root = SCRIPT_DIR.parent
        self.profile_path = root / "TaptionTests/Fixtures/SharedSubtitlePolicy/korean_lora_deep_v1.json"
        self.fixture_path = root / "TaptionTests/Fixtures/SharedSubtitlePolicy/gap_bridge_cases.json"
        self.packaging_fixture_path = root / "TaptionTests/Fixtures/SharedSubtitlePolicy/packaging_cases.json"
        self.snapshot_path = root / "Packages/TaptionSubtitlePolicy/Sources/TaptionSubtitlePolicy/SubtitleLearningPolicyLibrary.swift"
        if not self.profile_path.is_file():
            self.skipTest(
                "local korean_lora_deep_v1 profile is unavailable; "
                "shared snapshot verification requires that private fixture"
            )

    def test_profile_snapshot_values_and_hash_match(self):
        policy, source_hash = MODULE.load_policy(self.profile_path)
        failures = MODULE.verify_snapshot(
            self.snapshot_path,
            MODULE.snapshot_values(policy, source_hash),
        )

        self.assertEqual(source_hash, "c32ba64257a9dc46c8b46e49c7a4843084872f533aa970eb809dd4e62eb68897")
        self.assertEqual(failures, [])

    def test_python_reference_matches_all_shared_gap_bridge_fixtures(self):
        policy, _ = MODULE.load_policy(self.profile_path)
        fixture = json.loads(self.fixture_path.read_text(encoding="utf-8"))

        for case in fixture["cases"]:
            with self.subTest(case=case["id"]):
                self.assertEqual(
                    MODULE.bridge_fixture_case(case, policy),
                    [float(value) for value in case["expected_ends"]],
                )

    def test_python_reference_matches_line_break_split_and_merge_fixtures(self):
        policy, _ = MODULE.load_policy(self.profile_path)
        fixture = json.loads(self.packaging_fixture_path.read_text(encoding="utf-8"))

        for case in fixture["cases"]:
            with self.subTest(case=case["id"]):
                self.assertEqual(
                    MODULE.packaging_fixture_case(case, policy),
                    [str(value) for value in case["expected_texts"]],
                )


if __name__ == "__main__":
    unittest.main()
