#!/usr/bin/env python3
from __future__ import annotations

import json
from pathlib import Path
import re
import subprocess
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/run_nle_validation_matrix.sh"


def current_project_version() -> tuple[str, str]:
    text = (REPO_ROOT / "ios/taption.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    version = re.search(r"\bMARKETING_VERSION = ([^;]+);", text)
    build = re.search(r"\bCURRENT_PROJECT_VERSION = ([^;]+);", text)
    assert version is not None
    assert build is not None
    return version.group(1).strip(), build.group(1).strip()


class NLEValidationMatrixRunnerTests(unittest.TestCase):
    def test_script_has_valid_bash_syntax(self) -> None:
        result = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr)

    def test_dry_run_writes_manifest_without_device(self) -> None:
        report_root = REPO_ROOT / "ios/Reports/Logs/nle-validation-matrix-dry-run-test"
        manifest = report_root / "manifest.json"
        if manifest.exists():
            manifest.unlink()
        result = subprocess.run(
            [
                "env",
                "DRY_RUN=1",
                "MATRIX_RUN_ID=nle-validation-matrix-dry-run-test",
                f"REPORT_ROOT={report_root}",
                str(SCRIPT),
            ],
            cwd=REPO_ROOT,
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(manifest.read_text(encoding="utf-8"))
        self.assertTrue(payload["dry_run"])
        self.assertEqual(payload["status"], "planned")
        self.assertGreaterEqual(payload["command_count"], 8)
        names = [record["name"] for record in payload["commands"]]
        self.assertIn("coverage:audit_nle_validation_matrix", names)
        self.assertIn("device:basic_features", names)
        self.assertIn("device:av1_route", names)
        commands = {record["name"]: record["command"] for record in payload["commands"]}
        self.assertIn("STAGE_PAIRED_SUBTITLE=1", commands["device:speech_recognition"])
        self.assertIn("STAGE_PAIRED_SUBTITLE=1", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c107-diagnostics-io-budget-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c107-diagnostics-io-budget-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c107-diagnostics-io-budget-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c107b-publish-coalescing-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c107b-publish-coalescing-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c107b-publish-coalescing-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c108-boundary-transaction-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c108-boundary-transaction-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c108-boundary-transaction-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c109-boundary-reducer-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c109-boundary-reducer-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c109-boundary-reducer-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c110-localized-boundary-visual-transaction-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c110-localized-boundary-visual-transaction-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c110-localized-boundary-visual-transaction-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c111-root-active-subtitle-suppression-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c111-root-active-subtitle-suppression-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c111-root-active-subtitle-suppression-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c112-boundary-cpu-owner-selection-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c112-boundary-cpu-owner-selection-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c112-boundary-cpu-owner-selection-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c114-dense-subtitle-track-primitive-reducer-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c114-dense-subtitle-track-primitive-reducer-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c114-dense-subtitle-track-primitive-reducer-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c117-boundary-position-publish-reducer-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c117-boundary-position-publish-reducer-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c117-boundary-position-publish-reducer-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c120-viewport-overdraw-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c120-viewport-overdraw-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c120-viewport-overdraw-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c121-viewport-layer-clipping-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c121-viewport-layer-clipping-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c121-viewport-layer-clipping-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c122-static-canvas-paint-cache-attribution-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c122-static-canvas-paint-cache-attribution-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c122-static-canvas-paint-cache-attribution-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c123-viewport-static-canvas-surface-pruning-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c123-viewport-static-canvas-surface-pruning-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c123-viewport-static-canvas-surface-pruning-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c124-viewport-static-text-surface-pruning-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c124-viewport-static-text-surface-pruning-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c124-viewport-static-text-surface-pruning-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c125-viewport-static-text-source-pruning-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c125-viewport-static-text-source-pruning-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c125-viewport-static-text-source-pruning-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c128-playback-boundary-snapshot-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c128-playback-boundary-snapshot-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c128-playback-boundary-snapshot-evidence", commands["device:stt_menu_actions"])
        self.assertNotIn("--require-c129-playback-deferral-evidence", commands["device:basic_features"])
        self.assertNotIn("--require-c129-playback-deferral-evidence", commands["device:speech_recognition"])
        self.assertNotIn("--require-c129-playback-deferral-evidence", commands["device:stt_menu_actions"])
        self.assertIn("device:nle_playback_snap_on", commands)
        self.assertIn("device:nle_playback_snap_off", commands)
        self.assertIn("FORCE_MAGNET_SNAPPING=1", commands["device:nle_playback_snap_on"])
        self.assertIn("FORCE_MAGNET_SNAPPING=0", commands["device:nle_playback_snap_off"])
        self.assertIn("STAGE_DENSE_SUBTITLE=1", commands["device:nle_playback_snap_on"])
        self.assertIn("BETA_ANALYZER_ARGS=--min-subtitle-count 36", commands["device:nle_playback_snap_on"])
        expected_version, expected_build = current_project_version()
        self.assertIn(f"--expected-version {expected_version}", commands["device:nle_playback_snap_on"])
        self.assertIn(f"--expected-build {expected_build}", commands["device:nle_playback_snap_on"])
        self.assertIn(f"--expected-version {expected_version}", commands["device:nle_playback_snap_off"])
        self.assertIn(f"--expected-build {expected_build}", commands["device:nle_playback_snap_off"])
        self.assertIn("--require-dense-paired-subtitles", commands["device:nle_playback_snap_on"])
        self.assertIn("--expected-magnetic-snapping 1", commands["device:nle_playback_snap_on"])
        self.assertIn("--expected-magnetic-snapping 0", commands["device:nle_playback_snap_off"])
        self.assertIn(
            "--min-active-subtitle-projection-reuse-count 100",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-dense-playback-active-subtitle-syncs-per-boundary 2.0",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c127-active-subtitle-sync-diagnostic-coalescing-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c127-active-subtitle-sync-diagnostic-compact-payload-count 1",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c128-playback-boundary-snapshot-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-hit-count 1",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-hit-ratio 0.95",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-steady-reuse-count 100",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-fast-path-ratio 0.90",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c128-playback-boundary-snapshot-miss-count 5",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-boundary-count 6",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c128-playback-boundary-snapshot-lookup-ms 8",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c129-playback-deferral-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-active-subtitle-projection-reuse-count 100",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--max-dense-playback-active-subtitle-syncs-per-boundary 2.0",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c127-active-subtitle-sync-diagnostic-coalescing-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--min-c127-active-subtitle-sync-diagnostic-compact-payload-count 1",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c128-playback-boundary-snapshot-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-hit-count 1",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-hit-ratio 0.95",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-steady-reuse-count 100",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-fast-path-ratio 0.90",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--max-c128-playback-boundary-snapshot-miss-count 5",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-boundary-count 6",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--max-c128-playback-boundary-snapshot-lookup-ms 8",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c129-playback-deferral-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c103-visible-range-filtering-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c104-retained-render-packet-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c105-text-layout-measurement-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c106-overlay-ownership-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c107-diagnostics-io-budget-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c107b-publish-coalescing-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c107b-playhead-widget-rate 15",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c107b-active-subtitle-sync-rate 6",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c108-boundary-transaction-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--c108-boundary-window-ms 1000",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c108-boundary-swiftui-publish-events 0",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c109-boundary-reducer-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c109-boundary-playback-position-publish-count 32",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c109-boundary-tick-skip-burst 40",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c110-localized-boundary-visual-transaction-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c110-boundary-localized-transaction-ratio 0.6",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c110-boundary-whole-surface-invalidation-count 0",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c110-boundary-localized-cell-update-count 2",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c111-root-active-subtitle-suppression-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c111-boundary-near-visual-transaction-ratio 0.6",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c111-boundary-root-active-subtitle-publish-count 0",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c111-localized-playback-bus-event-count 1",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c111-snap-tick-budget-ms 8",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c112-boundary-cpu-owner-selection-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c112-boundary-owner-selection-ratio 0.6",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c112-boundary-tick-skip-burst 40",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c112-boundary-overlay-fanout-count 2",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c113-visible-density-primitive-pressure-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c114-dense-subtitle-track-primitive-reducer-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c114-boundary-primitive-reducer-ratio 0.6",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c114-boundary-primitive-reducer-violation-count 0",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c117-boundary-position-publish-reducer-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c117-boundary-position-publish-suppressed-count 1",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-c117-boundary-position-publish-sent-count 0",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c117-render-clock-surface-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c117-compositor-attribution-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c120-viewport-overdraw-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c121-viewport-layer-clipping-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c122-static-canvas-paint-cache-attribution-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c123-viewport-static-canvas-surface-pruning-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c124-viewport-static-text-surface-pruning-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c125-viewport-static-text-source-pruning-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c132-retained-visible-window-layout-cache-evidence",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--min-c132-playback-retained-visible-window-layout-cache-hit-count 1",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-boundary-stress-gate",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-boundary-stress-tick-skip-burst 70",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-boundary-stress-playback-position-publish-count 24",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--max-boundary-stress-cpu-p95 65",
            commands["device:nle_playback_snap_on"],
        )
        self.assertIn(
            "--require-c103-visible-range-filtering-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c104-retained-render-packet-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c105-text-layout-measurement-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c106-overlay-ownership-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c107-diagnostics-io-budget-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c107b-publish-coalescing-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c120-viewport-overdraw-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c121-viewport-layer-clipping-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c122-static-canvas-paint-cache-attribution-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c123-viewport-static-canvas-surface-pruning-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c124-viewport-static-text-surface-pruning-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c125-viewport-static-text-source-pruning-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c132-retained-visible-window-layout-cache-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--min-c132-playback-retained-visible-window-layout-cache-hit-count 1",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-boundary-stress-gate",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--max-boundary-stress-cpu-p95 65",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c108-boundary-transaction-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c109-boundary-reducer-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c110-localized-boundary-visual-transaction-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c111-root-active-subtitle-suppression-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--min-c111-boundary-near-visual-transaction-ratio 0.6",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--max-c111-localized-playback-bus-event-count 1",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--max-c111-snap-tick-budget-ms 8",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c112-boundary-cpu-owner-selection-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--max-c112-boundary-tick-skip-burst 40",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c113-visible-density-primitive-pressure-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c114-dense-subtitle-track-primitive-reducer-evidence",
            commands["device:nle_playback_snap_off"],
        )
        self.assertIn(
            "--require-c117-boundary-position-publish-reducer-evidence",
            commands["device:nle_playback_snap_off"],
        )

    def test_device_plan_filter_runs_only_requested_nle_playback_steps(self) -> None:
        report_root = REPO_ROOT / "ios/Reports/Logs/nle-validation-matrix-nle-only-dry-run-test"
        manifest = report_root / "manifest.json"
        if manifest.exists():
            manifest.unlink()
        result = subprocess.run(
            [
                "env",
                "DRY_RUN=1",
                "RUN_DEVICE_VALIDATION=1",
                "DEVICE_ID=test-device",
                "RUN_DEVICE_PLANS=nle_playback",
                "MATRIX_RUN_ID=nle-validation-matrix-nle-only-dry-run-test",
                f"REPORT_ROOT={report_root}",
                str(SCRIPT),
            ],
            cwd=REPO_ROOT,
            check=False,
            text=True,
            capture_output=True,
        )

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(manifest.read_text(encoding="utf-8"))
        commands = {record["name"]: record for record in payload["commands"]}
        self.assertEqual(commands["device:basic_features"]["status"], "skipped")
        self.assertEqual(commands["device:editor_workflow"]["status"], "skipped")
        self.assertEqual(commands["device:speech_recognition"]["status"], "skipped")
        self.assertEqual(commands["device:stt_menu_actions"]["status"], "skipped")
        self.assertEqual(commands["device:nle_playback_snap_on"]["status"], "dry_run")
        self.assertEqual(commands["device:nle_playback_snap_off"]["status"], "dry_run")
        self.assertIn(
            "--require-boundary-stress-gate",
            commands["device:nle_playback_snap_off"]["command"],
        )
        self.assertIn(
            "--max-dense-playback-active-subtitle-syncs-per-boundary 2.0",
            commands["device:nle_playback_snap_off"]["command"],
        )
        self.assertIn(
            "--require-c128-playback-boundary-snapshot-evidence",
            commands["device:nle_playback_snap_off"]["command"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-fast-path-ratio 0.90",
            commands["device:nle_playback_snap_off"]["command"],
        )
        self.assertIn(
            "--min-c128-playback-boundary-snapshot-boundary-count 6",
            commands["device:nle_playback_snap_off"]["command"],
        )
        self.assertIn(
            "--require-c129-playback-deferral-evidence",
            commands["device:nle_playback_snap_off"]["command"],
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
