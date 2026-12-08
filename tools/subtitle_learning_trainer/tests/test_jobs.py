from __future__ import annotations

import hashlib
import json
import tempfile
import unittest
import uuid
from pathlib import Path

from tools.subtitle_learning_trainer.jobs import (
    JOB_CHECKPOINT_SCHEMA,
    JOB_RECEIPT_SCHEMA,
    JOB_REQUEST_SCHEMA,
    JOB_STATE_SCHEMA,
    JOB_WORKERS,
    cancel_job,
    create_job_request,
    resume_job,
    run_job,
    status_job,
)
from tools.subtitle_learning_trainer.pipeline import TrainerError, prepare_dataset, train_pipeline


class SubtitleLearningJobTests(unittest.TestCase):
    def _write_jsonl(self, path: Path, rows: list[dict]) -> None:
        path.write_text(
            "".join(json.dumps(row, ensure_ascii=False) + "\n" for row in rows),
            encoding="utf-8",
        )

    def _model_and_adapter(self, root: Path) -> tuple[Path, Path]:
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
        return model, adapter

    def _rows(self) -> list[dict]:
        rows = []
        for source in ("video-a", "video-b", "video-c"):
            for index in range(4):
                feature = float(index + 1)
                rows.append(
                    {
                        "source_id": source,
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
        return rows

    def test_ipad_export_derives_only_reviewed_original_gap_supervision(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            examples = []
            for source in ("video-a", "video-b", "video-c"):
                for index in range(4):
                    examples.append(
                        {
                            "id": str(uuid.uuid4()),
                            "sourceID": source,
                            "rawText": "raw",
                            "targetText": "교정 자막",
                            "startFrame": index * 90,
                            "endFrame": index * 90 + 60,
                            "originalStartFrame": index * 90,
                            "originalEndFrame": index * 90 + 45,
                            "groundTruth": "reviewed",
                            "split": "train",
                        }
                    )
            manifest = {
                "schemaVersion": "taption.subtitle_learning_dataset.v1",
                "datasetID": str(uuid.uuid4()),
                "language": "kor",
                "sourceRevision": 4,
                "sourceKind": "files",
                "mediaFPS": 30.0,
                "timebase": {"numerator": 1, "denominator": 1},
                "examples": examples,
                "rejectedExampleCount": 0,
                "manifestDigest": "",
            }
            canonical = {
                key: value
                for key, value in manifest.items()
                if key != "manifestDigest"
            }
            canonical["examples"] = [
                {
                    key: example[key]
                    for key in (
                        "id",
                        "sourceID",
                        "rawText",
                        "targetText",
                        "startFrame",
                        "endFrame",
                        "groundTruth",
                        "split",
                        "originalStartFrame",
                        "originalEndFrame",
                    )
                }
                for example in examples
            ]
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
            self.assertEqual(metadata["boundary_timing"]["sample_count"], 9)
            prepared_rows = [
                json.loads(line)
                for line in (root / "prepared" / "dataset.jsonl").read_text().splitlines()
            ]
            boundary_rows = [
                row
                for row in prepared_rows
                if "boundary_features" in row and "target_ratio" in row
            ]
            self.assertEqual(len(boundary_rows), 9)
            self.assertEqual(
                sorted(boundary_rows[0]["boundary_features"]),
                [
                    "left_character_count",
                    "left_characters_per_second",
                    "left_duration_seconds",
                    "left_ends_exclamation",
                    "left_ends_question",
                    "right_character_count",
                    "right_characters_per_second",
                    "right_duration_seconds",
                    "right_starts_dialogue_marker",
                    "vad_gap_seconds",
                ],
            )
            self.assertAlmostEqual(boundary_rows[0]["target_ratio"], 1.0 / 3.0)
            self.assertEqual(boundary_rows[0]["boundary_features"]["left_character_count"], 3)
            self.assertEqual(boundary_rows[0]["boundary_features"]["left_duration_seconds"], 1.5)
            self.assertEqual(boundary_rows[0]["boundary_features"]["left_characters_per_second"], 2)

            model, adapter = self._model_and_adapter(root)
            result = train_pipeline(
                root / "prepared",
                root / "artifacts",
                model_dir=model,
                adapter_dir=adapter,
                minimum_style_samples=2,
                minimum_boundary_samples=2,
                allow_unsigned=True,
            )
            self.assertEqual(result["status"], "trained")
            boundary = json.loads((root / "artifacts" / "boundary_timing.json").read_text())
            self.assertEqual(boundary["feature_names"], [
                "left_character_count",
                "left_characters_per_second",
                "left_duration_seconds",
                "left_ends_exclamation",
                "left_ends_question",
                "right_character_count",
                "right_characters_per_second",
                "right_duration_seconds",
                "right_starts_dialogue_marker",
                "vad_gap_seconds",
            ])

    def test_job_files_are_versioned_atomic_and_resume_after_cancel(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "input.jsonl"
            self._write_jsonl(source, self._rows())
            model, adapter = self._model_and_adapter(root)
            created = create_job_request(
                source,
                root / "job",
                "kor",
                model_dir=model,
                adapter_dir=adapter,
                minimum_style_samples=2,
                minimum_boundary_samples=2,
                allow_unsigned=True,
            )
            job_root = root / "job"
            request = json.loads((job_root / "job_request.json").read_text())
            self.assertEqual(request["schema"], JOB_REQUEST_SCHEMA)
            self.assertNotIn("signing_key", json.dumps(request))
            self.assertEqual(json.loads((job_root / "job_state.json").read_text())["schema"], JOB_STATE_SCHEMA)
            self.assertEqual(created["status"], "created")

            cancelled = cancel_job(job_root / "job_request.json")
            self.assertEqual(cancelled["status"], "cancel_requested")
            waiting = run_job(job_root / "job_request.json")
            self.assertEqual(waiting["status"], "cancel_requested")
            result = resume_job(job_root / "job_request.json")
            self.assertEqual(result["status"], "completed")
            self.assertEqual(
                json.loads((job_root / "job_checkpoint.json").read_text())["schema"],
                JOB_CHECKPOINT_SCHEMA,
            )
            receipt = json.loads((job_root / "job_receipt.json").read_text())
            self.assertEqual(receipt["schema"], JOB_RECEIPT_SCHEMA)
            self.assertFalse(receipt["raw_media_copied"])
            self.assertFalse(receipt["secrets_persisted"])
            self.assertFalse(receipt["promotion_eligibility"]["llm_adapter"])

    def test_ipad_boundary_training_rejects_missing_timing_supervision(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            examples = [
                {
                    "id": str(uuid.uuid4()),
                    "sourceID": source,
                    "rawText": "raw",
                    "targetText": "교정 자막",
                    "startFrame": index * 90,
                    "endFrame": index * 90 + 60,
                    "groundTruth": "reviewed",
                    "split": "train",
                }
                for source in ("video-a", "video-b", "video-c")
                for index in range(3)
            ]
            manifest = {
                "schemaVersion": "taption.subtitle_learning_dataset.v1",
                "datasetID": str(uuid.uuid4()),
                "language": "kor",
                "sourceRevision": 4,
                "sourceKind": "files",
                "mediaFPS": 30.0,
                "timebase": {"numerator": 1, "denominator": 1},
                "examples": examples,
                "rejectedExampleCount": 0,
                "manifestDigest": "",
            }
            canonical = {key: value for key, value in manifest.items() if key != "manifestDigest"}
            manifest["manifestDigest"] = hashlib.sha256(
                json.dumps(canonical, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
            ).hexdigest()
            source = root / "dataset.json"
            source.write_text(json.dumps(manifest), encoding="utf-8")
            prepare_dataset(source, root / "prepared", "kor")
            model, adapter = self._model_and_adapter(root)
            with self.assertRaisesRegex(TrainerError, "lacks original/target timing pairs"):
                train_pipeline(
                    root / "prepared",
                    root / "artifacts",
                    model_dir=model,
                    adapter_dir=adapter,
                    minimum_style_samples=2,
                    minimum_boundary_samples=2,
                    allow_unsigned=True,
                )

    def test_resume_fails_closed_when_dataset_bytes_change(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            source = root / "input.jsonl"
            self._write_jsonl(source, self._rows())
            model, adapter = self._model_and_adapter(root)
            create_job_request(
                source,
                root / "job",
                "kor",
                model_dir=model,
                adapter_dir=adapter,
                minimum_style_samples=2,
                minimum_boundary_samples=2,
                allow_unsigned=True,
            )
            source.write_text(source.read_text(encoding="utf-8") + "\n", encoding="utf-8")
            result = resume_job(root / "job" / "job_request.json")
            self.assertEqual(result["status"], "failed")
            self.assertEqual(result["failure_code"], "immutable_input_changed")

    def _create(self, root: Path, **extra) -> Path:
        source = root / "input.jsonl"
        self._write_jsonl(source, self._rows())
        model, adapter = self._model_and_adapter(root)
        create_job_request(
            source,
            root / "job",
            "kor",
            model_dir=model,
            adapter_dir=adapter,
            minimum_style_samples=2,
            minimum_boundary_samples=2,
            allow_unsigned=True,
            **extra,
        )
        return root / "job" / "job_request.json"

    def test_worker_defaults_to_mac_and_is_published_with_the_state(self) -> None:
        self.assertEqual(JOB_WORKERS, ("mac_mlx", "kakao_gpu", "aws_gpu", "ipad_local"))
        with tempfile.TemporaryDirectory() as temporary:
            request_path = self._create(Path(temporary))
            self.assertEqual(json.loads(request_path.read_text())["worker"], "mac_mlx")
            state = json.loads((request_path.parent / "job_state.json").read_text())
            self.assertEqual(state["worker"], "mac_mlx")
            self.assertEqual(state["checkpoint"]["worker"], "mac_mlx")
            result = run_job(request_path)
            self.assertEqual(result["status"], "completed")
            self.assertEqual(result["worker"], "mac_mlx")

    def test_job_for_another_worker_is_refused_and_left_untouched(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            request_path = self._create(Path(temporary), worker="kakao_gpu")
            state_path = request_path.parent / "job_state.json"
            before = state_path.read_bytes()
            self.assertEqual(json.loads(before)["worker"], "kakao_gpu")
            with self.assertRaisesRegex(TrainerError, "another worker"):
                run_job(request_path)
            with self.assertRaisesRegex(TrainerError, "another worker"):
                resume_job(request_path)
            self.assertEqual(state_path.read_bytes(), before)
            self.assertFalse((request_path.parent / "prepared").exists())
            # The same request runs unchanged for the worker it names.
            result = run_job(request_path, worker="kakao_gpu")
            self.assertEqual(result["status"], "completed")
            self.assertEqual(result["worker"], "kakao_gpu")

    def test_unknown_worker_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            with self.assertRaisesRegex(TrainerError, "worker is invalid"):
                self._create(Path(temporary), worker="laptop")
        with tempfile.TemporaryDirectory() as temporary:
            request_path = self._create(Path(temporary))
            request = json.loads(request_path.read_text())
            request["worker"] = "laptop"
            request_path.write_text(json.dumps(request), encoding="utf-8")
            with self.assertRaisesRegex(TrainerError, "worker is invalid"):
                status_job(request_path)

    def test_request_written_before_the_worker_field_is_a_mac_job(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            request_path = self._create(Path(temporary))
            request = json.loads(request_path.read_text())
            del request["worker"]
            request_path.write_text(json.dumps(request), encoding="utf-8")
            for name in ("job_state.json", "job_checkpoint.json"):
                (request_path.parent / name).unlink()
            self.assertEqual(status_job(request_path)["worker"], "mac_mlx")
            self.assertEqual(run_job(request_path)["status"], "completed")



if __name__ == "__main__":
    unittest.main()
