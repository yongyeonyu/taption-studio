from __future__ import annotations

import json
import base64
import hashlib
import tempfile
import unittest
import uuid
from pathlib import Path

from tools.subtitle_learning_trainer.catalog import model_spec
from tools.subtitle_learning_trainer.pipeline import (
    TrainerError,
    _compact_chars,
    _has_llm_held_out_evidence,
    _parse_mlx_test_metrics,
    build_manifest,
    fit_boundary_timing,
    fit_style_policy,
    package_artifact,
    prepare_dataset,
    train_pipeline,
    verify_manifest,
)


class SubtitleLearningTrainerTests(unittest.TestCase):
    def test_mlx_test_metrics_are_parsed_and_invalid_evidence_fails_closed(self) -> None:
        metrics = _parse_mlx_test_metrics(
            "Validation loss 2.1\nTest loss 1.25, Test ppl 3.4903.\n"
        )
        self.assertEqual(metrics, {"loss": 1.25, "perplexity": 3.4903})
        evidence = {
            "status": "evaluated",
            "split": "source_media_disjoint",
            "metric": "cross_entropy_loss",
            "comparison": "adapter_loss_lte_base_loss",
            "test_sample_count": 4,
            "test_dataset_sha256": "a" * 64,
            "base_loss": 1.5,
            "base_perplexity": 4.48,
            "adapter_loss": 1.25,
            "adapter_perplexity": 3.49,
            "promotion_eligible": True,
        }
        self.assertTrue(_has_llm_held_out_evidence(evidence))
        self.assertFalse(
            _has_llm_held_out_evidence({**evidence, "promotion_eligible": False})
        )
        with self.assertRaisesRegex(TrainerError, "did not report"):
            _parse_mlx_test_metrics("Test complete")

    def test_shared_swift_python_fit_parity_fixture(self) -> None:
        fixture_path = (
            Path(__file__).resolve().parents[3]
            / "ios/Packages/TaptionSubtitleLearningKit/Tests/TaptionSubtitleLearningKitTests/Fixtures/fit_parity_v1.json"
        )
        fixture = json.loads(fixture_path.read_text(encoding="utf-8"))
        for case in fixture["compact_char_cases"]:
            self.assertEqual(_compact_chars(case["text"]), case["expected"])
        for case in fixture["fit_cases"]:
            rows = [
                {
                    **caption,
                    "language": "kor",
                    "source_id": case["name"],
                    "split": "train",
                }
                for caption in case["captions"]
            ]
            result = fit_style_policy(rows, minimum_samples=case["tuning"]["min_samples"])
            self.assertEqual(result["fit"], case["expected_packaging"])

    def test_compact_chars_matches_swift_grapheme_contract(self) -> None:
        self.assertEqual(_compact_chars("e\u0301"), 1)
        self.assertEqual(_compact_chars("👨‍👩‍👧‍👦"), 1)
        self.assertEqual(_compact_chars("🇰🇷🇺🇸"), 2)

    def _rows(self) -> list[dict]:
        rows = []
        for source_index, source_id in enumerate(("video-a", "video-b", "video-c")):
            for cue_index in range(4):
                feature = float(cue_index + 1)
                rows.append(
                    {
                        "source_id": source_id,
                        "language": "kor",
                        "text": "가나다라마바사",
                        "raw_text": "raw text",
                        "start": cue_index * 2.0,
                        "end": cue_index * 2.0 + 2.0,
                        "fps": 30,
                        "human_reviewed": True,
                        "boundary_features": {"signal": feature},
                        "target_ratio": 0.1 + feature * 0.05 + source_index * 0.001,
                    }
                )
        rows.append(
            {
                "source_id": "video-a",
                "language": "kor",
                "text": "약한 자동 자막",
                "start": 20,
                "end": 21,
                "human_reviewed": False,
            }
        )
        return rows

    def _write_jsonl(self, path: Path, rows: list[dict]) -> None:
        path.write_text("".join(json.dumps(row, ensure_ascii=False) + "\n" for row in rows), encoding="utf-8")

    def test_prepare_keeps_source_disjoint_and_labels_weak_data(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "input.jsonl"
            self._write_jsonl(source, self._rows())
            metadata = prepare_dataset(source, root / "prepared", "kor")
            self.assertEqual(metadata["rejected_count"], 1)
            rows = [json.loads(line) for line in (root / "prepared" / "dataset.jsonl").read_text().splitlines()]
            by_source = {}
            for row in rows:
                by_source.setdefault(row["source_id"], set()).add(row["split"])
            self.assertTrue(all(len(splits) == 1 for splits in by_source.values()))
            rejected = (root / "prepared" / "rejected.jsonl").read_text()
            self.assertIn("weak_ground_truth", rejected)

    def test_prepare_rejects_mixed_fps_within_one_source(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            rows = self._rows()[:]
            rows[1]["fps"] = 29.97
            source = root / "input.jsonl"
            self._write_jsonl(source, rows)
            with self.assertRaises(TrainerError):
                prepare_dataset(source, root / "prepared", "kor")

    def test_prepare_accepts_the_ipad_manifest_export(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            manifest = {
                "schemaVersion": "taption.subtitle_learning_dataset.v1",
                "datasetID": str(uuid.uuid4()),
                "language": "kor",
                "sourceRevision": 12,
                "sourceKind": "files",
                "mediaFPS": 30.0,
                "timebase": {"numerator": 1, "denominator": 1},
                "examples": [
                    {
                        "id": str(uuid.uuid4()),
                        "sourceID": f"source-{index}",
                        "rawText": "raw",
                        "targetText": "교정 자막",
                        "startFrame": 0,
                        "endFrame": 30,
                        "groundTruth": "reviewed",
                        "split": "train",
                    }
                    for index in range(3)
                ],
                "rejectedExampleCount": 0,
                "manifestDigest": "",
            }
            canonical = {key: value for key, value in manifest.items() if key != "manifestDigest"}
            manifest["manifestDigest"] = hashlib.sha256(
                json.dumps(
                    canonical,
                    ensure_ascii=False,
                    sort_keys=True,
                    separators=(",", ":"),
                ).encode("utf-8")
            ).hexdigest()
            source = root / "dataset.json"
            source.write_text(json.dumps(manifest), encoding="utf-8")
            metadata = prepare_dataset(source, root / "prepared", "kor")
            self.assertEqual(metadata["dataset_id"], manifest["datasetID"])
            self.assertEqual(metadata["source_revision"], 12)
            self.assertEqual(metadata["input_schema"], "taption.subtitle_learning_dataset.v1")
            rows = [
                json.loads(line)
                for line in (root / "prepared" / "dataset.jsonl").read_text().splitlines()
            ]
            self.assertEqual(rows[0]["start"], 0.0)
            self.assertEqual(rows[0]["end"], 1.0)
            self.assertEqual(rows[0]["fps"], 30.0)

    def test_prepare_rejects_unknown_json_dataset_schema(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "dataset.json"
            source.write_text('{"schemaVersion":"unknown"}', encoding="utf-8")
            with self.assertRaisesRegex(TrainerError, "unsupported JSON dataset schema"):
                prepare_dataset(source, root / "prepared", "kor")

    def test_style_and_boundary_fits_are_deterministic(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "input.jsonl"
            self._write_jsonl(source, self._rows())
            prepare_dataset(source, root / "prepared", "kor")
            rows = [json.loads(line) for line in (root / "prepared" / "dataset.jsonl").read_text().splitlines()]
            style_a = fit_style_policy(rows, minimum_samples=4)
            style_b = fit_style_policy(rows, minimum_samples=4)
            boundary_a = fit_boundary_timing(rows, minimum_samples=4)
            boundary_b = fit_boundary_timing(rows, minimum_samples=4)
            self.assertEqual(style_a, style_b)
            self.assertEqual(boundary_a, boundary_b)
            self.assertTrue(boundary_a["validation"]["promotion_eligible"])

    def test_manifest_hash_covers_three_artifacts(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            files = {}
            for role in ("style_policy", "boundary_timing", "llm_adapter"):
                path = root / f"{role}.json"
                path.write_text(json.dumps({"role": role}), encoding="utf-8")
                files[role] = path
            manifest = build_manifest(
                output_dir=root,
                language="kor",
                model=model_spec("qwen3-1.7b-4bit"),
                artifact_paths=files,
                metadata={"test": True},
                allow_unsigned=True,
            )
            self.assertEqual(len(manifest["artifacts"]), 3)
            result = verify_manifest(root / "manifest.json", allow_unsigned=True)
            self.assertEqual(result["status"], "verified")
            files["boundary_timing"].write_text("tampered", encoding="utf-8")
            with self.assertRaises(TrainerError):
                verify_manifest(root / "manifest.json", allow_unsigned=True)

    def test_signed_manifest_rejects_missing_llm_holdout_evidence(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            files = {}
            for role in ("style_policy", "boundary_timing", "llm_adapter"):
                path = root / f"{role}.json"
                path.write_text(json.dumps({"role": role}), encoding="utf-8")
                files[role] = path
            with self.assertRaisesRegex(TrainerError, "held-out validation evidence"):
                build_manifest(
                    output_dir=root,
                    language="kor",
                    model=model_spec("qwen3-1.7b-4bit"),
                    artifact_paths=files,
                    metadata={},
                    signing_key=root / "unused.pem",
                )

    def test_package_emits_an_ipad_import_envelope(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            files = {}
            for role in ("style_policy", "boundary_timing", "llm_adapter"):
                path = root / f"{role}.json"
                path.write_text(json.dumps({"role": role}), encoding="utf-8")
                files[role] = path
            dataset_id = str(uuid.uuid4())
            build_manifest(
                output_dir=root,
                language="kor",
                model=model_spec("qwen3-1.7b-4bit"),
                artifact_paths=files,
                metadata={"dataset_id": dataset_id, "source_revision": 7},
                allow_unsigned=True,
            )
            output = root / "import.json"
            result = package_artifact(
                root / "manifest.json",
                output,
                role="style_policy",
                allow_unsigned=True,
            )
            self.assertEqual(result["status"], "packaged")
            envelope = json.loads(output.read_text())
            descriptor = envelope["descriptor"]
            payload = base64.b64decode(envelope["payloadBase64"])
            self.assertEqual(descriptor["schemaVersion"], "taption.subtitle_learning_artifact.v1")
            self.assertEqual(descriptor["datasetID"], dataset_id)
            self.assertEqual(descriptor["kind"], "packaging_policy")
            self.assertEqual(descriptor["byteCount"], len(payload))
            trust_receipt = envelope["trustReceipt"]
            self.assertEqual(
                trust_receipt["schema"],
                "taption.subtitle_learning_manifest_trust_receipt.v1",
            )
            self.assertEqual(trust_receipt["manifest_sha256"], json.loads((root / "manifest.json").read_text())["manifest_sha256"])
            self.assertEqual(trust_receipt["role"], "style_policy")
            self.assertEqual(trust_receipt["role_payload"]["byte_count"], len(payload))
            for field in (
                "manifest_sha256",
                "signature_algorithm",
                "model_id",
                "model_revision",
                "promotion_eligible",
                "role",
                "role_payload_sha256",
            ):
                self.assertIn(field, trust_receipt)

    def test_unknown_model_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            model_spec("unknown")

    def test_train_pipeline_requires_and_covers_a_real_local_adapter(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            rows = []
            for source_id in ("video-a", "video-b", "video-c"):
                for index in range(20):
                    feature = float(index + 1)
                    rows.append(
                        {
                            "source_id": source_id,
                            "language": "kor",
                            "text": "가나다라마바사",
                            "raw_text": "raw",
                            "start": index * 2.0,
                            "end": index * 2.0 + 2.0,
                            "fps": 30,
                            "human_reviewed": True,
                            "boundary_features": {"signal": feature},
                            "target_ratio": 0.1 + feature * 0.02,
                        }
                    )
            source = root / "input.jsonl"
            self._write_jsonl(source, rows)
            prepared = root / "prepared"
            prepare_dataset(source, prepared, "kor")

            model = root / "model"
            model.mkdir()
            (model / "model_provenance.json").write_text(
                json.dumps(
                    {
                        "model_id": "qwen3-1.7b-4bit",
                        "repository": "mlx-community/Qwen3-1.7B-4bit",
                        "revision": "3b1b1768f8f8cf8351c712464f906e86c2b8269e",
                        "model_license": "Apache-2.0",
                        "code_license": "MIT",
                    }
                ),
                encoding="utf-8",
            )
            adapter = root / "adapter"
            adapter.mkdir()
            (adapter / "adapter_config.json").write_text(
                '{"fine_tune_type":"lora"}', encoding="utf-8"
            )
            (adapter / "adapters.safetensors").write_bytes(b"tiny adapter")

            output = root / "artifacts"
            result = train_pipeline(
                prepared,
                output,
                model_dir=model,
                adapter_dir=adapter,
                allow_unsigned=True,
            )
            self.assertEqual(result["status"], "trained")
            self.assertFalse(result["llm_adapter_promotion_eligible"])
            self.assertFalse(result["release_eligible"])
            manifest = json.loads((output / "manifest.json").read_text())
            self.assertEqual(
                manifest["metadata"]["llm_adapter_validation"]["status"],
                "development_not_evaluated",
            )
            self.assertFalse(manifest["metadata"]["llm_adapter_promotion_eligible"])
            adapter_manifest = next(
                artifact for artifact in manifest["artifacts"] if artifact["role"] == "llm_adapter"
            )
            self.assertEqual(len(adapter_manifest["files"]), 3)
            self.assertEqual(verify_manifest(output / "manifest.json", allow_unsigned=True)["status"], "verified")


if __name__ == "__main__":
    unittest.main()
