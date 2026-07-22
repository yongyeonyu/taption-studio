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
# A test double for run_beta_device_test.sh. It reads the SAME host-forwarded
# identity the real script forwards into the device ENV_JSON (host run id/index/
# namespace, expected build identity, expected canonical hashes) and emits a
# complete rev12 analyzer-valid proof log: a unique per-launch run id, canonical-
# bound identity hashes, real correlated waveform terminal(s), a during-load
# heartbeat-stall summary with an RSS peak, honest completion status, and — on the
# build launch — the installed-app readback artifact the analyzer's provenance gate
# requires. ON is faster than OFF so the A/B improvement gate is exercised.
FAKE_BIN = r"""#!/usr/bin/env bash
set -euo pipefail
mkdir -p "$REPORT_DIR"
echo "$SKIP_BUILD $REMOTE_TEST_DIR" >> "$AB_INVOCATION_LOG"
if [[ "${SKIP_BUILD:-0}" == "0" ]]; then
  # Real devicectl schema (result.apps[].bundleIdentifier/version/bundleVersion).
  printf '{"result":{"apps":[{"bundleIdentifier":"com.taption.app","version":"%s","bundleVersion":"%s"}]}}\n' \
    "${AB_EXPECTED_APP_VERSION:-}" "${AB_EXPECTED_APP_BUILD:-}" > "$REPORT_DIR/device-installed-app.json"
  # Parsed identity the analyzer's rev13 gate 3 requires.
  printf '{"bundle_id":"com.taption.app","version":"%s","bundle_version":"%s","matched":true}\n' \
    "${AB_EXPECTED_APP_VERSION:-}" "${AB_EXPECTED_APP_BUILD:-}" > "$REPORT_DIR/device-installed-app-parsed.json"
fi
# Actual per-launch host outcomes (rev13 gates 5/7): a well-formed terminate
# acknowledgement and execution result for every launch.
_built=false; _installed=false; _staged=false
[[ "${SKIP_BUILD:-0}" == "0" ]] && { _built=true; _installed=true; }
[[ "${SKIP_MEDIA_COPY:-0}" == "0" ]] && _staged=true
printf '{"status":"terminated","pid":%s,"acknowledged":true,"required":true,"bundle_id":"com.taption.app"}\n' \
  "$(( 1000 + ${TAPTION_BETA_DEVICE_TEST_HOST_RUN_INDEX:-0} ))" > "$REPORT_DIR/device-terminate-result.json"
printf '{"built":%s,"installed":%s,"staged_media":%s,"skip_build":%s,"skip_media_copy":%s,"remote_test_dir":"%s"}\n' \
  "$_built" "$_installed" "$_staged" \
  "$([[ "${SKIP_BUILD:-0}" == "1" ]] && echo true || echo false)" \
  "$([[ "${SKIP_MEDIA_COPY:-0}" == "1" ]] && echo true || echo false)" \
  "${REMOTE_TEST_DIR:-}" > "$REPORT_DIR/device-execution-result.json"
on=0; [[ "${AISS_NLE_WAVEFORM_SOURCE_REUSE:-0}" == "1" ]] && on=1
cold=0; [[ "${AB_GROUP:-}" == *_cold ]] && cold=1
if [[ "$on" == "1" ]]; then comp=0; outcome=reused; csource=nle_source_reuse; renabled=true; e2e=900
else comp=$([[ "$cold" == "1" ]] && echo 1 || echo 0); outcome=disabled; csource=extracted; renabled=false; e2e=1400; fi
src=$([[ "$on" == "1" || "$cold" == "1" ]] && echo 1 || echo 0)
python3 - "$REPORT_DIR/beta-device-test.jsonl" "$renabled" "$comp" "$src" "$outcome" \
  "$csource" "${AISS_PROJECT_OPEN_WAVEFORM_AB_LIFECYCLE:-0}" \
  "${TAPTION_BETA_DEVICE_TEST_HOST_RUN_ID:-r}" "${AISS_NLE_WAVEFORM_SOURCE_REUSE:-unset}" \
  "${AB_EXPECTED_APP_VERSION:-}" "${AB_EXPECTED_APP_BUILD:-}" "${AB_EXPECTED_COMMIT_SHA:-}" \
  "${AB_EXPECTED_MEDIA_SHA256:-}" "${AB_EXPECTED_SUBTITLE_SHA256:-}" \
  "${TAPTION_BETA_DEVICE_TEST_HOST_RUN_INDEX:-0}" \
  "${TAPTION_BETA_DEVICE_TEST_HOST_NAMESPACE:-ns}" "$e2e" \
  "${AB_FAKE_COMPLETION_FAIL_INDEX:-}" <<'PY'
import json, sys
(dest, renabled, comp, src, outcome, csource, lifecycle, run_id, flag_raw,
 app_version, app_build, commit_sha, media_sha, subtitle_sha, host_index,
 namespace, e2e, completion_fail_index) = sys.argv[1:19]
comp=int(comp); src=int(src); e2e=int(e2e)
completion_failed = (completion_fail_index != "" and host_index == completion_fail_index)
# Cold and its paired warm share a namespace, so a namespace-derived cache identity
# agrees within a pair (as a real reused staged fixture would).
cache_identity = "ident-" + namespace
ev=[{"event":"nle_waveform_decode_counts","reason":"waveform_visible",
  "reuse_enabled":renabled=="true","reuse_flag_raw":flag_raw,"reuse_flag_source":"environment",
  "reuse_source_applicable":True,"reuse_outcome":outcome,"reuse_cache_source":csource,
  "source_cache_key_present":True,"source_cache_key_length":42,"source_cache_identity_hash":cache_identity,
  "source_decode_started":src,"source_decode_completed":src,
  "composition_decode_started":comp,"composition_decode_completed":comp,
  "other_decode_started":0,"other_decode_completed":0,"clip_count":3,"subtitle_count":1000,
  "waveform_point_count":172800,"waveform_points_per_second":96.0,
  "source_wait_ms":12,"synthesis_ms":8,"end_to_end_ms":e2e,"status":"emitted"},
 {"event":"project_open_waveform_ab_identity","run_id":run_id,"session_id":"S-"+run_id,
  "host_run_index":host_index,"app_version":app_version,"app_build":app_build,"commit_sha":commit_sha,
  "reuse_flag_requested":flag_raw,
  "media_sha256":media_sha,"subtitle_sha256":subtitle_sha,"subtitle_cue_count":1000,
  "measured_duration_seconds":1800.003,"measured_video_timeline_duration_seconds":1800.003,
  "expected_video_timeline_duration_seconds":1800.003,
  "measured_video_track_duration_seconds":1800.0023,
  "measured_audio_track_duration_seconds":1800.021333,
  "expected_container_duration_seconds":1800.021333,
  "measured_nominal_fps":"60000/1001",
  "measured_nominal_fps_numerator":60000,"measured_nominal_fps_denominator":1001,"clip_count":3},
 {"event":"project_open_player_ready","wall_ms":420.0,"run_id":run_id},
 {"event":"project_open_waveform_visible","wall_ms":1400.0,"run_id":run_id},
 {"event":"waveform_loaded","peak_count":172800,"load_generation":1,"run_id":run_id,"status":"ok",
  "waveform_state":"loaded 172800 peaks 5 cache levels","cache_source":csource},
 {"event":"ui_heartbeat_stall_summary","phase":"during_load","sample_count":12,
  "p50_ms":8.0,"p95_ms":16.0,"max_ms":20.0,"rss_peak_kb":512000,"run_id":run_id},
 {"event":"resource_covariate","thermal_state":"nominal","memory_pressure":"normal","run_id":run_id}]
if lifecycle=="1":
    ev += [
      {"event":"project_closed","run_id":run_id,"clip_count_after_close":0,
       "player_present_after_close":False,"status":"ok"},
      {"event":"project_switched","run_id":run_id,"clip_count_after_switch":3,
       "switch_waveform_visible":True,"switch_generation_advanced":True,"status":"ok"},
      {"event":"waveform_loaded","peak_count":172800,"load_generation":2,"run_id":run_id,"status":"ok",
       "waveform_state":"loaded 172800 peaks 5 cache levels","cache_source":csource},
      {"event":"app_will_terminate","run_id":run_id,"player_present_after_terminate":False,
       "clip_count_after_terminate":0,"status":"ok"}]
ev.append({"event":"beta_device_test_completed",
           "status":"failed" if completion_failed else "ok",
           "failure_count":1 if completion_failed else 0,
           "failures":"duration_out_of_tolerance:1800.999" if completion_failed else "",
           "run_id":run_id,"session_id":"S-"+run_id})
open(dest,"w").write("\n".join(json.dumps(e) for e in ev)+"\n")
PY
if [[ -n "${AB_FAKE_FAIL_INDEX:-}" && "${TAPTION_BETA_DEVICE_TEST_HOST_RUN_INDEX:-}" == "${AB_FAKE_FAIL_INDEX}" ]]; then
  echo "status=failed"
  exit 9
fi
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
    # Remote cold-namespace probe seams (rev13 gate 4): absent (exit 0) is the
    # default; present (exit 12) simulates stale remote state for the negative test.
    probe_absent = tmp / "fake_probe_absent.sh"
    probe_absent.write_text("#!/usr/bin/env bash\nexit 0\n")
    probe_absent.chmod(0o755)
    probe_present = tmp / "fake_probe_present.sh"
    probe_present.write_text('#!/usr/bin/env bash\necho "stale remote namespace" >&2\nexit 12\n')
    probe_present.chmod(0o755)
    return media, srt, media_sha, srt_sha, fake


def drive_live(tmp: Path, *, out: Path | None = None,
               extra_env: dict | None = None) -> tuple[subprocess.CompletedProcess, Path]:
    media, srt, media_sha, srt_sha, fake = _make_fixtures(tmp)
    out = out or (tmp / "out")
    inv = tmp / "invocations.log"
    if not inv.exists():
        inv.write_text("")
    env = {
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
        "DEVICE_ID": "fake-device",
        "RUN_STAMP": "test",
        "OUTPUT_DIR": str(out),
        "RUN_BETA_DEVICE_TEST_BIN": str(fake),
        # Default to the absent probe so cold launches proceed with no real device.
        "REMOTE_NAMESPACE_PROBE_BIN": str(tmp / "fake_probe_absent.sh"),
        "AB_INVOCATION_LOG": str(inv),
        "CANONICAL_MEDIA_PATH": str(media),
        "CANONICAL_SUBTITLE_PATH": str(srt),
        "CANONICAL_MEDIA_SHA256": media_sha,
        "CANONICAL_SUBTITLE_SHA256": srt_sha,
        # The runner binds the manifest commit expectation UNCONDITIONALLY to git HEAD.
        # This synthetic driver spoofs a non-HEAD SHA, so it must engage the explicit
        # test-only opt-in (AB_TEST_ONLY_SPOOF_COMMIT_SHA=1) which is honored ONLY with a
        # non-default runner binary (already overridden above) and is inert on the live
        # gate. The fake driver then echoes this matching identity with no git call.
        "TAPTION_BUILD_COMMIT_SHA": "deadbeefcafebabefeedface0123456789abcdef",
        "AB_TEST_ONLY_SPOOF_COMMIT_SHA": "1",
    }
    if extra_env:
        env.update(extra_env)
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

    def test_live_runner_refuses_existing_output_dir(self) -> None:
        # A second run over a populated output must be refused so stale cached logs
        # cannot masquerade as a fresh cold run (rev12 no-stale-proof gate).
        with tempfile.TemporaryDirectory() as d:
            first, out = drive_live(Path(d))
            self.assertEqual(first.returncode, 0, first.stderr + first.stdout)
            second, _ = drive_live(Path(d), out=out)
            self.assertEqual(second.returncode, 5, second.stderr + second.stdout)
            self.assertIn("Refusing to reuse", second.stderr)

    def test_live_runner_clean_output_dir_allows_rerun(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            first, out = drive_live(Path(d))
            self.assertEqual(first.returncode, 0, first.stderr + first.stdout)
            second, _ = drive_live(Path(d), out=out, extra_env={"CLEAN_OUTPUT_DIR": "1"})
            self.assertEqual(second.returncode, 0, second.stderr + second.stdout)

    def test_live_runner_nonzero_launch_fails_analysis(self) -> None:
        # A nonzero launch is folded into the manifest and gated by the analyzer;
        # a reproduced all-launches-nonzero second run must never pass.
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), extra_env={"AB_FAKE_FAIL_INDEX": "5"})
            self.assertNotEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            report = json.loads((out / "analysis.json").read_text())
            self.assertFalse(report["pass"])
            self.assertTrue(any("launch failure" in f for f in report["failures"]))

    def test_live_runner_aborts_on_in_app_completion_fail(self) -> None:
        # rev15 gate 4: a failed in-app completion (host launch exit 0, in-app
        # status "failed" — the exact rev14 scenario) aborts the matrix immediately,
        # so the remaining launches — including the next cold ~1.86 GB fixture copy —
        # never run. Terminate/meta evidence for the launches that DID run is
        # preserved and the analysis still fails closed.
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), extra_env={"AB_FAKE_COMPLETION_FAIL_INDEX": "3"})
            invocations = (Path(d) / "invocations.log").read_text().splitlines()
            self.assertEqual(len(invocations), 3, completed.stderr + completed.stdout)
            # Only runs 1..3 launched; 4..12 (including the next cold stage) did not.
            for i in range(1, 4):
                self.assertTrue((out / f"run-{i}.jsonl").exists(), f"run-{i}.jsonl")
            for i in range(4, 13):
                self.assertFalse((out / f"run-{i}.jsonl").exists(), f"run-{i} should not have launched")
            manifest = json.loads((out / "manifest.json").read_text())
            self.assertEqual(manifest["aborted_after_index"], 3)
            self.assertIn("completion=failed", manifest["abort_reason"])
            # Terminate evidence for the launches that ran is preserved.
            for i in range(1, 4):
                meta = json.loads((out / f"run-{i}.meta.json").read_text())
                self.assertEqual(meta["host_terminate"]["status"], "terminated", meta)
            # The analysis fails closed (missing runs 4..12) and echoes the abort.
            report = json.loads((out / "analysis.json").read_text())
            self.assertFalse(report["pass"])
            self.assertEqual(report["aborted_after_index"], 3)

    def test_live_runner_aborts_before_next_cold_stage(self) -> None:
        # Failing a cold launch must stop BEFORE the next cold launch stages fresh
        # media: exactly one cold staged before the failed one, none after.
        with tempfile.TemporaryDirectory() as d:
            # Index 1 is the build + first off_cold; failing it aborts before index 3
            # (the next cold rep2 stage).
            _, out = drive_live(Path(d), extra_env={"AB_FAKE_COMPLETION_FAIL_INDEX": "1"})
            staged = [json.loads((out / f"run-{i}.meta.json").read_text())
                      for i in range(1, 13) if (out / f"run-{i}.meta.json").exists()]
            self.assertEqual([m["index"] for m in staged], [1])
            self.assertTrue(bool(staged[0]["actual_execution"]["staged_media"]))

    def test_live_runner_does_not_abort_on_all_ok(self) -> None:
        # Control: with no injected failure the runner never aborts; all 12 launch.
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d))
            self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            invocations = (Path(d) / "invocations.log").read_text().splitlines()
            self.assertEqual(len(invocations), 12)
            manifest = json.loads((out / "manifest.json").read_text())
            self.assertIsNone(manifest["aborted_after_index"])
            self.assertIsNone(manifest["abort_reason"])

    def test_live_runner_forwards_host_identity_env(self) -> None:
        # The runner must forward the unique per-launch host identity AND the
        # lifecycle flag into the child (rev11 forwarded neither).
        with tempfile.TemporaryDirectory() as d:
            _, out = drive_live(Path(d))
            for i in range(1, 13):
                log = (out / f"run-{i}.jsonl").read_text()
                self.assertIn(f"reuse-test-{i}", log, f"run-{i} run id")
            # The designated ON lifecycle run (index 12) actually ran its lifecycle.
            last = (out / "run-12.jsonl").read_text()
            self.assertIn("project_switched", last)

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

    # --- rev14 gate 1: exact-SHA provenance is not caller-spoofable -----------
    def _production_env(self, tmp: Path, out: Path, **extra: str) -> dict:
        """Env for the LIVE gate: the DEFAULT real runner binary (no seam override), so
        the test-only spoof opt-in is inert. Reaches the exact-SHA gate before any device
        work (DEVICE_ID + canonical fixtures + fresh OUTPUT_DIR are all present)."""
        media, srt, _, _, _ = _make_fixtures(tmp)
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "DEVICE_ID": "fake-device",
            "RUN_STAMP": "test",
            "OUTPUT_DIR": str(out),
            "CANONICAL_MEDIA_PATH": str(media),
            "CANONICAL_SUBTITLE_PATH": str(srt),
        }
        env.update(extra)
        return env

    def test_live_runner_rejects_mismatched_commit_sha_in_production(self) -> None:
        # A caller-supplied stale/parent SHA must be rejected before build/install so it
        # cannot make the manifest expectation and the injected artifact identity agree
        # on a false value. No opt-in, default (real) runner binary = live gate.
        with tempfile.TemporaryDirectory() as d:
            out = Path(d) / "out"
            env = self._production_env(Path(d), out, **{
                "TAPTION_BUILD_COMMIT_SHA": "1" * 40,
            })
            completed = subprocess.run(
                ["bash", str(SCRIPT)], check=False, text=True, capture_output=True, env=env,
            )
            self.assertEqual(completed.returncode, 2, completed.stderr + completed.stdout)
            self.assertIn("does not equal git HEAD", completed.stderr)
            # It exited before staging any manifest/analysis artifact.
            self.assertFalse((out / "manifest.json").exists())
            self.assertFalse((out / "analysis.json").exists())

    def test_spoof_opt_in_is_inert_on_the_live_gate(self) -> None:
        # The test-only opt-in must be UNAVAILABLE to the live gate: even with
        # AB_TEST_ONLY_SPOOF_COMMIT_SHA=1, a mismatched SHA is still rejected when the
        # real runner binary is in use (the live device path).
        with tempfile.TemporaryDirectory() as d:
            out = Path(d) / "out"
            env = self._production_env(Path(d), out, **{
                "TAPTION_BUILD_COMMIT_SHA": "1" * 40,
                "AB_TEST_ONLY_SPOOF_COMMIT_SHA": "1",
            })
            completed = subprocess.run(
                ["bash", str(SCRIPT)], check=False, text=True, capture_output=True, env=env,
            )
            self.assertEqual(completed.returncode, 2, completed.stderr + completed.stdout)
            self.assertIn("does not equal git HEAD", completed.stderr)
            self.assertFalse((out / "manifest.json").exists())

    def test_dex_reproduction_spoofed_sha_without_opt_in_fails_closed(self) -> None:
        # Dex rev13 reproduction: the committed synthetic driver (fake runner binary) with
        # TAPTION_BUILD_COMMIT_SHA=1111… made the manifest expect 1111… and analysis pass.
        # Without the explicit opt-in, rev14 must fail closed with no false PASS.
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), extra_env={
                "TAPTION_BUILD_COMMIT_SHA": "1" * 40,
                "AB_TEST_ONLY_SPOOF_COMMIT_SHA": "0",
            })
            self.assertEqual(completed.returncode, 2, completed.stderr + completed.stdout)
            self.assertIn("does not equal git HEAD", completed.stderr)
            self.assertFalse((out / "manifest.json").exists())
            self.assertFalse((out / "analysis.json").exists())

    def test_live_runner_binds_expected_sha_to_git_head(self) -> None:
        # The manifest expectation must equal the exact worktree HEAD, independent of any
        # matching-or-absent caller override. Drive with no spoof (opt-in off, no override)
        # and confirm the manifest commit SHA is git rev-parse HEAD.
        head = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "rev-parse", "HEAD"],
            check=True, text=True, capture_output=True,
        ).stdout.strip()
        with tempfile.TemporaryDirectory() as d:
            # Forward the true HEAD as the (matching) injection value; no spoof needed.
            _, out = drive_live(Path(d), extra_env={
                "TAPTION_BUILD_COMMIT_SHA": head,
                "AB_TEST_ONLY_SPOOF_COMMIT_SHA": "0",
            })
            manifest = json.loads((out / "manifest.json").read_text())
            self.assertEqual(manifest["expected_commit_sha"], head)

    def test_live_runner_stale_remote_namespace_fails_closed(self) -> None:
        # rev13 gate 4: a pinned-stamp rerun whose remote cold namespace still
        # exists (probe reports present) must fail closed before staging a cold run.
        with tempfile.TemporaryDirectory() as d:
            completed, _ = drive_live(Path(d), extra_env={
                "REMOTE_NAMESPACE_PROBE_BIN": str(Path(d) / "fake_probe_present.sh"),
            })
            self.assertEqual(completed.returncode, 6, completed.stderr + completed.stdout)
            self.assertIn("Remote cold namespace preflight failed", completed.stderr)

    def test_live_runner_persists_actual_topology_and_terminate(self) -> None:
        # rev13 gates 3/5/7: the manifest must carry the ACTUAL per-run execution
        # result, host terminate acknowledgement, and parsed installed-app identity.
        with tempfile.TemporaryDirectory() as d:
            _, out = drive_live(Path(d))
            manifest = json.loads((out / "manifest.json").read_text())
            runs = manifest["runs"]
            self.assertEqual(len(runs), 12)
            built = [r for r in runs if r["actual_execution"]["built"]]
            self.assertEqual(len(built), 1)
            self.assertEqual(built[0]["index"], 1)
            cold_staged = [r for r in runs
                           if r["cold"] and r["actual_execution"]["staged_media"]]
            self.assertEqual(len(cold_staged), 6)
            for r in runs:
                self.assertEqual(r["host_terminate"]["status"], "terminated")
                self.assertTrue(r["host_terminate"]["acknowledged"])
                self.assertIsInstance(r["host_terminate"]["pid"], int)
            readback = manifest["installed_app_readback"]
            self.assertTrue(readback["parsed"]["matched"])
            self.assertEqual(readback["version"], "01.03.91")
            self.assertEqual(readback["bundle_version"], "423")


if __name__ == "__main__":
    unittest.main()
