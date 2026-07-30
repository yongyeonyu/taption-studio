#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("run_changed_feature_device_validation.py")
SHELL_SCRIPT = Path(__file__).with_name("run_changed_feature_device_validation.sh")
REPO_ROOT = Path(__file__).resolve().parents[2]


def current_project_version() -> tuple[str, str]:
    text = (REPO_ROOT / "ios/taption.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    version = re.search(r"\bMARKETING_VERSION = ([^;]+);", text)
    build = re.search(r"\bCURRENT_PROJECT_VERSION = ([^;]+);", text)
    assert version is not None
    assert build is not None
    return version.group(1).strip(), build.group(1).strip()


class ChangedFeatureDeviceValidationTests(unittest.TestCase):
    def run_script(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def test_shell_wrapper_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SHELL_SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_recognition_change_selects_speech_and_menu_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift",
                "--changed-file",
                "ios/Scripts/run_whisper_progressive_device_proof.sh",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["status"], "planned")
        self.assertEqual(payload["selected_plans"], ["speech_recognition", "stt_menu_actions"])
        self.assertEqual(payload["unmapped_files"], [])
        commands = {command["name"]: command["command"] for command in payload["commands"]}
        self.assertIn("STAGE_PAIRED_SUBTITLE=1", commands["device:speech_recognition"])
        self.assertIn("STAGE_PAIRED_SUBTITLE=1", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c107-diagnostics-io-budget-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c107-diagnostics-io-budget-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c107b-publish-coalescing-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c107b-publish-coalescing-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c108-boundary-transaction-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c108-boundary-transaction-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c110-localized-boundary-visual-transaction-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c110-localized-boundary-visual-transaction-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c111-root-active-subtitle-suppression-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c111-root-active-subtitle-suppression-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c112-boundary-cpu-owner-selection-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c112-boundary-cpu-owner-selection-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn(
            "--require-c113-visible-density-primitive-pressure-evidence",
            commands["device:speech_recognition"],
        )
        self.assertNotIn(
            "--require-c113-visible-density-primitive-pressure-evidence",
            commands["device:stt_menu_actions"],
        )
        self.assertNotIn(
            "--require-c114-dense-subtitle-track-primitive-reducer-evidence",
            commands["device:speech_recognition"],
        )
        self.assertNotIn(
            "--require-c114-dense-subtitle-track-primitive-reducer-evidence",
            commands["device:stt_menu_actions"],
        )
        self.assertNotIn("--require-c129-playback-deferral-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c129-playback-deferral-evidence", commands["device:stt_menu_actions"])

    def test_l_handle_change_selects_basic_and_editor_workflow(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift",
                "--changed-file",
                "ios/Taption/UX/Common/EditorWidgetLayout.swift",
                "--changed-file",
                "ios/Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "editor_workflow"])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("touch_input", groups)

    def test_subtitle_segment_edit_change_selects_editor_workflow(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["editor_workflow", "device_regression"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("editor_workflow", groups)

    def test_keyboard_navigation_hot_path_changes_select_editor_workflow(self) -> None:
        changed_files = (
            "ios/Taption/UI/Release/EditorCanvasView+InteractionDiagnostics.swift",
            "ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift",
            "ios/Taption/UX/Release/EditorTextInputNavigationController.swift",
            "ios/TaptionTests/UX/EditorCanvasPopupKeyboardCleanupSourceTests.swift",
            "ios/TaptionTests/UX/EditorTextInputNavigationControllerTests.swift",
        )
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            arguments = [
                argument
                for changed_file in changed_files
                for argument in ("--changed-file", changed_file)
            ]
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                *arguments,
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["editor_workflow", "device_regression"])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("editor_workflow", groups)

    def test_manual_media_analysis_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+ManualMediaAnalysis.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_nle_waveform_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+NLEWaveform.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_speech_region_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegions.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_speech_region_combined_load_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionCombinedLoad.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_speech_region_normalization_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionNormalization.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_speech_region_scheduling_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionScheduling.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_load_session_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformLoadSession.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_load_scheduling_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformLoadScheduling.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_project_open_scheduling_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformProjectOpenScheduling.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_incremental_presentation_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformIncrementalPresentation.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_cached_preview_presentation_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformCachedPreviewPresentation.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_project_persistence_and_restore_changes_select_waveform_vad_plans(self) -> None:
        changed_files = (
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectPersistence.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectFileRestore.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestore.swift",
            "ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestoreResultApplication.swift",
        )
        for changed_file in changed_files:
            with self.subTest(changed_file=changed_file), tempfile.TemporaryDirectory() as temp:
                manifest = Path(temp) / "manifest.json"
                result = self.run_script(
                    "--dry-run",
                    "--manifest-path",
                    str(manifest),
                    "--changed-file",
                    changed_file,
                )
                self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
                payload = json.loads(manifest.read_text(encoding="utf-8"))
            self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
            self.assertEqual(payload["unmapped_files"], [])
            groups = [group["group"] for group in payload["matched_groups"]]
            self.assertIn("media_waveform_vad", groups)

    def test_waveform_project_persistence_scheduling_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformProjectPersistenceScheduling.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_project_identity_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformProjectIdentity.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_project_save_preparation_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformProjectSavePreparation.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_vad_project_persistence_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformVADProjectPersistence.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_project_restore_preparation_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestorePreparation.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_project_restore_preparation_work_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformProjectRestorePreparationWork.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_result_application_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformResultApplication.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_speech_region_result_application_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionResultApplication.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_waveform_speech_region_progress_change_selects_waveform_vad_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+WaveformSpeechRegionProgress.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "speech_recognition"])
        self.assertEqual(payload["unmapped_files"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("media_waveform_vad", groups)

    def test_playback_change_selects_nle_and_basic_in_stable_order(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/VideoPlayerPanelView.swift",
                "--changed-file",
                "ios/Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift",
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel.swift",
                "--changed-file",
                "ios/Taption/UX/Release/TimelinePlaybackRenderClockPublishPolicy.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "nle_playback"])
        commands = {command["name"]: command["command"] for command in payload["commands"]}
        self.assertNotIn("--require-c107-diagnostics-io-budget-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c107b-publish-coalescing-evidence", commands["device:basic_features"])
        self.assertNotIn(
            "--require-c123-viewport-static-canvas-surface-pruning-evidence",
            commands["device:basic_features"],
        )
        self.assertNotIn(
            "--require-c124-viewport-static-text-surface-pruning-evidence",
            commands["device:basic_features"],
        )
        self.assertNotIn(
            "--require-c125-viewport-static-text-source-pruning-evidence",
            commands["device:basic_features"],
        )
        self.assertNotIn("--require-c129-playback-deferral-evidence", commands["device:basic_features"])
        self.assertIn("STAGE_DENSE_SUBTITLE=1", commands["device:nle_playback"])
        self.assertIn("FORCE_MAGNET_SNAPPING=1", commands["device:nle_playback"])
        self.assertIn("BETA_ANALYZER_ARGS=--min-subtitle-count 36", commands["device:nle_playback"])
        self.assertIn("--require-fresh", commands["device:nle_playback"])
        expected_version, expected_build = current_project_version()
        self.assertEqual(payload["expected_app_version"], expected_version)
        self.assertEqual(payload["expected_app_build"], expected_build)
        self.assertIn(f"--expected-version {expected_version}", commands["device:nle_playback"])
        self.assertIn(f"--expected-build {expected_build}", commands["device:nle_playback"])
        self.assertIn("--require-dense-paired-subtitles", commands["device:nle_playback"])
        self.assertIn("--expected-magnetic-snapping 1", commands["device:nle_playback"])
        self.assertIn("--min-display-fps 119", commands["device:nle_playback"])
        self.assertIn("--min-active-subtitle-projection-reuse-count 100", commands["device:nle_playback"])
        self.assertIn(
            "--max-dense-playback-active-subtitle-syncs-per-boundary 2.0",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c127-active-subtitle-sync-diagnostic-coalescing-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--min-c127-active-subtitle-sync-diagnostic-compact-payload-count 1",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c128-playback-boundary-snapshot-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-hit-count 1",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-hit-ratio 0.95",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-steady-reuse-count 100",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-fast-path-ratio 0.90",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--max-c128-playback-boundary-snapshot-miss-count 5",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-boundary-count 6",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--max-c128-playback-boundary-snapshot-lookup-ms 8",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c129-playback-deferral-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn("--require-observer-source-bound", commands["device:nle_playback"])
        self.assertIn("--require-display-observer-decoupled", commands["device:nle_playback"])
        self.assertIn("--max-frame-drop-count 0", commands["device:nle_playback"])
        self.assertIn("--max-playback-cache-rebuild-events 0", commands["device:nle_playback"])
        self.assertIn("--max-swiftui-publish-events 0", commands["device:nle_playback"])
        self.assertIn("--require-c103-visible-range-filtering-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c104-retained-render-packet-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c105-text-layout-measurement-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c106-overlay-ownership-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c107-diagnostics-io-budget-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c107b-publish-coalescing-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c120-viewport-overdraw-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c121-viewport-layer-clipping-evidence", commands["device:nle_playback"])
        self.assertIn(
            "--require-c122-static-canvas-paint-cache-attribution-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c123-viewport-static-canvas-surface-pruning-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c124-viewport-static-text-surface-pruning-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c125-viewport-static-text-source-pruning-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn("--require-boundary-stress-gate", commands["device:nle_playback"])
        self.assertIn("--max-boundary-stress-tick-skip-burst 70", commands["device:nle_playback"])
        self.assertIn(
            "--max-boundary-stress-playback-position-publish-count 24",
            commands["device:nle_playback"],
        )
        self.assertIn("--max-boundary-stress-cpu-p95 65", commands["device:nle_playback"])
        self.assertIn("--max-c107b-playhead-widget-rate 15", commands["device:nle_playback"])
        self.assertIn("--max-c107b-active-subtitle-sync-rate 6", commands["device:nle_playback"])
        self.assertIn("--require-c108-boundary-transaction-evidence", commands["device:nle_playback"])
        self.assertIn("--c108-boundary-window-ms 1000", commands["device:nle_playback"])
        self.assertIn("--min-c108-boundary-correlation-ratio 0.6", commands["device:nle_playback"])
        self.assertIn("--max-c108-boundary-swiftui-publish-events 0", commands["device:nle_playback"])
        self.assertIn("--require-c109-boundary-reducer-evidence", commands["device:nle_playback"])
        self.assertIn("--max-c109-boundary-playback-position-publish-count 32", commands["device:nle_playback"])
        self.assertIn("--max-c109-boundary-tick-skip-burst 40", commands["device:nle_playback"])
        self.assertIn("--require-c110-localized-boundary-visual-transaction-evidence", commands["device:nle_playback"])
        self.assertIn("--min-c110-boundary-localized-transaction-ratio 0.6", commands["device:nle_playback"])
        self.assertIn("--max-c110-boundary-whole-surface-invalidation-count 0", commands["device:nle_playback"])
        self.assertIn("--max-c110-boundary-localized-cell-update-count 2", commands["device:nle_playback"])
        self.assertIn("--require-c111-root-active-subtitle-suppression-evidence", commands["device:nle_playback"])
        self.assertIn("--min-c111-boundary-near-visual-transaction-ratio 0.6", commands["device:nle_playback"])
        self.assertIn("--max-c111-boundary-root-active-subtitle-publish-count 0", commands["device:nle_playback"])
        self.assertIn("--max-c111-localized-playback-bus-event-count 1", commands["device:nle_playback"])
        self.assertIn("--max-c111-snap-tick-budget-ms 8", commands["device:nle_playback"])
        self.assertIn("--require-c112-boundary-cpu-owner-selection-evidence", commands["device:nle_playback"])
        self.assertIn("--min-c112-boundary-owner-selection-ratio 0.6", commands["device:nle_playback"])
        self.assertIn("--max-c112-boundary-tick-skip-burst 40", commands["device:nle_playback"])
        self.assertIn("--max-c112-boundary-overlay-fanout-count 2", commands["device:nle_playback"])
        self.assertIn("--require-c113-visible-density-primitive-pressure-evidence", commands["device:nle_playback"])
        self.assertIn("--min-c113-boundary-primitive-pressure-ratio 0.6", commands["device:nle_playback"])
        self.assertIn("--max-c113-boundary-primitive-pressure-violation-count 0", commands["device:nle_playback"])
        self.assertIn(
            "--require-c114-dense-subtitle-track-primitive-reducer-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn("--min-c114-boundary-primitive-reducer-ratio 0.6", commands["device:nle_playback"])
        self.assertIn("--max-c114-boundary-primitive-reducer-violation-count 0", commands["device:nle_playback"])
        self.assertIn(
            "--require-c117-boundary-position-publish-reducer-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--min-c117-boundary-position-publish-suppressed-count 1",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--max-c117-boundary-position-publish-sent-count 0",
            commands["device:nle_playback"],
        )
        self.assertIn("--require-c117-render-clock-surface-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c117-compositor-attribution-evidence", commands["device:nle_playback"])

    def test_c105_text_layout_owner_maps_to_nle_playback(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/StyledSubtitleTextView.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["basic_features", "nle_playback"])
        commands = {command["name"]: command["command"] for command in payload["commands"]}
        self.assertIn("--require-c105-text-layout-measurement-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c106-overlay-ownership-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c107-diagnostics-io-budget-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c107b-publish-coalescing-evidence", commands["device:nle_playback"])
        self.assertIn(
            "--max-dense-playback-active-subtitle-syncs-per-boundary 2.0",
            commands["device:nle_playback"],
        )
        self.assertIn("--require-c108-boundary-transaction-evidence", commands["device:nle_playback"])
        self.assertIn("--require-c109-boundary-reducer-evidence", commands["device:nle_playback"])
        self.assertIn(
            "--require-c110-localized-boundary-visual-transaction-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c111-root-active-subtitle-suppression-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c112-boundary-cpu-owner-selection-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c113-visible-density-primitive-pressure-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c114-dense-subtitle-track-primitive-reducer-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c117-boundary-position-publish-reducer-evidence",
            commands["device:nle_playback"],
        )

    def test_boundary_and_playback_sync_owners_map_to_nle_playback(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/Core/Engine/Policy/SubtitleBoundarySnapping.swift",
                "--changed-file",
                "ios/Taption/Core/Engine/Frame/FrameClockSync.swift",
                "--changed-file",
                "ios/Taption/Core/Engine/Sync/PlaybackSubtitleSync.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertIn("nle_playback", payload["selected_plans"])
        commands = {command["name"]: command["command"] for command in payload["commands"]}
        self.assertIn("--require-c108-boundary-transaction-evidence", commands["device:nle_playback"])
        self.assertIn(
            "--max-dense-playback-active-subtitle-syncs-per-boundary 2.0",
            commands["device:nle_playback"],
        )
        self.assertIn("--require-c109-boundary-reducer-evidence", commands["device:nle_playback"])
        self.assertIn(
            "--require-c110-localized-boundary-visual-transaction-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c111-root-active-subtitle-suppression-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c112-boundary-cpu-owner-selection-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c113-visible-density-primitive-pressure-evidence",
            commands["device:nle_playback"],
        )
        self.assertIn(
            "--require-c117-boundary-position-publish-reducer-evidence",
            commands["device:nle_playback"],
        )

    def test_segment_block_owner_maps_to_nle_playback(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/SegmentTimelineBlockView.swift",
                "--changed-file",
                "ios/Taption/UI/Release/TimelineSubtitleSegmentVisuals.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["basic_features", "nle_playback"])

    def test_app_runtime_config_maps_to_basic_features(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/Info.plist",
                "--changed-file",
                "ios/Taption/Core/Common/AppVersion.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["basic_features"])

    def test_playhead_visual_state_owner_uses_common_path(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UX/Common/PlayheadVisualState.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["basic_features", "nle_playback"])

    def test_playback_timeline_and_subtitle_drag_map_to_nle(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift",
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["basic_features", "nle_playback"])

    def test_nle_multiclip_owner_maps_to_nle_playback(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["basic_features", "nle_playback"])

    def test_c104_render_packet_owner_maps_to_nle_and_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/SubtitleFrameTrackView.swift",
                "--changed-file",
                "ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift",
                "--changed-file",
                "ios/Scripts/analyze_device_timeline_log.py",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["basic_features", "nle_playback"])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("playback_nle", groups)
        self.assertIn("validation_infra", groups)

    def test_nle_rehearsal_script_maps_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Scripts/run_nle_timeline_playback_rehearsal.sh",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_nle_text_visible_probe_script_maps_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Scripts/run_nle_text_visible_playback_probe.sh",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_touch_xcui_runner_scripts_map_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh",
                "--changed-file",
                "ios/Scripts/run_touch_keyboard_xcui_device_test.sh",
                "--changed-file",
                "ios/Scripts/run_multitouch_xcui_device_test.sh",
                "--changed-file",
                "ios/Scripts/run_two_finger_slice_xcui_device_test.sh",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_policy_gate_scripts_map_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Scripts/audit_external_ai_subtitle_review_policy.py",
                "--changed-file",
                "ios/Scripts/audit_device_surface_release_scope.py",
                "--changed-file",
                "ios/Scripts/analyze_recognition_backend_alternatives.py",
                "--changed-file",
                "ios/Scripts/run_stt_large_document_picker_repro_beta_plan.sh",
                "--changed-file",
                "ios/Scripts/run_stt_medium_manifest_gate_beta_plan.sh",
                "--changed-file",
                "ios/Scripts/test_audit_external_ai_subtitle_review_policy.py",
                "--changed-file",
                "ios/Scripts/test_audit_device_surface_release_scope.py",
                "--changed-file",
                "ios/Scripts/test_analyze_recognition_backend_alternatives.py",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_offline_noise_reduction_prototype_tests_map_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/TaptionTests/Core/OfflineNoiseReductionPrototypeBridge.h",
                "--changed-file",
                "ios/TaptionTests/Core/OfflineNoiseReductionPrototypeBridge.c",
                "--changed-file",
                "ios/TaptionTests/Core/OfflineNoiseReductionPrototypeBridgeTests.m",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_default_dirty_scan_includes_untracked_files(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            subprocess.run(
                ["git", "init"],
                cwd=root,
                check=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            script_path = root / "ios/Scripts/audit_external_ai_subtitle_review_policy.py"
            script_path.parent.mkdir(parents=True, exist_ok=True)
            script_path.write_text("# untracked proof gate\n", encoding="utf-8")
            manifest = root / "manifest.json"

            result = self.run_script(
                "--repo-root",
                str(root),
                "--dry-run",
                "--manifest-path",
                str(manifest),
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))

        self.assertIn(
            "ios/Scripts/audit_external_ai_subtitle_review_policy.py",
            payload["changed_files"],
        )
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_unmapped_change_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/Unknown/NewSurface.swift",
            )
            self.assertEqual(result.returncode, 5)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["status"], "unmapped_files")
        self.assertEqual(payload["unmapped_files"], ["ios/Taption/Unknown/NewSurface.swift"])

    def test_bottom_menu_presentation_change_selects_visual_chrome_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UX/Release/BottomMenuPresentation.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["basic_features", "device_regression"])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("visible_chrome", groups)

    def test_video_source_status_policy_change_selects_visual_chrome_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UX/Release/VideoSourceStatusDisplayPolicy.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["basic_features", "device_regression"])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("visible_chrome", groups)

    def test_video_source_status_policy_test_change_maps_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/TaptionTests/UX/VideoSourceStatusDisplayPolicyTests.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_device_resource_manager_test_change_maps_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/TaptionTests/Core/DeviceResourceManagerTests.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_video_info_focus_policy_change_selects_editor_workflow(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UX/Release/VideoInfoPopupFocusPolicy.swift",
                "--changed-file",
                "ios/TaptionTests/UX/VideoInfoPopupFocusPolicyTests.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["editor_workflow", "device_regression"])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("editor_workflow", groups)

    def test_subtitle_video_export_runtime_change_selects_export_plans(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift",
                "--changed-file",
                "ios/Taption/Core/Release/Export/AVAssetExportSessionFeasibility.swift",
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["basic_features", "device_regression"])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("subtitle_video_export", groups)

    def test_subtitle_video_export_test_change_maps_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/TaptionTests/Core/Export/AVAssetExportSessionFeasibilityTests.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_validation_evidence_json_maps_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Reports/ValidationEvidence/app_store_url_render_proof_20260702.json",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_documentation_validator_maps_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Scripts/validate_documentation.py",
                "--changed-file",
                "ios/Scripts/test_validate_documentation.py",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)

    def test_speech_policy_references_map_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                ".agents/skills/taption-speech-ai/references/recognition-backend-alternatives.json",
                "--changed-file",
                ".agents/skills/taption-speech-ai/references/model-lifecycle-acceptance.json",
                "--changed-file",
                ".agents/skills/taption-speech-ai/references/whisper-vad-benchmark-gate.json",
                "--changed-file",
                ".agents/skills/taption-speech-ai/references/stt2-regional-model-catalog.json",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)
        self.assertNotIn("recognition_stt", groups)

    def test_speech_skill_contract_still_maps_to_runtime_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                ".agents/skills/taption-speech-ai/SKILL.md",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["selected_plans"], ["speech_recognition", "stt_menu_actions"])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("recognition_stt", groups)

    def test_rnnoise_reference_maps_as_validation_infra(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                ".agents/skills/taption-speech-ai/references/rnnoise-review.md",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("validation_infra", groups)
        self.assertNotIn("localization_help_copy", groups)

    def test_auto_caption_touch_copy_batch_maps_without_unmapped_files(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/UI/Release/ContentViewModel+ImportCorrection.swift",
                "--changed-file",
                "ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift",
                "--changed-file",
                "ios/Taption/Resources/ko.lproj/Localizable.strings",
                "--changed-file",
                "ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift",
                "--changed-file",
                "ios/TaptionTests/UX/TimelineTrackpadGesturePolicyTests.swift",
                "--changed-file",
                "ios/TaptionUITests/TaptionUITests.swift",
                "--changed-file",
                "docs/project_reference/COMPATIBLE_DEVICES.md",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(
            payload["selected_plans"],
            ["basic_features", "editor_workflow", "speech_recognition", "stt_menu_actions", "device_regression"],
        )

    def test_auto_caption_release_copy_docs_map_without_unmapped_files(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md",
                "--changed-file",
                "docs/quality_validation/VALIDATION.md",
                "--changed-file",
                "ios/Taption/Core/Common/Utilities/AppUIStrings.swift",
                "--changed-file",
                "ios/TaptionTests/Core/AppUIStringsTests.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["device_regression"])

    def test_validation_doc_maps_as_planning_only(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "docs/quality_validation/VALIDATION.md",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("planning_docs", groups)

    def test_repository_skill_maps_as_planning_only(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                ".agents/skills/taption-validate-change/SKILL.md",
                "--changed-file",
                ".claude/agents/taption-verify.md",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("planning_docs", groups)


if __name__ == "__main__":
    unittest.main(verbosity=2)
