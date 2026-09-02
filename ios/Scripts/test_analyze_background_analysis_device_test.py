#!/usr/bin/env python3
from __future__ import annotations

import importlib.util
import json
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).with_name("analyze_background_analysis_device_test.py")
SPEC = importlib.util.spec_from_file_location("analyze_background_analysis_device_test", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(MODULE)

SESSION = "background-analysis-fixture"
IDENTITY = "run-identity"


COMPONENT_ROWS: dict[str, tuple[dict[str, object], dict[str, object], dict[str, object]]] = {
    "stt": (
        {"event": "whisper_menu_recognition_started", "analysis_run_id": IDENTITY},
        {
            "event": "whisper_menu_recognition_completed",
            "analysis_run_id": IDENTITY,
            "subtitle_count": 4,
            "status": "ok",
        },
        {
            "workflow": "stt_whisper_recognition",
            "recognized_subtitle_count": 4,
            "whisper_source_subtitle_count": 4,
            "recognized_srt_filename": "recognized.srt",
        },
    ),
    "vad": (
        {"event": "waveform_speech_region_load_started", "request_id": IDENTITY},
        {
            "event": "waveform_speech_region_loaded",
            "request_id": IDENTITY,
            "range_count": 3,
            "detector_source": "webrtc_vad",
            "vad_schema": "speech_analysis_provenance_v1",
            "vad_component_count": 1,
            "status": "ok",
        },
        {"workflow": "vad_background", "speech_region_count": 3},
    ),
    "speaker": (
        {"event": "speaker_diarization_started", "request_id": IDENTITY},
        {
            "event": "speaker_diarization_completed",
            "request_id": IDENTITY,
            "real_subtitle_count_before": 4,
            "real_subtitle_count_after": 4,
            "real_rows_timing_text_preserved": True,
            "speaker_count": 2,
            "status": "ok",
        },
        {
            "workflow": "speaker_diarization",
            "subtitle_count_before": 4,
            "subtitle_count_after": 4,
            "speaker_count": 2,
            "timing_envelope_preserved": True,
            "subtitle_truth_preserved": True,
        },
    ),
    "translation": (
        {"event": "subtitle_translation_started", "generation_id": IDENTITY},
        {
            "event": "subtitle_translation_completed",
            "generation_id": IDENTITY,
            "completed_target_count": 1,
            "failed_target_count": 0,
            "status": "ok",
        },
        {
            "workflow": "translation_background",
            "source_language": "ko",
            "target_language": "en",
            "paired_subtitle_used": True,
            "translation_track_count": 1,
            "translation_source_language_tags": "ko",
            "translation_target_language_tags": "en",
            "translation_tracks_complete": True,
        },
    ),
}


def proof_records(
    component: str,
    *,
    foreground_before_terminal: bool = False,
    terminal_identity: str = IDENTITY,
    empty_result: bool = False,
) -> list[dict[str, object]]:
    contract = MODULE.CONTRACTS[component]
    start, terminal, runner = COMPONENT_ROWS[component]
    start = dict(start)
    terminal = dict(terminal)
    terminal[contract.identity_field] = terminal_identity
    runner = dict(runner)
    if empty_result:
        if component == "stt":
            runner["recognized_subtitle_count"] = 0
        elif component == "vad":
            terminal["range_count"] = 0
        elif component == "speaker":
            terminal["real_rows_timing_text_preserved"] = False
        else:
            terminal["completed_target_count"] = 0

    def row(value: dict[str, object]) -> dict[str, object]:
        return {**value, "automation_session_id": SESSION}

    rows = [
        {"event": "app_launched", "version": "00.01.83", "build": "185"},
        row({"event": "beta_device_test_requested"}),
        row(start),
        row({
            "event": "continued_analysis_submitted",
            "components": contract.continued_component,
            "route": "continued_processing",
            "status": "submitted",
        }),
        row({
            "event": "continued_analysis_scene_phase_changed",
            "scene_phase": "background",
        }),
        row({
            "event": "adaptive_resource_budget_changed",
            "app_active": False,
            "continued_processing_active": True,
        }),
    ]
    if foreground_before_terminal:
        rows.append(row({
            "event": "continued_analysis_scene_phase_changed",
            "scene_phase": "active",
        }))
    rows.extend([
        row(terminal),
        row({
            "event": "continued_analysis_completed",
            "failed_components": "",
            "status": "ok",
        }),
        row({**runner, "event": "beta_device_test_completed", "status": "ok"}),
        row({
            "event": "continued_analysis_scene_phase_changed",
            "scene_phase": "active",
        }),
    ])
    return rows


class BackgroundAnalysisAnalyzerTests(unittest.TestCase):
    def analyze_fixture(self, component: str, **options: object) -> dict[str, object]:
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            latest.write_text(
                "\n".join(json.dumps(row) for row in proof_records(component, **options)) + "\n",
                encoding="utf-8",
            )
            return MODULE.analyze(latest, component, "00.01.83", "185")

    def test_accepts_all_four_component_contracts(self) -> None:
        for component in MODULE.CONTRACTS:
            with self.subTest(component=component):
                payload = self.analyze_fixture(component)
                self.assertEqual(payload["status"], "passed", payload["failures"])

    def test_rejects_foreground_return_before_terminal(self) -> None:
        payload = self.analyze_fixture("stt", foreground_before_terminal=True)
        self.assertEqual(payload["status"], "failed")
        self.assertIn("foreground_returned_before_background_completion", payload["failures"])

    def test_rejects_terminal_identity_mismatch(self) -> None:
        payload = self.analyze_fixture("translation", terminal_identity="different-run")
        self.assertEqual(payload["status"], "failed")
        self.assertIn("component_terminal_count_0_expected_1", payload["failures"])

    def test_rejects_empty_result_contracts(self) -> None:
        expected = {
            "stt": "stt_recognized_subtitle_count_empty",
            "vad": "vad_terminal_result_invalid",
            "speaker": "speaker_terminal_result_invalid",
            "translation": "translation_terminal_result_invalid",
        }
        for component, failure in expected.items():
            with self.subTest(component=component):
                payload = self.analyze_fixture(component, empty_result=True)
                self.assertEqual(payload["status"], "failed")
                self.assertIn(failure, payload["failures"])

    def test_rejects_translation_without_exact_fixture_provenance(self) -> None:
        rows = proof_records("translation")
        runner = next(
            row for row in rows
            if row.get("event") == "beta_device_test_completed"
        )
        runner["paired_subtitle_used"] = False
        with tempfile.TemporaryDirectory() as temp:
            latest = Path(temp) / "latest.jsonl"
            latest.write_text(
                "\n".join(json.dumps(row) for row in rows) + "\n",
                encoding="utf-8",
            )
            payload = MODULE.analyze(latest, "translation", "00.01.83", "185")
        self.assertEqual(payload["status"], "failed")
        self.assertIn("translation_runner_provenance_invalid", payload["failures"])


if __name__ == "__main__":
    unittest.main()
