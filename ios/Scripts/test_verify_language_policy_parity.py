from __future__ import annotations

import importlib.util
from pathlib import Path
import unittest


SCRIPT_PATH = Path(__file__).with_name("verify_language_policy_parity.py")
SPEC = importlib.util.spec_from_file_location("verify_language_policy_parity", SCRIPT_PATH)
assert SPEC is not None and SPEC.loader is not None
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class LanguagePolicyParityTests(unittest.TestCase):
    def test_vendored_bundle_and_symbol_contract(self) -> None:
        root = Path(__file__).resolve().parents[1] / "Packages" / "TaptionSubtitlePolicy" / "PolicyArtifacts"
        result = MODULE.verify(root)

        self.assertEqual(result["status"], "PASS")
        self.assertEqual(result["policy_version"], "01.01.00")
        self.assertEqual(
            result["bundle_sha256"],
            "a3c30b3adaacaff2d8e51d2a4b4a92c3b1182e0ecbfe4af32f5df2e9ed4dbd48",
        )
        self.assertEqual(result["korean_profile"], "kor_lora+kor_dl")
        self.assertEqual(result["generic_profile"], "generic_policy")

    def test_terminal_period_keeps_internal_periods_and_ellipsis(self) -> None:
        self.assertEqual(
            MODULE.strip_sentence_final_ascii_periods("1.2.3.\nmail@example.com.\n말줄임...\n전각。"),
            "1.2.3\nmail@example.com\n말줄임...\n전각。",
        )


if __name__ == "__main__":
    unittest.main()
