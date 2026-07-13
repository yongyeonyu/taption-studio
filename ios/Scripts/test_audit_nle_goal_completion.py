#!/usr/bin/env python3
from __future__ import annotations

import json
import os
import subprocess
import tempfile
import unittest
import hashlib
from pathlib import Path


SCRIPT = Path(__file__).with_name("audit_nle_goal_completion.py")


class NLEGoalCompletionAuditTests(unittest.TestCase):
    def run_script(self, repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(SCRIPT), "--repo-root", str(repo_root), *args],
            check=False,
            text=True,
            capture_output=True,
        )

    def git(self, repo_root: Path, *args: str) -> str:
        completed = subprocess.run(
            ["git", "-C", str(repo_root), *args],
            check=True,
            text=True,
            capture_output=True,
        )
        return completed.stdout.strip()

    def commit_all(self, repo_root: Path, message: str) -> str:
        self.git(repo_root, "add", ".")
        self.git(repo_root, "commit", "-m", message)
        return self.git(repo_root, "rev-parse", "HEAD")

    def initialize_fixture_git_repo(self, repo_root: Path) -> str:
        self.git(repo_root, "init")
        self.git(repo_root, "config", "user.email", "taption-tests@example.com")
        self.git(repo_root, "config", "user.name", "Taption Tests")
        return self.commit_all(repo_root, "base")

    def add_manifest_proof_hashes(self, manifest_path: Path) -> None:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        proof_files = {}
        for key in [
            "preflight_log",
            "generic_build_log",
            "timeline_suite_manifest",
            "av1_rehearsal_manifest",
        ]:
            path = Path(manifest[key])
            proof_files[key] = {
                "path": str(path),
                "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                "size_bytes": path.stat().st_size,
            }
        manifest["proof_files"] = proof_files
        manifest_path.write_text(json.dumps(manifest), encoding="utf-8")

    def write_device_launch_logs(self, root: Path, git_sha: str, launch_text: str) -> None:
        logs = root / "ios/Reports/Logs"
        logs.mkdir(parents=True, exist_ok=True)
        (logs / "nle-c63-ipad-device-build.log.json").write_text(
            json.dumps(
                {
                    "exit_status": 0,
                    "git_sha": git_sha,
                    "destination": "platform=iOS,id=fixture-ipad",
                }
            ),
            encoding="utf-8",
        )
        (logs / "device-install.log").write_text(
            "App installed:\n• bundleID: com.taption.app\n",
            encoding="utf-8",
        )
        (logs / "device-launch.log").write_text(launch_text, encoding="utf-8")

    def write_passing_visual_proof(self, root: Path, git_sha: str) -> None:
        evidence_dir = root / "docs/validation_evidence"
        logs = root / "ios/Reports/Logs"
        evidence_dir.mkdir(parents=True, exist_ok=True)
        logs.mkdir(parents=True, exist_ok=True)
        screenshot = evidence_dir / "connected-device-visual-proof.png"
        analysis = evidence_dir / "connected-device-visual-analysis.json"
        runtime_log = logs / "connected-device-runtime.log"
        manifest = logs / "connected-device-proof-manifest.json"
        termination = logs / "connected-device-terminate-status.txt"
        screenshot.write_bytes(b"fixture screenshot")
        analysis.write_text('{"status":"pass"}\n', encoding="utf-8")
        runtime_log.write_text("runtime proof log\n", encoding="utf-8")
        manifest.write_text('{"status":"pass"}\n', encoding="utf-8")
        termination.write_text("status=terminated\n", encoding="utf-8")
        scenario = {
            "status": "pass",
            "capture_source": "connected_device",
            "screenshot_ref": str(screenshot),
            "screenshot_sha256": hashlib.sha256(screenshot.read_bytes()).hexdigest(),
            "analysis_ref": str(analysis),
            "analysis_sha256": hashlib.sha256(analysis.read_bytes()).hexdigest(),
            "reviewer": "Dex",
            "notes": "fixture connected-device visual proof",
        }
        (evidence_dir / "nle_real_device_visual_proof.json").write_text(
            json.dumps(
                {
                    "schema_version": 1,
                    "status": "pass",
                    "is_real_device_proof": True,
                    "capture_source": "connected_device",
                    "device_id": "fixture-ipad",
                    "git_sha": git_sha,
                    "real_device_log_ref": str(runtime_log),
                    "real_device_manifest_ref": str(manifest),
                    "termination_status_ref": str(termination),
                    "termination_status_sha256": hashlib.sha256(termination.read_bytes()).hexdigest(),
                    "scenarios": {
                        "segment_fill_border": scenario,
                        "playhead_tail": scenario,
                        "resize_dashed_preview": scenario,
                        "move_guide": scenario,
                        "arrow_diamond_handles": scenario,
                        "keyboard_focus_edit_mode": scenario,
                    },
                }
            ),
            encoding="utf-8",
        )

    def write_passing_av1_device_matrix(
        self,
        root: Path,
        git_sha: str,
        *,
        include_cancel: bool = True,
        manifest_git_sha: str | None = None,
    ) -> None:
        matrix_dir = root / "ios/Reports/NLEValidationMatrix/current-av1-device"
        route_report = root / "ios/Reports/BetaDeviceTest/current-av1-route"
        cancel_report = root / "ios/Reports/BetaDeviceTest/current-av1-cancel"
        for path in [matrix_dir, route_report, cancel_report]:
            path.mkdir(parents=True, exist_ok=True)

        def write_report(report_dir: Path, log_name: str, records: list[dict[str, object]]) -> None:
            log_path = report_dir / log_name
            log_path.write_text(
                "\n".join(json.dumps(record) for record in records) + "\n",
                encoding="utf-8",
            )
            (report_dir / "beta-device-test-analysis.json").write_text(
                json.dumps(
                    {
                        "failures": [],
                        "assertion_failure_count": 0,
                        "workflow_failure_count": 0,
                        "visual_snapshot_failure_count": 0,
                        "completed_status": "ok",
                        "log": str(log_path),
                    }
                ),
                encoding="utf-8",
            )

        write_report(
            route_report,
            "beta-device-test-av1_route.jsonl",
            [
                {
                    "event": "beta_device_test_assertion",
                    "assertion": "av1_transcode_completed",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_assertion",
                    "assertion": "av1_output_codec_hevc",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_assertion",
                    "assertion": "av1_output_loaded_for_editing",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_assertion",
                    "assertion": "av1_output_artifact_copied",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                    "workflow": "av1_route",
                    "codec_route_source_codec": "av1",
                    "codec_route_output_codec": "hevc",
                    "codec_route_support": "implemented",
                    "codec_route_execution_kind": "mixed",
                    "player_ready": True,
                    "thermal_state_end": "nominal",
                },
            ],
        )
        write_report(
            cancel_report,
            "beta-device-test-av1_cancel_cleanup.jsonl",
            [
                {
                    "event": "beta_device_test_assertion",
                    "assertion": "av1_transcode_started_before_cancel",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_assertion",
                    "assertion": "av1_cancel_state_cleared",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_assertion",
                    "assertion": "av1_cancel_output_removed",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_assertion",
                    "assertion": "av1_cancel_temp_cleanup",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_assertion",
                    "assertion": "av1_cancel_did_not_load_output",
                    "status": "ok",
                },
                {
                    "event": "beta_device_test_completed",
                    "status": "ok",
                    "workflow": "av1_cancel_cleanup",
                    "codec_route_source_codec": "av1",
                    "codec_route_output_codec": "hevc",
                    "new_temp_file_count_after_cancel": 0,
                    "thermal_state_end": "nominal",
                },
            ],
        )

        commands = [
            {
                "name": "device:av1_route",
                "required": True,
                "status": "passed",
                "exit_code": 0,
                "command": (
                    f"RUN_ID=current-av1-route TEST_PLAN=av1_route REPORT_DIR={route_report} "
                    "PROOF_LOG_FILENAME=beta-device-test-av1_route.jsonl Scripts/run_beta_device_test.sh"
                ),
            },
        ]
        if include_cancel:
            commands.append(
                {
                    "name": "device:av1_cancel_cleanup",
                    "required": True,
                    "status": "passed",
                    "exit_code": 0,
                    "command": (
                        f"RUN_ID=current-av1-cancel TEST_PLAN=av1_cancel_cleanup REPORT_DIR={cancel_report} "
                        "PROOF_LOG_FILENAME=beta-device-test-av1_cancel_cleanup.jsonl Scripts/run_beta_device_test.sh"
                    ),
                }
            )
        (matrix_dir / "manifest.json").write_text(
            json.dumps(
                {
                    "schema_version": 1,
                    "status": "passed",
                    "git_sha": manifest_git_sha or git_sha,
                    "run_id": "current-av1-device",
                    "commands": commands,
                }
            ),
            encoding="utf-8",
        )

    def write_fixture_repo(self, root: Path) -> None:
        docs = root / "docs"
        docs_nle = docs / "nle_engine"
        planning_queue = docs / "planning_queue"
        quality_validation = docs / "quality_validation"
        validation_evidence = docs / "validation_evidence"
        scripts = root / "ios/Scripts"
        logs = root / "ios/Reports/Logs"
        code = root / "ios/Taption/Core/Codecs"
        release_media = root / "ios/Taption/Core/Release/Media"
        ui = root / "ios/Taption/UI/Release"
        ux_release = root / "ios/Taption/UX/Release"
        playback_sync = root / "ios/Taption/UX/Common/PlaybackSync"
        ux_tests = root / "ios/TaptionTests/UX"
        for path in [
            docs,
            docs_nle,
            planning_queue,
            quality_validation,
            validation_evidence,
            scripts,
            logs,
            code,
            release_media,
            ui,
            ux_release,
            playback_sync,
            ux_tests,
        ]:
            path.mkdir(parents=True, exist_ok=True)

        (docs_nle / "NLE_C43_FULL_NON_DEVICE_GOAL_REHEARSAL_RUNNER_CHECKPOINT_20260626.md").write_text(
            "# C43\n",
            encoding="utf-8",
        )
        (docs_nle / "NLE_C47_AGENT_OUTPUT_CLASSIFICATION_SWEEP_CHECKPOINT_20260626.md").write_text(
            "# C47\n",
            encoding="utf-8",
        )
        (docs_nle / "NLE_C21_DEVICE_PROOF_UNAVAILABLE_CHECKPOINT_20260626.md").write_text(
            "# C21\n",
            encoding="utf-8",
        )
        (docs_nle / "NLE_GOAL_PROTOCOL.md").write_text(
            "active subtitle lookup\ncompatibility output\n",
            encoding="utf-8",
        )
        (docs_nle / "NLE_EXECUTION_PROTOCOL.md").write_text(
            "C14\nC20\n수정채택\nDo not describe that path as direct original-AV1\n",
            encoding="utf-8",
        )
        (docs_nle / "optimize.md").write_text("", encoding="utf-8")
        (planning_queue / "ACTION_ITEMS.md").write_text(
            "Pin `dav1d 1.5.2` as a standalone BSD-2-Clause\n"
            "현재 AV1 release path는 direct original-AV1 editor playback이 아니라\n",
            encoding="utf-8",
        )
        (planning_queue / "lesson_n_learned.md").write_text(
            "현재 release path는 AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing이다\n",
            encoding="utf-8",
        )
        (quality_validation / "test_result.md").write_text("", encoding="utf-8")
        (code / "MediaCodecRouteOwner.swift").write_text("enum MediaCodecRouteOwner {}\n", encoding="utf-8")
        (release_media / "AV1ReaderWriterHEVCTranscoder.swift").write_text(
            "let codec = AVVideoCodecType.hevc\n",
            encoding="utf-8",
        )
        (release_media / "VideoPlaybackCodecRegistration.swift").write_text(
            "AV1 no longer enters a direct playback path\n",
            encoding="utf-8",
        )
        (ui / "ContentViewModel+MediaOpen.swift").write_text(
            "func detectAV1Codec() {}\nfunc presentAV1TranscodingPrompt() {}\n",
            encoding="utf-8",
        )
        (ui / "ContentViewModel+AV1Transcoding.swift").write_text(
            "let playbackURL = outputURL\n"
            "openMedia(from: playbackURL, skipAV1Prompt: true)\n",
            encoding="utf-8",
        )
        (ui / "TimelineViewportCanvas.swift").write_text("struct TimelineFrameXCoordinateCache {}\n", encoding="utf-8")
        (ux_release / "FrameClockSync.swift").write_text(
            """
nonisolated struct FrameClockSegmentIndex {
    let prefixMaxUpperBound: [Int]
    func activeSegmentID(currentFrame: Int) -> UUID? { nil }
    private func upperBound(forLowerBound frame: Int) -> Int { 0 }
}
""",
            encoding="utf-8",
        )
        (playback_sync / "PlaybackSubtitleSync.swift").write_text(
            """
enum PlaybackSubtitleSync {
    static func activeSubtitleID(in index: FrameClockSegmentIndex, currentFrame: Int) -> UUID? {
        index.activeSegmentID(currentFrame: currentFrame)
    }
    static func activeSubtitleProjection(in index: FrameClockSegmentIndex, currentFrame: Int) -> FrameClockSegmentProjection? {
        index.activeSegmentProjection(currentFrame: currentFrame)
    }
    static func activeSubtitleText(in index: FrameClockSegmentIndex, activeSubtitleID: UUID?) -> String {
        index.segment(id: activeSubtitleID)
    }
}
""",
            encoding="utf-8",
        )
        (ui / "ContentViewModel.swift").write_text(
            """
struct ContentViewModel {
    struct TimelineCache {
        let displayedSubtitleFrameIndex: FrameClockSegmentIndex
        let timelineSubtitleFrameIndex: FrameClockSegmentIndex
    }
    let cache = TimelineCache(
        displayedSubtitleFrameIndex: FrameClockSegmentIndex(),
        timelineSubtitleFrameIndex: FrameClockSegmentIndex()
    )
}
""",
            encoding="utf-8",
        )
        (ui / "ContentViewModel+Playback.swift").write_text(
            """
extension ContentViewModel {
    func syncPlaybackActiveSubtitleIfNeeded() {
        let timelineState = playbackTimelineStateForActiveSubtitleSync()
        let selectionIndex = timelineState.timelineSubtitleFrameIndex
        _ = playbackActiveSubtitleProjection(
            currentFrame: 0,
            boundarySnapshot: PlaybackBoundarySnapshot(),
            fallbackIndex: selectionIndex
        )
    }

    func playbackActiveSubtitleProjection(
        currentFrame: Int,
        boundarySnapshot: PlaybackBoundarySnapshot,
        fallbackIndex: FrameClockSegmentIndex
    ) {
        _ = PlaybackSubtitleSync.activeSubtitleProjection(in: fallbackIndex, currentFrame: currentFrame)
    }
}
""",
            encoding="utf-8",
        )
        (ux_tests / "PlaybackSubtitleSyncTests.swift").write_text(
            """
struct PlaybackSubtitleSyncTests {
    func frameIndexFindsActiveSubtitleByFrameIncludingSilenceRows() {
        PlaybackSubtitleSync.activeSubtitleID(in: index, currentFrame: 0)
    }
    func frameIndexPreservesLinearSourceOrderForOverlaps() {}
    func playbackFrameWinsOverManualSelectionOnlyWhilePlaying() {
        PlaybackSubtitleSync.resolvedActiveSubtitleID()
    }
}
""",
            encoding="utf-8",
        )
        (scripts / "analyze_device_timeline_log.py").write_text("# analyzer\n", encoding="utf-8")
        (scripts / "audit_av1_current_path.py").write_text(
            """
import json
print(json.dumps({"status": "pass", "failures": []}))
""",
            encoding="utf-8",
        )
        evidence_dir = validation_evidence
        (evidence_dir / "software_codec_release_gate.json").write_text(
            json.dumps(
                {
                    "schema_version": 1,
                    "release_ready_intent": False,
                    "license_notice": {"status": "open", "evidence_refs": []},
                    "binary_size_review": {"status": "open", "evidence_refs": []},
                    "app_store_review": {"status": "open", "evidence_refs": []},
                    "real_device_proof": {"status": "open", "evidence_refs": []},
                }
            ),
            encoding="utf-8",
        )
        required_agent_sources = [
            "Architecture Explorer",
            "Validation Explorer",
            "Playback Explorer",
            "Render/Interaction Explorer",
            "Codec Explorer",
            "QA Evidence Explorer",
            "Device Log Analyst",
            "Euclid",
            "Raman",
            "Turing",
            "Laplace",
            "Tesla",
            "Bacon",
            "Kuhn",
            "C7 Explorer",
            "C7b Owner Lookup",
            "Godel",
            "Poincare",
            "Pasteur",
            "Nash",
            "Sentinel/Jammini AV1 Direct Playback Notes",
            "Hubble",
            "Halley",
            "Socrates",
            "Fermat",
            "Singer",
            "Erdos",
            "Aquinas",
            "Plato",
            "Curie",
            "Popper",
            "Jason",
            "Sartre",
            "Peirce",
            "Helmholtz",
            "Beauvoir",
            "Noether",
            "Chandrasekhar",
            "Cicero",
            "Huygens",
            "Locke",
        ]
        (evidence_dir / "nle_agent_output_classification.json").write_text(
            json.dumps(
                {
                    "schema_version": 1,
                    "classified_outputs": [
                        {
                            "source": source,
                            "classification": "수정채택",
                            "checkpoint": "docs/nle_engine/NLE_C47_AGENT_OUTPUT_CLASSIFICATION_SWEEP_CHECKPOINT_20260626.md",
                            "evidence_refs": [
                                "docs/nle_engine/NLE_C47_AGENT_OUTPUT_CLASSIFICATION_SWEEP_CHECKPOINT_20260626.md"
                            ],
                        }
                        for source in required_agent_sources
                    ],
                    "open_outputs": [],
                }
            ),
            encoding="utf-8",
        )
        required_owner_names = [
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
        ]
        (evidence_dir / "nle_owner_seams.json").write_text(
            json.dumps(
                {
                    "schema_version": 1,
                    "owners": [
                        {
                            "owner": owner,
                            "status": "explicit",
                            "module_refs": [
                                "docs/nle_engine/NLE_C47_AGENT_OUTPUT_CLASSIFICATION_SWEEP_CHECKPOINT_20260626.md"
                            ],
                            "test_refs": [
                                "docs/nle_engine/NLE_C47_AGENT_OUTPUT_CLASSIFICATION_SWEEP_CHECKPOINT_20260626.md"
                            ],
                        }
                        for owner in required_owner_names
                    ],
                    "open_owner_gaps": [],
                }
            ),
            encoding="utf-8",
        )
        (logs / "nle-c43-full-non-device-goal-manifest.json").write_text(
            json.dumps(
                {
                    "git_sha": "fixture-sha",
                    "scope_kind": "full_non_device_goal_rehearsal",
                    "is_real_device_proof": False,
                    "includes_timeline_ui_drift": True,
                    "includes_av1_rehearsal": True,
                    "preflight_log": str(logs / "preflight.log"),
                    "generic_build_log": str(logs / "generic.log"),
                    "timeline_suite_manifest": str(logs / "timeline-suite.json"),
                    "av1_rehearsal_manifest": str(logs / "av1-manifest.json"),
                }
            ),
            encoding="utf-8",
        )
        for proof_path in [
            logs / "preflight.log",
            logs / "generic.log",
            logs / "timeline-suite.json",
            logs / "av1-manifest.json",
        ]:
            proof_path.write_text("proof\n", encoding="utf-8")

    def test_current_shape_remains_partial_without_device_and_release_proof(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            self.add_manifest_proof_hashes(
                root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertGreater(payload["counts"]["unproved"], 0)
        self.assertTrue(payload["non_device_manifest"]["proof_files_exist"])
        self.assertEqual(payload["active_subtitle_lookup"]["status"], "proved")
        self.assertFalse(payload["active_subtitle_lookup"]["missing"])
        self.assertEqual(payload["agent_output_classification"]["status"], "proved")
        self.assertFalse(payload["agent_output_classification"]["missing"])
        self.assertEqual(payload["owner_seams"]["status"], "proved")
        self.assertFalse(payload["owner_seams"]["missing"])
        self.assertEqual(payload["device_launch_precondition"]["status"], "unproved")
        self.assertEqual(payload["real_device_visual_proof"]["status"], "unproved")
        self.assertIn(
            "real-device-visual-proof",
            [item["id"] for item in payload["criteria"] if item["status"] == "unproved"],
        )
        self.assertIn(
            "software-codec-release-gate",
            [item["id"] for item in payload["criteria"] if item["status"] == "unproved"],
        )

    def test_visual_proof_does_not_close_when_device_launch_precondition_is_locked(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.add_manifest_proof_hashes(manifest_path)
            self.write_passing_visual_proof(root, base_sha)
            self.write_device_launch_logs(
                root,
                base_sha,
                "Unable to launch com.taption.app because the device was not, or could not be, unlocked.\n",
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["real_device_visual_proof"]["status"], "proved")
        self.assertEqual(payload["device_launch_precondition"]["status"], "partial")
        self.assertEqual(payload["device_launch_precondition"]["launch_status"], "locked")
        criteria_by_id = {item["id"]: item for item in payload["criteria"]}
        for criterion_id in [
            "real-device-visual-proof",
            "static-dynamic-layer-split",
            "owner-requested-ui-ux-proof",
        ]:
            self.assertNotEqual(criteria_by_id[criterion_id]["status"], "proved")
            self.assertIn(
                "launch_status=locked",
                "\n".join(criteria_by_id[criterion_id]["missing"]),
            )

    def test_keyboard_focus_visual_proof_closes_text_focus_stability(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.add_manifest_proof_hashes(manifest_path)
            self.write_passing_visual_proof(root, base_sha)
            self.write_device_launch_logs(
                root,
                base_sha,
                "Launched application with com.taption.app bundle identifier\n",
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        text_focus = next(
            criterion
            for criterion in payload["criteria"]
            if criterion["id"] == "text-focus-stability"
        )
        self.assertEqual(text_focus["status"], "proved")
        self.assertEqual(text_focus["missing"], [])

    def test_require_complete_fails_when_any_gate_is_partial_or_unproved(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)

            result = self.run_script(root, "--require-complete")

        self.assertEqual(result.returncode, 5)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")

    def test_missing_manifest_proof_file_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            (root / "ios/Reports/Logs/av1-manifest.json").unlink()

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertFalse(payload["non_device_manifest"]["proof_files_exist"])
        self.assertTrue(payload["non_device_manifest"]["missing_proof_files"])

    def test_manifest_proof_file_hash_mismatch_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            self.add_manifest_proof_hashes(manifest_path)
            (root / "ios/Reports/Logs/timeline-suite.json").write_text(
                "tampered\n",
                encoding="utf-8",
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["proof_file_hashes_match"])
        self.assertFalse(manifest["proof_files_exist"] and manifest["proof_file_hashes_match"])
        self.assertTrue(manifest["proof_file_hash_mismatches"])
        static_layer = next(item for item in payload["criteria"] if item["id"] == "static-dynamic-layer-split")
        self.assertEqual(static_layer["status"], "unproved")
        self.assertIn(
            "Selected full non-device manifest proof file hashes do not match",
            "\n".join(static_layer["missing"]),
        )

    def test_manifest_without_proof_file_hash_metadata_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["proof_file_hashes_match"])
        self.assertTrue(manifest["proof_file_metadata_missing"])
        static_layer = next(item for item in payload["criteria"] if item["id"] == "static-dynamic-layer-split")
        self.assertEqual(static_layer["status"], "unproved")
        self.assertIn(
            "Selected full non-device manifest proof file hash metadata is missing",
            "\n".join(static_layer["missing"]),
        )

    def test_manifest_with_partial_proof_file_hash_metadata_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            self.add_manifest_proof_hashes(manifest_path)
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            del manifest["proof_files"]["timeline_suite_manifest"]["sha256"]
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["proof_file_hashes_match"])
        self.assertIn("timeline_suite_manifest.sha256", manifest["proof_file_metadata_missing"])

    def test_manifest_recorded_path_must_match_top_level_path(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            self.add_manifest_proof_hashes(manifest_path)
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            alternate = root / "ios/Reports/Logs/alternate-timeline-suite.json"
            alternate.write_text("alternate proof\n", encoding="utf-8")
            manifest["proof_files"]["timeline_suite_manifest"] = {
                "path": str(alternate),
                "sha256": hashlib.sha256(alternate.read_bytes()).hexdigest(),
                "size_bytes": alternate.stat().st_size,
            }
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["proof_file_hashes_match"])
        self.assertIn("timeline_suite_manifest", manifest["proof_file_path_mismatches"])

    def test_latest_full_non_device_manifest_is_selected_over_stale_c43_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            logs = root / "ios/Reports/Logs"
            fresh_manifest = logs / "nle-goal-full-non-device-manifest.json"
            fresh_manifest.write_text(
                json.dumps(
                    {
                        "git_sha": "fresh-sha",
                        "scope_kind": "full_non_device_goal_rehearsal",
                        "is_real_device_proof": False,
                        "includes_timeline_ui_drift": True,
                        "includes_av1_rehearsal": True,
                        "preflight_log": str(logs / "preflight.log"),
                        "generic_build_log": str(logs / "generic.log"),
                        "timeline_suite_manifest": str(logs / "timeline-suite.json"),
                        "av1_rehearsal_manifest": str(logs / "av1-manifest.json"),
                    }
                ),
                encoding="utf-8",
            )
            c43_manifest = logs / "nle-c43-full-non-device-goal-manifest.json"
            old_time = c43_manifest.stat().st_mtime - 60
            os.utime(c43_manifest, (old_time, old_time))

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["non_device_manifest"]["path"].endswith("nle-goal-full-non-device-manifest.json"))
        self.assertEqual(payload["non_device_manifest"]["git_sha"], "fresh-sha")

    def test_latest_custom_full_non_device_manifest_is_selected(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            logs = root / "ios/Reports/Logs"
            custom_manifest = logs / "nle-c62-full-non-device-refresh-postcommit-retry-manifest.json"
            custom_manifest.write_text(
                json.dumps(
                    {
                        "git_sha": "custom-sha",
                        "scope_kind": "full_non_device_goal_rehearsal",
                        "is_real_device_proof": False,
                        "includes_timeline_ui_drift": True,
                        "includes_av1_rehearsal": True,
                        "preflight_log": str(logs / "preflight.log"),
                        "generic_build_log": str(logs / "generic.log"),
                        "timeline_suite_manifest": str(logs / "timeline-suite.json"),
                        "av1_rehearsal_manifest": str(logs / "av1-manifest.json"),
                    }
                ),
                encoding="utf-8",
            )
            old_manifest = logs / "nle-goal-full-non-device-manifest.json"
            old_manifest.write_text(
                json.dumps(
                    {
                        "git_sha": "old-sha",
                        "scope_kind": "full_non_device_goal_rehearsal",
                        "is_real_device_proof": False,
                        "includes_timeline_ui_drift": True,
                        "includes_av1_rehearsal": True,
                        "preflight_log": str(logs / "preflight.log"),
                        "generic_build_log": str(logs / "generic.log"),
                        "timeline_suite_manifest": str(logs / "timeline-suite.json"),
                        "av1_rehearsal_manifest": str(logs / "av1-manifest.json"),
                    }
                ),
                encoding="utf-8",
            )
            old_time = custom_manifest.stat().st_mtime - 60
            os.utime(old_manifest, (old_time, old_time))

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["non_device_manifest"]["path"].endswith("nle-c62-full-non-device-refresh-postcommit-retry-manifest.json"))
        self.assertEqual(payload["non_device_manifest"]["git_sha"], "custom-sha")

    def test_non_device_manifest_can_remain_scope_compatible_after_docs_only_commits(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.commit_all(root, "record manifest sha")
            (root / "docs/quality_validation/test_result.md").write_text("docs only change\n", encoding="utf-8")
            self.commit_all(root, "docs only")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["git_sha_matches_head"])
        self.assertTrue(manifest["proof_scope_matches_head"])
        self.assertEqual(manifest["proof_scope_status"], "compatible_non_runtime_changes")
        self.assertEqual(manifest["proof_relevant_changes_since_manifest"], [])
        static_layer = next(item for item in payload["criteria"] if item["id"] == "static-dynamic-layer-split")
        self.assertNotIn(
            "Selected full non-device manifest proof scope does not match current HEAD",
            "\n".join(static_layer["missing"]),
        )

    def test_non_device_manifest_is_stale_after_runtime_or_proof_relevant_commits(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.commit_all(root, "record manifest sha")
            runtime_file = root / "ios/Taption/UI/Release/TimelineViewportCanvas.swift"
            runtime_file.write_text("struct TimelineFrameXCoordinateCache { let changed = true }\n", encoding="utf-8")
            self.commit_all(root, "runtime change")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["proof_scope_matches_head"])
        self.assertIn(
            "ios/Taption/UI/Release/TimelineViewportCanvas.swift",
            manifest["proof_relevant_changes_since_manifest"],
        )
        static_layer = next(item for item in payload["criteria"] if item["id"] == "static-dynamic-layer-split")
        self.assertIn(
            "Selected full non-device manifest proof scope does not match current HEAD",
            "\n".join(static_layer["missing"]),
        )

    def test_non_device_manifest_remains_scope_compatible_with_dirty_docs_only_changes(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.commit_all(root, "record manifest sha")
            (root / "docs/quality_validation/test_result.md").write_text("dirty docs only\n", encoding="utf-8")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertTrue(manifest["proof_scope_matches_head"])
        self.assertEqual(manifest["dirty_proof_relevant_changes"], [])

    def test_non_device_manifest_is_stale_with_dirty_runtime_change(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.commit_all(root, "record manifest sha")
            runtime_file = root / "ios/Taption/UI/Release/TimelineViewportCanvas.swift"
            runtime_file.write_text("struct TimelineFrameXCoordinateCache { let dirty = true }\n", encoding="utf-8")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["proof_scope_matches_head"])
        self.assertEqual(manifest["proof_scope_status"], "dirty_relevant_changes")
        self.assertIn(
            "ios/Taption/UI/Release/TimelineViewportCanvas.swift",
            manifest["dirty_proof_relevant_changes"],
        )

    def test_dirty_proof_relevant_changes_are_bucketed_by_owner_lane(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.commit_all(root, "record manifest sha")
            (root / "ios/Taption/UI/Release/TimelineViewportCanvas.swift").write_text(
                "struct TimelineFrameXCoordinateCache { let dirty = true }\n",
                encoding="utf-8",
            )
            (root / "ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift").parent.mkdir(
                parents=True,
                exist_ok=True,
            )
            (root / "ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift").write_text(
                "struct WhisperRecognitionSkeletonDirty {}\n",
                encoding="utf-8",
            )
            (root / "ios/Scripts/test_analyze_device_timeline_log.py").write_text(
                "# dirty validation\n",
                encoding="utf-8",
            )

            result = self.run_script(root, "--summary-only")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        proof_scope = payload["non_device_proof_scope"]
        self.assertEqual(proof_scope["status"], "dirty_relevant_changes")
        self.assertEqual(proof_scope["dirty_proof_relevant_change_count"], 3)
        bucket_counts = {
            item["bucket"]: item["count"]
            for item in proof_scope["dirty_scope_buckets"]
        }
        self.assertEqual(bucket_counts["nle_playback_touch_editor"], 1)
        self.assertEqual(bucket_counts["recognition_stt"], 1)
        self.assertEqual(bucket_counts["validation_infra"], 1)

    def test_non_device_manifest_is_stale_with_untracked_relevant_test_file(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.commit_all(root, "record manifest sha")
            (root / "ios/TaptionTests/UX/NewUntrackedProofTest.swift").write_text(
                "struct NewUntrackedProofTest {}\n",
                encoding="utf-8",
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["proof_scope_matches_head"])
        self.assertIn(
            "ios/TaptionTests/UX/NewUntrackedProofTest.swift",
            manifest["dirty_proof_relevant_changes"],
        )

    def test_non_device_manifest_is_stale_after_runner_dependency_or_fixture_commit(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            scripts = root / "ios/Scripts"
            (scripts / "lib").mkdir(parents=True, exist_ok=True)
            (scripts / "lib/xcode_logging.sh").write_text("echo base\n", encoding="utf-8")
            (scripts / "validate_version.sh").write_text("echo base\n", encoding="utf-8")
            fixture = root / "ios/Reports/Fixtures/sample.json"
            fixture.parent.mkdir(parents=True, exist_ok=True)
            fixture.write_text("base\n", encoding="utf-8")
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.commit_all(root, "record manifest sha")
            (scripts / "lib/xcode_logging.sh").write_text("echo changed\n", encoding="utf-8")
            (scripts / "validate_version.sh").write_text("echo changed\n", encoding="utf-8")
            fixture.write_text("changed\n", encoding="utf-8")
            self.commit_all(root, "runner dependency and fixture change")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["proof_scope_matches_head"])
        self.assertIn("ios/Scripts/lib/xcode_logging.sh", manifest["proof_relevant_changes_since_manifest"])
        self.assertIn("ios/Scripts/validate_version.sh", manifest["proof_relevant_changes_since_manifest"])
        self.assertIn("ios/Reports/Fixtures/sample.json", manifest["proof_relevant_changes_since_manifest"])

    def test_non_device_manifest_with_unknown_sha_is_not_scope_compatible(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = "missing-sha"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        manifest = payload["non_device_manifest"]
        self.assertFalse(manifest["proof_scope_matches_head"])
        self.assertEqual(manifest["proof_scope_status"], "unknown")

    def test_latest_real_device_manifest_is_selected_over_stale_c45_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            logs = root / "ios/Reports/Logs"
            c45_manifest = logs / "nle-c45-real-device-proof-gate-manifest.json"
            c45_manifest.write_text(
                json.dumps(
                    {
                        "git_sha": "stale-device-sha",
                        "status": "unavailable",
                        "is_real_device_proof": False,
                    }
                ),
                encoding="utf-8",
            )
            fresh_manifest = logs / "nle-c50-real-device-proof-refresh-manifest.json"
            fresh_manifest.write_text(
                json.dumps(
                    {
                        "git_sha": "fresh-device-sha",
                        "status": "unavailable",
                        "is_real_device_proof": False,
                        "final_gate": True,
                        "expected_version": "01.00.15",
                        "expected_build": "50",
                    }
                ),
                encoding="utf-8",
            )
            old_time = c45_manifest.stat().st_mtime - 60
            os.utime(c45_manifest, (old_time, old_time))

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["real_device_manifest"]["path"].endswith("nle-c50-real-device-proof-refresh-manifest.json"))
        self.assertEqual(payload["real_device_manifest"]["git_sha"], "fresh-device-sha")
        self.assertTrue(payload["real_device_manifest"]["final_gate"])
        self.assertEqual(payload["real_device_manifest"]["expected_version"], "01.00.15")

    def test_app_container_real_device_log_manifest_is_selected(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            logs = root / "ios/Reports/Logs"
            refresh_manifest = logs / "nle-c64-real-device-proof-refresh-manifest.json"
            refresh_manifest.write_text(
                json.dumps(
                    {
                        "git_sha": "refresh-sha",
                        "status": "unavailable",
                        "is_real_device_proof": False,
                        "final_gate": True,
                        "expected_version": "01.00.15",
                        "expected_build": "50",
                    }
                ),
                encoding="utf-8",
            )
            app_container_manifest = logs / "nle-c65-app-container-real-device-log-manifest.json"
            app_container_manifest.write_text(
                json.dumps(
                    {
                        "git_sha": "app-container-sha",
                        "status": "analysis_failed",
                        "analysis_exit_code": 5,
                        "latest_log": "ios/Reports/Automation/fixture-latest.jsonl",
                        "input_log": "ios/Reports/Automation/fixture-input.jsonl",
                        "is_real_device_proof": False,
                        "final_gate": True,
                        "expected_version": "01.00.15",
                        "expected_build": "50",
                    }
                ),
                encoding="utf-8",
            )
            old_time = refresh_manifest.stat().st_mtime - 60
            os.utime(refresh_manifest, (old_time, old_time))

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["real_device_manifest"]["path"].endswith("nle-c65-app-container-real-device-log-manifest.json"))
        self.assertEqual(payload["real_device_manifest"]["status"], "analysis_failed")
        self.assertEqual(payload["real_device_manifest"]["analysis_exit_code"], 5)
        self.assertEqual(payload["real_device_manifest"]["latest_log"], "ios/Reports/Automation/fixture-latest.jsonl")
        decoupling = next(
            criterion
            for criterion in payload["criteria"]
            if criterion["id"] == "real-device-display-observer-decoupling"
        )
        self.assertIn(
            "Current real-device log/gate exists but is not analyzer-passing behavior proof.",
            decoupling["missing"],
        )
        self.assertNotIn(
            "No current real-device/iCloud Taption log is recorded for the selected proof gate.",
            decoupling["missing"],
        )

    def test_av1_current_path_audit_closes_wording_criterion(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        av1_wording = next(
            criterion
            for criterion in payload["criteria"]
            if criterion["id"] == "av1-wording-current-path"
        )
        self.assertEqual(av1_wording["status"], "proved")
        self.assertEqual(av1_wording["missing"], [])
        self.assertEqual(payload["av1_current_path"]["status"], "pass")

    def test_current_av1_device_matrix_closes_codec_route_criterion(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.add_manifest_proof_hashes(manifest_path)
            self.write_device_launch_logs(
                root,
                base_sha,
                "Launched application with com.taption.app bundle identifier\n",
            )
            self.write_passing_av1_device_matrix(root, base_sha)

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        codec_route = next(
            criterion
            for criterion in payload["criteria"]
            if criterion["id"] == "media-codec-route-owner-av1-hevc"
        )
        self.assertEqual(payload["av1_device_route"]["status"], "proved")
        self.assertEqual(codec_route["status"], "proved")
        self.assertEqual(codec_route["missing"], [])

    def test_stale_av1_device_matrix_keeps_codec_route_criterion_partial(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            base_sha = self.initialize_fixture_git_repo(root)
            manifest_path = root / "ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json"
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            manifest["git_sha"] = base_sha
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            self.add_manifest_proof_hashes(manifest_path)
            self.write_device_launch_logs(
                root,
                base_sha,
                "Launched application with com.taption.app bundle identifier\n",
            )
            self.write_passing_av1_device_matrix(root, base_sha, manifest_git_sha="stale-sha")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        codec_route = next(
            criterion
            for criterion in payload["criteria"]
            if criterion["id"] == "media-codec-route-owner-av1-hevc"
        )
        self.assertEqual(payload["av1_device_route"]["status"], "partial")
        self.assertEqual(codec_route["status"], "partial")
        self.assertIn(
            "AV1 device matrix git_sha does not match current HEAD",
            "\n".join(codec_route["missing"]),
        )

    def test_current_final_real_device_manifest_proves_runtime_metric_criteria(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            git_sha = self.initialize_fixture_git_repo(root)
            self.write_device_launch_logs(
                root,
                git_sha,
                "Launched application with com.taption.app bundle identifier\n",
            )
            logs = root / "ios/Reports/Logs"
            manifest = logs / "current-head-nle-real-device-proof-manifest.json"
            manifest.write_text(
                json.dumps(
                    {
                        "git_sha": git_sha,
                        "status": "proved",
                        "analysis_exit_code": 0,
                        "latest_log": "ios/Reports/BetaDeviceTest/current/automation-latest.jsonl",
                        "input_log": "ios/Reports/BetaDeviceTest/current/automation-input.jsonl",
                        "is_real_device_proof": True,
                        "final_gate": True,
                        "expected_version": "01.00.47",
                        "expected_build": "103",
                    }
                ),
                encoding="utf-8",
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["device_launch_precondition"]["status"], "proved")
        expected_proved_ids = {
            "swiftui-hot-path-isolation",
            "frame-to-x-hot-path",
            "ipad-visual-cadence",
            "real-device-display-observer-decoupling",
            "real-device-cpu-frame-drop-improvement",
        }
        criteria = {item["id"]: item for item in payload["criteria"]}
        for criterion_id in expected_proved_ids:
            with self.subTest(criterion_id=criterion_id):
                self.assertEqual(criteria[criterion_id]["status"], "proved")
                self.assertNotIn(
                    "Real-device proof gate status=proved",
                    criteria[criterion_id]["missing"],
                )
                self.assertEqual(criteria[criterion_id]["missing"], [])

    def test_real_device_manifest_without_final_expected_metadata_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            logs = root / "ios/Reports/Logs"
            manifest = logs / "nle-c55-real-device-proof-refresh-manifest.json"
            manifest.write_text(
                json.dumps(
                    {
                        "git_sha": "fixture-sha",
                        "status": "unavailable",
                        "is_real_device_proof": False,
                    }
                ),
                encoding="utf-8",
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        visual = next(item for item in payload["criteria"] if item["id"] == "ipad-visual-cadence")
        self.assertIn(
            "Real-device proof gate manifest is not marked final_gate=true.",
            visual["missing"],
        )
        self.assertIn(
            "Real-device proof gate manifest lacks expected_version/expected_build.",
            visual["missing"],
        )

    def test_software_codec_gate_requires_all_named_gates(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            evidence_path = root / "docs/validation_evidence/software_codec_release_gate.json"
            ref_path = root / "docs/validation_evidence/license.md"
            ref_path.write_text("proof\n", encoding="utf-8")
            evidence_path.write_text(
                json.dumps(
                    {
                        "schema_version": 1,
                        "release_ready_intent": True,
                        "license_notice": {
                            "status": "approved",
                            "evidence_refs": ["docs/validation_evidence/license.md"],
                        },
                    }
                ),
                encoding="utf-8",
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        codec_gate = payload["software_codec_release_gate"]
        self.assertFalse(codec_gate["all_closed"])
        self.assertEqual(codec_gate["release_audit_status"], "open")
        self.assertFalse(codec_gate["release_ready"])
        self.assertIn("binary_size_review_approved", codec_gate["release_audit_missing_gates"])
        self.assertIn("app_help_notice_present", codec_gate["release_audit_gates"])
        self.assertIn("binary_size_review", codec_gate["missing_named_gates"])

    def test_active_subtitle_lookup_requires_focused_index_tests(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            (root / "ios/TaptionTests/UX/PlaybackSubtitleSyncTests.swift").write_text(
                "struct PlaybackSubtitleSyncTests {}\n",
                encoding="utf-8",
            )

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        lookup = payload["active_subtitle_lookup"]
        self.assertEqual(lookup["status"], "partial")
        self.assertIn("focused_index_tests", lookup["missing"])

    def test_agent_output_classification_requires_all_required_sources(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            evidence_path = root / "docs/validation_evidence/nle_agent_output_classification.json"
            payload = json.loads(evidence_path.read_text(encoding="utf-8"))
            payload["classified_outputs"] = [
                entry
                for entry in payload["classified_outputs"]
                if entry["source"] != "Aquinas"
            ]
            evidence_path.write_text(json.dumps(payload), encoding="utf-8")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        classification = payload["agent_output_classification"]
        self.assertEqual(classification["status"], "partial")
        self.assertIn("Aquinas", classification["missing_sources"])

    def test_owner_seams_require_all_required_owners(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)
            evidence_path = root / "docs/validation_evidence/nle_owner_seams.json"
            payload = json.loads(evidence_path.read_text(encoding="utf-8"))
            payload["owners"] = [
                entry
                for entry in payload["owners"]
                if entry["owner"] != "DiagnosticsOwner"
            ]
            evidence_path.write_text(json.dumps(payload), encoding="utf-8")

            result = self.run_script(root)

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        owner_seams = payload["owner_seams"]
        self.assertEqual(owner_seams["status"], "partial")
        self.assertIn("DiagnosticsOwner", owner_seams["missing_owners"])

    def test_summary_only_reports_open_criteria_first_blockers(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            self.write_fixture_repo(root)

            result = self.run_script(root, "--summary-only")

        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        payload = json.loads(result.stdout)
        self.assertEqual(payload["status"], "partial")
        self.assertIn("counts", payload)
        self.assertEqual(payload["active_subtitle_lookup"], "proved")
        self.assertIn("open_criteria", payload)
        self.assertNotIn("criteria", payload)
        self.assertIn("non_device_proof_scope", payload)
        self.assertIn("dirty_scope_buckets", payload["non_device_proof_scope"])
        open_by_id = {item["id"]: item for item in payload["open_criteria"]}
        self.assertIn("real-device-visual-proof", open_by_id)
        self.assertEqual(open_by_id["real-device-visual-proof"]["status"], "unproved")
        self.assertIsInstance(open_by_id["real-device-visual-proof"]["first_blocker"], str)
        self.assertLessEqual(len(open_by_id["real-device-visual-proof"]["first_blocker"]), 240)
        self.assertGreater(open_by_id["real-device-visual-proof"]["missing_count"], 0)


if __name__ == "__main__":
    unittest.main()
