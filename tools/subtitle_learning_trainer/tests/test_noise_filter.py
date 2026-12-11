from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

import copy
import hashlib

from tools.subtitle_learning_trainer import noise_filter
from tools.subtitle_learning_trainer.jobs import _dataset_identity
from tools.subtitle_learning_trainer.pipeline import TrainerError, prepare_dataset


FIXTURE_DIRECTORY = (
    Path(__file__).resolve().parents[3]
    / "ios/Packages/TaptionSubtitleLearningKit/Tests/TaptionSubtitleLearningKitTests/Fixtures"
)
FIXTURE = FIXTURE_DIRECTORY / "noise_filter_parity_v1.json"
MANIFEST_FIXTURE = FIXTURE_DIRECTORY / "dataset_v2_parity_v1.json"


def _resealed(manifest: dict) -> dict:
    """The manifest with its digest recomputed, as a careless writer would."""
    canonical = copy.deepcopy({k: v for k, v in manifest.items() if k != "manifestDigest"})

    def fixed(value: float) -> str:
        return "%.6f" % value

    canonical["mediaFPS"] = fixed(canonical["mediaFPS"])
    for example in canonical["examples"]:
        example["editRatio"] = fixed(example["editRatio"])
        for key in ("avgLogprob", "editSessionSeconds"):
            if key in example:
                example[key] = fixed(example[key])
        for word in example["rawWords"]:
            for key in ("start", "end", "prob"):
                if key in word:
                    word[key] = fixed(word[key])
    digest = hashlib.sha256(
        json.dumps(canonical, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")
    ).hexdigest()
    return {**manifest, "manifestDigest": digest}


def _fixture() -> dict:
    return json.loads(FIXTURE.read_text(encoding="utf-8"))


class NoiseFilterTests(unittest.TestCase):
    def test_shared_swift_python_verdict_fixture(self) -> None:
        fixture = _fixture()
        language = fixture["language"]
        rows = fixture["rows"]
        counts = noise_filter.numeric_symbol_key_counts(
            language, ((row["rawText"], row["targetText"]) for row in rows)
        )
        seen: set[str] = set()
        for row in rows:
            verdict = noise_filter.hard_exclusion(
                row,
                language=language,
                raw_text=row["rawText"],
                target_text=row["targetText"],
                seen_pair_ids=seen,
                numeric_key_counts=counts,
            )
            self.assertEqual(verdict, row["expected"], row["name"])
        expected_reasons = {row["expected"] for row in rows}
        for reason in (
            "reverted", "no_edit", "rewrite", "mixed_session", "low_confidence",
            "language_mismatch", "duplicate_pair", "weak_ground_truth",
            "numeric_symbol_one_off", None,
        ):
            self.assertIn(reason, expected_reasons)

    def test_spacing_only_correction_is_not_a_digits_or_symbols_change(self) -> None:
        self.assertIsNone(noise_filter.numeric_symbol_key("ko", "안녕 하세요", "안녕하세요"))
        self.assertIsNone(noise_filter.numeric_symbol_key("ko", "값은 2,500원", "값은 2,500 원"))
        self.assertEqual(
            noise_filter.numeric_symbol_key("ko", "값은 2,500원", "값은 2500원"), ("ko", "2,500", "2500")
        )

    def test_shared_edit_distance_fixture(self) -> None:
        for case in _fixture()["metric_cases"]:
            distance, ratio = noise_filter.edit_metrics(case["raw"], case["target"])
            self.assertEqual(distance, case["distance"], case)
            longest = max(
                len(noise_filter.normalized_text(case["raw"])),
                len(noise_filter.normalized_text(case["target"])),
            )
            self.assertEqual(ratio, 0.0 if longest == 0 else distance / longest)

    def test_unknown_language_is_never_judged_by_script(self) -> None:
        self.assertFalse(noise_filter.language_mismatch("vi", "Hello world today"))
        self.assertTrue(noise_filter.language_mismatch("en-US", "안녕하세요 반갑습니다"))
        self.assertFalse(noise_filter.language_mismatch("ko", "12 34"))

    def _rows(self) -> list[dict]:
        rows = []
        pairs = [
            ("오늘 날시가 참 좋네요", "오늘 날씨가 참 좋네요", {}),
            ("내일 다시 만나요", "내일 다시 만납시다", {}),
            ("오늘 회의", "내일은 전부 쉽니다", {}),
            ("가격은 1,000원입니다", "가격은 1000원입니다", {}),
        ]
        for source_index, source_id in enumerate(("video-a", "video-b", "video-c")):
            for cue_index, (raw, target, extra) in enumerate(pairs):
                rows.append(
                    {
                        "schema": noise_filter.DATASET_SCHEMA_V2,
                        "pairID": f"00000000-0000-4000-8000-0000000{source_index}{cue_index:04d}",
                        "source_id": source_id,
                        "language": "ko",
                        "raw_text": raw if cue_index != 3 or source_index == 0 else "값은 2,500원",
                        "target_text": target if cue_index != 3 or source_index == 0 else "값은 2,500 원",
                        "start": cue_index * 2.0,
                        "end": cue_index * 2.0 + 2.0,
                        "editCount": 1,
                        "undoCount": 0,
                        "reverted": False,
                        "reviewState": "reviewed",
                        **extra,
                    }
                )
        return rows

    def _prepare(self, rows: list[dict]) -> tuple[dict, list[dict], list[dict]]:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "input.jsonl"
            source.write_text(
                "".join(json.dumps(row, ensure_ascii=False) + "\n" for row in rows), encoding="utf-8"
            )
            metadata = prepare_dataset(source, root / "prepared", "ko")

            def read(name: str) -> list[dict]:
                return [
                    json.loads(line)
                    for line in (root / "prepared" / name).read_text(encoding="utf-8").splitlines()
                ]

            return metadata, read("dataset.jsonl"), read("rejected.jsonl")

    def test_prepare_drops_excluded_pairs_and_records_the_reason(self) -> None:
        metadata, accepted, rejected = self._prepare(self._rows())
        reasons = sorted(entry["reason"] for entry in rejected)
        # Three rewrites, and one digits-only change that happened once. The
        # "2,500 원" change happened twice, so it is a pattern and stays.
        self.assertEqual(reasons, ["numeric_symbol_one_off", "rewrite", "rewrite", "rewrite"])
        self.assertEqual(len(accepted), 8)
        self.assertTrue(all("pair_id" in row for row in accepted))
        self.assertNotIn("내일은 전부 쉽니다", {row["text"] for row in accepted})
        self.assertEqual(
            metadata["noise_filter"],
            {
                "schema": noise_filter.FILTER_SCHEMA,
                "rejected_by_reason": {"numeric_symbol_one_off": 1, "rewrite": 3},
                "dictionary_candidate_count": 1,
            },
        )
        candidate = [entry for entry in rejected if entry.get("dictionary_candidate")]
        self.assertEqual(len(candidate), 1)

    def test_excluded_pairs_never_reach_llm_training_rows(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "input.jsonl"
            source.write_text(
                "".join(json.dumps(row, ensure_ascii=False) + "\n" for row in self._rows()),
                encoding="utf-8",
            )
            prepare_dataset(source, root / "prepared", "ko")
            llm = "".join(
                (root / "prepared" / "llm" / name).read_text(encoding="utf-8")
                for name in ("train.jsonl", "valid.jsonl", "test.jsonl")
            )
        self.assertNotIn("내일은 전부 쉽니다", llm)
        self.assertIn("오늘 날씨가 참 좋네요", llm)

    def test_rows_without_edit_history_are_prepared_as_before(self) -> None:
        rows = [
            {key: value for key, value in row.items()
             if key not in {"schema", "pairID", "editCount", "undoCount", "reverted", "reviewState"}}
            | {"human_reviewed": True}
            for row in self._rows()
        ]
        metadata, accepted, rejected = self._prepare(rows)
        self.assertEqual(len(accepted), 12)
        self.assertEqual(rejected, [])
        self.assertNotIn("noise_filter", metadata)

    def test_pair_without_raw_text_is_excluded(self) -> None:
        rows = self._rows()
        del rows[0]["raw_text"]
        _, accepted, rejected = self._prepare(rows)
        self.assertIn("raw_text_missing", {entry["reason"] for entry in rejected})
        self.assertEqual(len(accepted), 7)


class EditPairManifestTests(unittest.TestCase):
    """The app's schema v2 manifest. The same fixture is validated by the app
    package, so both sides hash the same canonical bytes."""

    def _prepare(self, manifest: dict) -> tuple[dict, list[dict], list[dict]]:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "dataset.json"
            source.write_text(json.dumps(manifest, ensure_ascii=False), encoding="utf-8")
            metadata = prepare_dataset(source, root / "prepared", "kor")

            def read(name: str) -> list[dict]:
                return [
                    json.loads(line)
                    for line in (root / "prepared" / name).read_text(encoding="utf-8").splitlines()
                ]

            return metadata, read("dataset.jsonl"), read("rejected.jsonl")

    def _manifest(self) -> dict:
        return json.loads(MANIFEST_FIXTURE.read_text(encoding="utf-8"))

    def test_fixture_digest_is_what_this_trainer_computes(self) -> None:
        manifest = self._manifest()
        self.assertEqual(_resealed(manifest)["manifestDigest"], manifest["manifestDigest"])

    def test_prepare_accepts_the_edit_pair_manifest(self) -> None:
        metadata, accepted, rejected = self._prepare(self._manifest())
        self.assertEqual(metadata["input_schema"], noise_filter.DATASET_SCHEMA_V2)
        self.assertEqual(len(accepted), 9)
        self.assertEqual([entry["reason"] for entry in rejected], ["rewrite"] * 3)
        self.assertEqual(metadata["noise_filter"]["rejected_by_reason"], {"rewrite": 3})
        self.assertEqual({row["split"] for row in accepted}, {"train", "validation", "test"})

    def test_changed_content_fails_the_digest(self) -> None:
        manifest = self._manifest()
        manifest["examples"][0]["targetText"] = "오늘 날씨가 정말 좋네요"
        with self.assertRaisesRegex(TrainerError, "edit metrics|digest mismatch"):
            self._prepare(manifest)
        manifest = self._manifest()
        manifest["examples"][1]["speakerTag"] = "S9"
        with self.assertRaisesRegex(TrainerError, "digest mismatch"):
            self._prepare(manifest)

    def test_a_resealed_file_cannot_move_an_excluded_pair_into_training(self) -> None:
        manifest = self._manifest()
        index = next(i for i, e in enumerate(manifest["examples"]) if e["split"] == "rejected")
        manifest["examples"][index]["split"] = "test"
        del manifest["examples"][index]["rejectReason"]
        manifest["rejectedExampleCount"] = 2
        _, accepted, rejected = self._prepare(_resealed(manifest))
        self.assertEqual(len(accepted), 9)
        self.assertEqual(sorted(entry["reason"] for entry in rejected), ["rewrite"] * 3)

    def test_a_job_accepts_the_edit_pair_manifest_identity(self) -> None:
        identity = _dataset_identity(MANIFEST_FIXTURE, "kor")
        self.assertEqual(identity["input_schema"], noise_filter.DATASET_SCHEMA_V2)
        self.assertEqual(identity["source_revision"], 3)


if __name__ == "__main__":
    unittest.main()
