#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("audit_nle_validation_matrix.py")
REPO_ROOT = Path(__file__).resolve().parents[2]


class NLEValidationMatrixAuditTests(unittest.TestCase):
    def run_script(self, repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def write_file(self, root: Path, relative_path: str, text: str = "") -> None:
        path = root / relative_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def write_fixture_repo(self, root: Path) -> None:
        self.write_file(
            root,
            "docs/validation_evidence/nle_owner_seams.json",
            json.dumps(
                {
                    "owners": [{"owner": owner} for owner in [
                        "MediaSessionOwner",
                        "PlaybackClockOwner",
                        "TimelineRenderSurfaceOwner",
                        "TimelineInteractionOwner",
                        "TimelineDocumentOwner",
                        "EditorCommandOwner",
                        "TextFocusOwner",
                        "ExportRenderOwner",
                        "DiagnosticsOwner",
                        "MediaCodecRouteOwner",
                    ]],
                    "open_owner_gaps": [],
                }
            ),
        )
        self.write_file(
            root,
            "ios/Taption/test/BetaDeviceTestRunner.swift",
            """
case basicFeatures = "basic_features"
case deviceRegression = "device_regression"
case editorWorkflow = "editor_workflow"
case nlePlayback = "nle_playback"
case speechRecognition = "speech_recognition"
case sttMenuActions = "stt_menu_actions"
case av1Route = "av1_route"
case av1CancelCleanup = "av1_cancel_cleanup"
"video_load" "frame_display" "playhead_seek" "global_canvas_navigation"
"playback_start" "playback_stop" "edit_mode_probe" "subtitle_segment_boundary_adjustment"
label: "basic_video_loaded"
label: "basic_playback_stopped"
label: "basic_edit_mode"
beta_device_test_blocking_surfaces_resolved
launch_interstitial_blocking import_repair_prompt_present speaker_save_prompt_present
performEditorWorkflowBetaDeviceTest boundary_resize segment_move
label: "editor_boundary_resize"
label: "editor_segment_move"
beta_device_test_editor_workflow_completed
whisper_model_action whisper_disk_cleanup_verified stt_menu_generated_subtitle_cyan
""",
        )
        self.write_file(
            root,
            "ios/Scripts/audit_nle_real_device_visual_proof.py",
            "segment_fill_border playhead_tail resize_dashed_preview move_guide arrow_diamond_handles keyboard_focus_edit_mode",
        )
        self.write_file(root, "ios/Scripts/build_nle_real_device_visual_evidence.py")
        self.write_file(
            root,
            "ios/TaptionUITests/TaptionUITests.swift",
            """
testLandscapeTimelineEditInteractionSmokeKeepsKeyboardForCursorDiamondAndRapidNext
testTimelineInlineEditPlaybackKeepsLiveTextInputOwnerStableAcrossBoundaries
testTimelineRenderingBenchmarkVariants
testLaunchPerformance
""",
        )
        self.write_file(
            root,
            "ios/TaptionUITests/PlayheadSnapInteractionUITests.swift",
            """
testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail
testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail
""",
        )
        self.write_file(
            root,
            "ios/Scripts/analyze_device_timeline_log.py",
            "--min-display-fps --max-cpu-p95 --require-frame-drop-evidence --max-frame-drop-count --require-cache-rebuild-counter-evidence --require-swiftui-publish-counter-evidence playback_sample_count render_packet_sample_count visible_segment_p95",
        )
        self.write_file(
            root,
            "ios/Scripts/run_beta_device_test.sh",
            "ANALYZE_NLE_TIMELINE_LOG automation-latest.jsonl automation-input.jsonl device-terminate-status.txt TERMINATE_AFTER_TEST",
        )
        self.write_file(root, "ios/Scripts/run_nle_timeline_playback_rehearsal.sh")
        for path in [
            "ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift",
            "ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift",
            "ios/Taption/Core/Release/Speech/Whisper/WhisperDeviceProofRunner.swift",
            "ios/TaptionTests/Core/Speech/WhisperRecognitionSkeletonTests.swift",
            "ios/Scripts/run_whisper_progressive_device_proof.sh",
            "ios/Scripts/run_whisper_small_model_proof_gate.sh",
            "ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift",
            "ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift",
            "ios/Taption/UI/Release/ContentViewModel+WhisperDeviceProof.swift",
            "ios/Taption/Core/Codecs/CodecRoutePlanner.swift",
            "ios/Taption/Core/Codecs/MediaCodecRouteOwner.swift",
            "ios/TaptionTests/Core/MediaCodecRouteOwnerTests.swift",
            "docs/validation_evidence/software_codec_av1_real_device_route_proof.json",
            "docs/validation_evidence/software_codec_av1_cancellation_cleanup_proof.json",
            "docs/validation_evidence/software_codec_av1_90s_soak_proof.json",
            "ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh",
            "ios/Scripts/run_nle_goal_protocol_preflight.sh",
            "ios/Scripts/audit_nle_goal_completion.py",
        ]:
            self.write_file(root, path, "MediaCodecRoutePlanner.firstReleaseRouteDefinitions av1_to_hevc RUN_GENERIC_BUILD=1 RUN_TIMELINE_REHEARSAL=1 RUN_AV1_REHEARSAL=1 RUN_UI_DRIFT full_non_device_goal_rehearsal")
        self.write_file(
            root,
            "docs/planning_queue/ACTION_ITEMS.md",
            "MediaCodecRoutePlanner.firstReleaseRouteDefinitions av1_to_hevc",
        )
        self.write_file(
            root,
            "docs/validation_evidence/software_codec_release_gate.json",
            json.dumps({"real_device_proof": {"status": "pass"}}),
        )
        self.write_file(root, "docs/speech_stt/Whisper_STT.md")

    def test_fixture_repo_is_covered(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)

            result = self.run_script(root, "--require-covered")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "covered")
        self.assertEqual(payload["summary"]["missing_count"], 0)

    def test_missing_basic_assertion_fails_required_coverage(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            runner = root / "ios/Taption/test/BetaDeviceTestRunner.swift"
            runner.write_text(
                runner.read_text(encoding="utf-8").replace('"frame_display"', ""),
                encoding="utf-8",
            )

            result = self.run_script(root, "--require-covered")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "missing")
        self.assertIn("basic_feature_beta_device_coverage", payload["summary"]["missing_item_ids"])

    def test_current_repo_validation_matrix_reports_known_open_device_gaps(self) -> None:
        result = self.run_script(REPO_ROOT, "--require-covered")

        self.assertEqual(result.returncode, 5, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "missing")
        self.assertIn(
            "basic_feature_beta_device_coverage",
            payload["summary"]["missing_item_ids"],
        )
        self.assertIn(
            "subtitle_edit_workflow_coverage",
            payload["summary"]["missing_item_ids"],
        )
        self.assertIn(
            "av1_codec_route_validation_coverage",
            payload["summary"]["missing_item_ids"],
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
