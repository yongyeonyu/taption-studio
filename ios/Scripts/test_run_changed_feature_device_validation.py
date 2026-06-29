#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("run_changed_feature_device_validation.py")
SHELL_SCRIPT = Path(__file__).with_name("run_changed_feature_device_validation.sh")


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
        self.assertIn("--expected-version 01.00.45", commands["device:nle_playback"])
        self.assertIn("--expected-build 101", commands["device:nle_playback"])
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
        self.assertIn("--max-boundary-stress-tick-skip-burst 90", commands["device:nle_playback"])
        self.assertIn(
            "--max-boundary-stress-playback-position-publish-count 32",
            commands["device:nle_playback"],
        )
        self.assertIn("--max-boundary-stress-cpu-p95 80", commands["device:nle_playback"])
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
                "ios/Taption/UX/Release/SubtitleBoundarySnapping.swift",
                "--changed-file",
                "ios/Taption/UX/Release/FrameClockSync.swift",
                "--changed-file",
                "ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift",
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

    def test_info_plist_runtime_config_maps_to_basic_features(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "ios/Taption/Info.plist",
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
                "docs/quality_validation/test_result.md",
                "--changed-file",
                "ios/Taption/Core/Common/Utilities/AppUIStrings.swift",
                "--changed-file",
                "ios/TaptionTests/Core/AppUIStringsTests.swift",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], ["device_regression"])

    def test_quality_test_case_doc_maps_as_planning_only(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            manifest = Path(temp) / "manifest.json"
            result = self.run_script(
                "--dry-run",
                "--manifest-path",
                str(manifest),
                "--changed-file",
                "docs/quality_validation/test_case.md",
            )
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertEqual(payload["unmapped_files"], [])
        self.assertEqual(payload["selected_plans"], [])
        groups = [group["group"] for group in payload["matched_groups"]]
        self.assertIn("planning_docs", groups)


if __name__ == "__main__":
    unittest.main(verbosity=2)
