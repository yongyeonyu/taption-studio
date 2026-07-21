#!/usr/bin/env python3
"""Locks the project-open waveform A/B host runner's plan-only 12-launch matrix.

Proves, without any device work, that run_project_open_waveform_ab.sh emits
exactly 12 launches from a single build/install, balanced across the OFF/ON
cold/warm groups, with every warm launch reusing its paired cold's staged media
and no unintended rebuild/reinstall.
"""
from __future__ import annotations

import collections
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/run_project_open_waveform_ab.sh"


# A test double for run_beta_device_test.sh: records the launch (its SKIP_BUILD)
# and emits a complete analyzer-valid project_open_waveform_ab proof log for one
# launch into $REPORT_DIR, so the live driver path can be driven end-to-end with
# no connected device.
FAKE_BIN = r"""#!/usr/bin/env bash
set -euo pipefail
mkdir -p "$REPORT_DIR"
echo "$SKIP_BUILD $REMOTE_TEST_DIR" >> "$AB_INVOCATION_LOG"
on=0; [[ "${AISS_NLE_WAVEFORM_SOURCE_REUSE:-0}" == "1" ]] && on=1
cold=0; [[ "${AB_GROUP:-}" == *_cold ]] && cold=1
if [[ "$on" == "1" ]]; then comp=0; outcome=reused; csource=nle_source_reuse; renabled=true
else comp=$([[ "$cold" == "1" ]] && echo 1 || echo 0); outcome=disabled; csource=extracted; renabled=false; fi
src=$([[ "$on" == "1" || "$cold" == "1" ]] && echo 1 || echo 0)
python3 - "$REPORT_DIR/beta-device-test.jsonl" "$renabled" "$comp" "$src" "$outcome" \
  "$csource" "${AISS_PROJECT_OPEN_WAVEFORM_AB_LIFECYCLE:-0}" "${RUN_ID:-r}" \
  "${AISS_NLE_WAVEFORM_SOURCE_REUSE:-unset}" <<'PY'
import json, sys
dest, renabled, comp, src, outcome, csource, lifecycle, run_id, flag_raw = sys.argv[1:10]
comp=int(comp); src=int(src)
ev=[{"event":"nle_waveform_decode_counts","reason":"waveform_visible",
  "reuse_enabled":renabled=="true","reuse_flag_raw":flag_raw,"reuse_flag_source":"environment",
  "reuse_source_applicable":True,"reuse_outcome":outcome,"reuse_cache_source":csource,
  "source_cache_key_present":True,"source_cache_key_length":42,"source_cache_identity_hash":"deadbeef",
  "source_decode_started":src,"source_decode_completed":src,
  "composition_decode_started":comp,"composition_decode_completed":comp,
  "other_decode_started":0,"other_decode_completed":0,"clip_count":3,"subtitle_count":1000,
  "waveform_point_count":172800,"waveform_points_per_second":96.0,
  "source_wait_ms":12,"synthesis_ms":8,"end_to_end_ms":1234,"status":"emitted"},
 {"event":"project_open_waveform_ab_identity","run_id":run_id,"session_id":"S-"+run_id,
  "media_sha256":"x","subtitle_sha256":"y","subtitle_cue_count":1000,
  "measured_duration_seconds":1800.021333,"measured_nominal_fps":"60000/1001",
  "measured_nominal_fps_numerator":60000,"measured_nominal_fps_denominator":1001,"clip_count":3},
 {"event":"project_open_player_ready","wall_ms":420.0},
 {"event":"project_open_waveform_visible","wall_ms":1400.0},
 {"event":"waveform_loaded","peak_count":172800},
 {"event":"ui_heartbeat_summary","sample_count":12,"p50_ms":8.0,"p95_ms":16.0,"max_ms":20.0},
 {"event":"process_rss_sample","rss_kb":512000},
 {"event":"resource_covariate","thermal_state":"nominal","memory_pressure":"normal"}]
if lifecycle=="1":
    ev += [{"event":"project_closed"},{"event":"project_switched"},{"event":"app_will_terminate"}]
ev.append({"event":"beta_device_test_completed","status":"ok"})
open(dest,"w").write("\n".join(json.dumps(e) for e in ev)+"\n")
PY
echo "status=completed"
"""


def _make_fixtures(tmp: Path):
    media = tmp / "canonical.mp4"
    media.write_bytes(b"fake-canonical-mp4")
    blocks = [f"{i}\n00:00:0{i%10},000 --> 00:00:0{(i+1)%10},000\ncue {i}\n"
              for i in range(1, 1001)]
    srt = tmp / "canonical.srt"
    srt.write_text("\n".join(blocks) + "\n")
    media_sha = hashlib.sha256(media.read_bytes()).hexdigest()
    srt_sha = hashlib.sha256(srt.read_bytes()).hexdigest()
    fake = tmp / "fake_run_beta.sh"
    fake.write_text(FAKE_BIN)
    fake.chmod(0o755)
    return media, srt, media_sha, srt_sha, fake


def drive_live(tmp: Path) -> tuple[subprocess.CompletedProcess, Path]:
    media, srt, media_sha, srt_sha, fake = _make_fixtures(tmp)
    out = tmp / "out"
    inv = tmp / "invocations.log"
    inv.write_text("")
    env = {
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
        "DEVICE_ID": "fake-device",
        "RUN_STAMP": "test",
        "OUTPUT_DIR": str(out),
        "RUN_BETA_DEVICE_TEST_BIN": str(fake),
        "AB_INVOCATION_LOG": str(inv),
        "CANONICAL_MEDIA_PATH": str(media),
        "CANONICAL_SUBTITLE_PATH": str(srt),
        "CANONICAL_MEDIA_SHA256": media_sha,
        "CANONICAL_SUBTITLE_SHA256": srt_sha,
    }
    completed = subprocess.run(
        ["bash", str(SCRIPT)], check=False, text=True, capture_output=True, env=env,
    )
    return completed, out


def plan(**env: str) -> list[dict]:
    completed = subprocess.run(
        ["bash", str(SCRIPT)],
        check=False,
        text=True,
        capture_output=True,
        env={"PATH": "/usr/bin:/bin", "PLAN_ONLY": "1", **env},
    )
    assert completed.returncode == 0, completed.stderr + completed.stdout
    return json.loads(completed.stdout)


class ProjectOpenWaveformABRunnerTests(unittest.TestCase):
    def test_exactly_twelve_launches_one_build(self) -> None:
        rows = plan()
        self.assertEqual(len(rows), 12)
        self.assertEqual(sum(1 for r in rows if r["build"]), 1)
        self.assertEqual(sum(1 for r in rows if r["install"]), 1)
        # The single build/install is the very first launch.
        self.assertTrue(rows[0]["build"] and rows[0]["install"])
        self.assertTrue(all(not r["build"] for r in rows[1:]))

    def test_groups_are_balanced(self) -> None:
        tally = collections.Counter(r["group"] for r in plan())
        self.assertEqual(
            dict(tally),
            {"off_cold": 3, "off_warm": 3, "on_cold": 3, "on_warm": 3},
        )

    def test_warm_reuses_paired_cold_media_without_rebuild(self) -> None:
        rows = plan()
        for warm in [r for r in rows if not r["cold"]]:
            # A warm launch must skip build AND reuse staged media.
            self.assertTrue(warm["skip_build"], warm)
            self.assertTrue(warm["skip_media_copy"], warm)
            # Its paired cold (same reuse_flag + rep) staged the same namespace.
            paired = next(
                r for r in rows
                if r["cold"] and r["reuse_flag"] == warm["reuse_flag"] and r["rep"] == warm["rep"]
            )
            self.assertEqual(warm["media_namespace"], paired["media_namespace"])

    def test_cold_launches_stage_fresh_namespace(self) -> None:
        rows = plan()
        cold_namespaces = [r["media_namespace"] for r in rows if r["cold"]]
        self.assertEqual(len(cold_namespaces), len(set(cold_namespaces)))

    def test_flags_match_group(self) -> None:
        for r in plan():
            expected = "0" if r["group"].startswith("off") else "1"
            self.assertEqual(r["reuse_flag"], expected, r)

    def test_single_on_lifecycle_assertion_on_last_launch(self) -> None:
        rows = plan()
        lifecycle = [r for r in rows if r["lifecycle_assert"]]
        self.assertEqual(len(lifecycle), 1)
        self.assertEqual(lifecycle[0]["index"], 12)
        self.assertEqual(lifecycle[0]["reuse_flag"], "1")

    def test_repetitions_scale_the_matrix(self) -> None:
        rows = plan(REPETITIONS="2")
        self.assertEqual(len(rows), 8)
        self.assertEqual(sum(1 for r in rows if r["build"]), 1)


class ProjectOpenWaveformABLiveDriverTests(unittest.TestCase):
    def test_live_runner_actually_launches_twelve_times(self) -> None:
        # The rev10 live path only printed instructions and exited 3. The rev11
        # driver must actually drive all 12 launches through the runner binary and
        # never early-exit before launching.
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d))
            invocations = (Path(d) / "invocations.log").read_text().splitlines()
            self.assertEqual(len(invocations), 12, completed.stderr + completed.stdout)
            # Exactly one build (SKIP_BUILD=0); the other 11 skip build.
            builds = [line for line in invocations if line.startswith("0 ")]
            self.assertEqual(len(builds), 1)
            # Commands, manifest and analysis artifacts are all preserved.
            self.assertTrue((out / "commands.log").exists())
            self.assertTrue((out / "manifest.json").exists())
            self.assertTrue((out / "analysis.json").exists())
            for i in range(1, 13):
                self.assertTrue((out / f"run-{i}.jsonl").exists(), f"run-{i}.jsonl")
                self.assertTrue((out / f"run-{i}.meta.json").exists(), f"run-{i}.meta.json")

    def test_live_runner_full_pipeline_passes(self) -> None:
        # End-to-end: 12 driven launches + automatic analysis over the collected
        # logs must pass and exit 0 on a well-formed run.
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d))
            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            report = json.loads((out / "analysis.json").read_text())
            self.assertTrue(report["pass"], report["failures"])
            self.assertEqual(len(report["runs"]), 12)

    def test_live_runner_warm_reuses_paired_cold_remote_namespace(self) -> None:
        # Each warm launch must reuse its paired cold's exact staged remote media
        # namespace (SKIP_MEDIA_COPY, same REMOTE_TEST_DIR).
        with tempfile.TemporaryDirectory() as d:
            _, out = drive_live(Path(d))
            metas = {}
            for i in range(1, 13):
                metas[i] = json.loads((out / f"run-{i}.meta.json").read_text())
            for meta in metas.values():
                if not meta["group"].endswith("_warm"):
                    continue
                self.assertTrue(meta["skip_media_copy"], meta)
                self.assertTrue(meta["skip_build"], meta)
                paired = next(
                    m for m in metas.values()
                    if m["group"].endswith("_cold")
                    and m["media_namespace"] == meta["media_namespace"]
                )
                self.assertEqual(meta["remote_test_dir"], paired["remote_test_dir"])

    def test_live_runner_requires_device_id(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            media, srt, media_sha, srt_sha, fake = _make_fixtures(Path(d))
            completed = subprocess.run(
                ["bash", str(SCRIPT)], check=False, text=True, capture_output=True,
                env={
                    "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
                    "CANONICAL_MEDIA_PATH": str(media),
                    "CANONICAL_SUBTITLE_PATH": str(srt),
                },
            )
            self.assertEqual(completed.returncode, 2)
            self.assertIn("DEVICE_ID", completed.stderr)

    def test_live_runner_requires_canonical_media(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            completed = subprocess.run(
                ["bash", str(SCRIPT)], check=False, text=True, capture_output=True,
                env={
                    "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
                    "DEVICE_ID": "fake-device",
                    "OUTPUT_DIR": str(Path(d) / "out"),
                },
            )
            self.assertEqual(completed.returncode, 2)
            self.assertIn("CANONICAL_MEDIA_PATH", completed.stderr)


if __name__ == "__main__":
    unittest.main()
