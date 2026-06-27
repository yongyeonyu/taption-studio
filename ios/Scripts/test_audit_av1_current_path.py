#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_av1_current_path.py"


def run_audit(repo_root: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root)],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


class AV1CurrentPathAuditTests(unittest.TestCase):
    def test_current_repo_passes_av1_current_path_guard(self) -> None:
        completed = run_audit(REPO_ROOT)

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "pass")
        self.assertIn("transcode_opens_output_url", result["passed_checks"])
        self.assertEqual(result["banned_hits"], [])

    def test_banned_direct_path_phrase_fails(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_root = Path(temp)
            self._write_minimal_required_files(temp_root)
            lesson = temp_root / "docs/planning_queue/lesson_n_learned.md"
            lesson.write_text(
                lesson.read_text(encoding="utf-8")
                + "\n- AV1 영상 표시만 SwiftVLC/libVLC `VideoView`로 우회한다.\n",
                encoding="utf-8",
            )

            completed = run_audit(temp_root)

        self.assertEqual(completed.returncode, 5)
        result = json.loads(completed.stdout)
        self.assertEqual(result["status"], "fail")
        self.assertIn("banned stale AV1 direct-path phrase", "\n".join(result["failures"]))

    def _write_minimal_required_files(self, root: Path) -> None:
        required_files = {
            "ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift": "detectAV1Codec\npresentAV1TranscodingPrompt\n",
            "ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift": "from: outputURL\nskipAV1Prompt: true\n",
            "ios/Taption/Core/Release/Media/AV1ReaderWriterHEVCTranscoder.swift": "AVVideoCodecType.hevc\n",
            "ios/Taption/Core/Release/Media/VideoPlaybackCodecRegistration.swift": "AV1 no longer enters a direct playback path\n",
            "docs/planning_queue/ACTION_ITEMS.md": "현재 AV1 release path는 direct original-AV1 editor playback이 아니라\n",
            "docs/nle_engine/NLE_EXECUTION_PROTOCOL.md": "Do not describe that path as direct original-AV1\n",
            "docs/nle_engine/NLE_GOAL_PROTOCOL.md": "\n",
            "docs/project_reference/COMPATIBLE_DEVICES.md": "\n",
            "docs/planning_queue/lesson_n_learned.md": "현재 release path는 AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing이다\n",
            "docs/nle_engine/optimize.md": "\n",
        }
        for relative_path, text in required_files.items():
            path = root / relative_path
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    unittest.main(verbosity=2)
