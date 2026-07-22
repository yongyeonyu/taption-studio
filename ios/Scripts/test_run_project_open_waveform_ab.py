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
import shutil
import subprocess
import tempfile
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/run_project_open_waveform_ab.sh"
# The TEST-ONLY synthetic driver: a separate entry point that sources the shared pipeline
# library directly and never invokes the production script (rev18). Synthetic pipeline
# coverage drives THIS, not the production acceptance script.
HARNESS = REPO_ROOT / "ios/Scripts/test_project_open_waveform_ab_harness.sh"
ANALYZER = REPO_ROOT / "ios/Scripts/analyze_project_open_waveform_ab.py"
PIPELINE_LIB = REPO_ROOT / "ios/Scripts/lib/project_open_waveform_ab_pipeline.sh"

# Every build-linked local input the acceptance build compiles or links, all covered by
# the rev17 fail-closed clean-source gate (product, tests, test-host, UI tests, scripts,
# SPM packages, third-party frameworks, build config, and the Xcode project).
GATED_SOURCE_DIRS = [
    "Taption", "TaptionTests", "TaptionTestsApp", "TaptionUITests", "Scripts",
    "Packages", "ThirdParty", "Config", "taption.xcodeproj",
]

_GIT_ENV = {
    "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t.test",
    "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t.test",
    "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null",
    "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
    "HOME": os.environ.get("HOME", "/tmp"),
}


def _git(repo: Path, *args: str, **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run(["git", "-C", str(repo), *args],
                          check=True, text=True, capture_output=True,
                          env=_GIT_ENV, **kwargs)


def make_temp_repo(tmp: Path) -> Path:
    """A clean, committed throwaway git worktree that carries a COPY of the runner +
    analyzer plus the minimal product-source dirs the clean-source gate scopes and the
    version parse reads. rev16 drives the synthetic pipeline against this real temp git
    HEAD — never by spoofing the production provenance seam — so the exact-SHA binding
    and the fail-closed clean-source gate operate on controllable committed source."""
    repo = tmp / "repo"
    if (repo / ".git").exists():
        return repo
    scripts = repo / "ios/Scripts"
    scripts.mkdir(parents=True)
    shutil.copy(SCRIPT, scripts / "run_project_open_waveform_ab.sh")
    shutil.copy(HARNESS, scripts / "test_project_open_waveform_ab_harness.sh")
    shutil.copy(ANALYZER, scripts / "analyze_project_open_waveform_ab.py")
    (scripts / "lib").mkdir(parents=True)
    shutil.copy(PIPELINE_LIB, scripts / "lib/project_open_waveform_ab_pipeline.sh")
    common = repo / "ios/Taption/Core/Common"
    common.mkdir(parents=True)
    (common / "AppVersion.swift").write_text(
        'enum AppVersion {\n    static let current = "01.03.91"\n}\n'
    )
    tests = repo / "ios/TaptionTests"
    tests.mkdir(parents=True)
    (tests / ".keep").write_text("")
    proj = repo / "ios/taption.xcodeproj"
    proj.mkdir(parents=True)
    (proj / "project.pbxproj").write_text(
        "objects = {\n    CURRENT_PROJECT_VERSION = 423;\n};\n"
    )
    # Seed a tracked marker in every gated build-linked dir so the expanded clean-source
    # gate has a committed file per path class to dirty (tracked) and an empty dir to add
    # an untracked file into.
    for name in GATED_SOURCE_DIRS:
        gate_dir = repo / "ios" / name
        gate_dir.mkdir(parents=True, exist_ok=True)
        (gate_dir / ".gate_seed").write_text("seed\n")
    _git(repo, "init", "-q")
    _git(repo, "add", "-A")
    _git(repo, "commit", "-qm", "init")
    return repo


def temp_repo_head(repo: Path) -> str:
    return _git(repo, "rev-parse", "HEAD").stdout.strip()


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
# Exact production-request identity: the initial open's terminal + decode counts share
# (generation 1, rid1); the lifecycle switch's terminal + decode counts share
# (generation 2, rid2). The analyzer correlates by the exact (generation, requestID)
# pair, so both must be emitted and consistent.
rid1 = "req-" + run_id + "-1"
rid2 = "req-" + run_id + "-2"
def decode_row(gen, rid):
    return {"event":"nle_waveform_decode_counts","reason":"waveform_visible",
      "load_generation":gen,"waveform_request_id":rid,
      "reuse_enabled":renabled=="true","reuse_flag_raw":flag_raw,"reuse_flag_source":"environment",
      "reuse_source_applicable":True,"reuse_outcome":outcome,"reuse_cache_source":csource,
      "source_cache_key_present":True,"source_cache_key_length":42,"source_cache_identity_hash":cache_identity,
      "source_decode_started":src,"source_decode_completed":src,
      "composition_decode_started":comp,"composition_decode_completed":comp,
      "other_decode_started":0,"other_decode_completed":0,"clip_count":3,"subtitle_count":1000,
      "waveform_point_count":172800,"waveform_points_per_second":96.0,
      "source_wait_ms":12,"synthesis_ms":8,"end_to_end_ms":e2e,"status":"emitted"}
ev=[decode_row(1, rid1),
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
 {"event":"waveform_loaded","peak_count":172800,"load_generation":1,"load_request_id":rid1,
  "run_id":run_id,"status":"ok",
  "waveform_state":"loaded 172800 peaks 5 cache levels","cache_source":csource},
 {"event":"ui_heartbeat_stall_summary","phase":"during_load","sample_count":12,
  "p50_ms":8.0,"p95_ms":16.0,"max_ms":20.0,"rss_peak_kb":512000,"run_id":run_id},
 {"event":"resource_covariate","thermal_state":"nominal","memory_pressure":"normal","run_id":run_id}]
if lifecycle=="1":
    ev += [
      {"event":"project_closed","run_id":run_id,"clip_count_after_close":0,
       "player_present_after_close":False,"status":"ok"},
      {"event":"project_switched","run_id":run_id,"clip_count_after_switch":3,
       "switch_waveform_visible":True,"switch_generation_advanced":True,
       "switch_production_terminal_reached":True,
       "switch_terminal_generation":2,"switch_terminal_request_id":rid2,
       "switch_decode_generation":2,"switch_decode_request_id":rid2,"status":"ok"},
      {"event":"waveform_loaded","peak_count":172800,"load_generation":2,"load_request_id":rid2,
       "run_id":run_id,"status":"ok",
       "waveform_state":"loaded 172800 peaks 5 cache levels","cache_source":csource},
      decode_row(2, rid2),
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
               extra_env: dict | None = None,
               mutate_repo=None) -> tuple[subprocess.CompletedProcess, Path]:
    # Drive the runner COPY inside a clean temp git repo. The exact-SHA binding and the
    # clean-source gate both operate on that repo's committed HEAD; no provenance spoof
    # seam exists. `mutate_repo(repo)` can dirty the repo (uncommitted product source,
    # a submodule) to exercise the fail-closed clean-source gate before the run.
    repo = make_temp_repo(tmp)
    # Drive the TEST-ONLY synthetic harness driver, NOT the production script. The driver
    # sources the shared pipeline library directly; the production script has no synthetic
    # path and would refuse the fake-runner env outright (rev18).
    script = repo / "ios/Scripts/test_project_open_waveform_ab_harness.sh"
    if mutate_repo is not None:
        mutate_repo(repo)
    media, srt, media_sha, srt_sha, fake = _make_fixtures(tmp)
    out = out or (tmp / "out")
    inv = tmp / "invocations.log"
    if not inv.exists():
        inv.write_text("")
    env = {
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
        "HOME": os.environ.get("HOME", "/tmp"),
        # Hermetic git: the runner's clean-source gate must see untracked files
        # regardless of the host's global status.showUntrackedFiles setting.
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_SYSTEM": "/dev/null",
        "DEVICE_ID": "fake-device",
        "RUN_STAMP": "test",
        "OUTPUT_DIR": str(out),
        # The synthetic runner/probe seams live ONLY in this test-only driver's env; the
        # production script has no such seam and refuses these vars entirely.
        "RUN_BETA_DEVICE_TEST_BIN": str(fake),
        # Default to the absent probe so cold launches proceed with no real device.
        "REMOTE_NAMESPACE_PROBE_BIN": str(tmp / "fake_probe_absent.sh"),
        "AB_INVOCATION_LOG": str(inv),
        "CANONICAL_MEDIA_PATH": str(media),
        "CANONICAL_SUBTITLE_PATH": str(srt),
        "CANONICAL_MEDIA_SHA256": media_sha,
        "CANONICAL_SUBTITLE_SHA256": srt_sha,
        # No TAPTION_BUILD_COMMIT_SHA override: the runner derives the manifest commit
        # expectation from the temp repo HEAD and forwards it to the fake, which echoes
        # that exact identity back — so provenance agrees with no spoof.
    }
    if extra_env:
        env.update(extra_env)
    completed = subprocess.run(
        ["bash", str(script)], check=False, text=True, capture_output=True, env=env,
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

    def test_production_matrix_avoids_large_output_and_staging_duplicates(self) -> None:
        text = PIPELINE_LIB.read_text()
        self.assertIn('"SKIP_OUTPUT_COPY=1"', text)
        self.assertIn('rm -f "$run_report_dir/staging/test/$media_filename"', text)

    def test_device_build_log_gets_success_marker_only_after_wrapper_success(self) -> None:
        text = (REPO_ROOT / "ios/Scripts/run_beta_device_test.sh").read_text()
        build_call = text.index('run_xcodebuild_quiet "$BUILD_LOG_PATH"')
        marker = text.index('** BUILD SUCCEEDED **', build_call)
        install = text.index('devicectl device install app', build_call)
        self.assertLess(build_call, marker)
        self.assertLess(marker, install)

    def test_live_runner_full_pipeline_shape_ok_but_not_production(self) -> None:
        # End-to-end: 12 driven launches + automatic analysis over the collected logs. The
        # SYNTHETIC (test-harness) run is shape-valid but is NEVER a production acceptance —
        # exit is nonzero and report pass=false (rev18 single success = physical acceptance).
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d))
            self.assertNotEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            report = json.loads((out / "analysis.json").read_text())
            self.assertTrue(report["shape_ok"], report["failures"])
            self.assertFalse(report["pass"])
            self.assertFalse(report["production_acceptance"])
            self.assertEqual(report["harness_mode"], "test")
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
            self.assertNotEqual(first.returncode, 0, first.stderr + first.stdout)
            self.assertTrue((out / "analysis.json").exists())
            second, _ = drive_live(Path(d), out=out)
            self.assertEqual(second.returncode, 5, second.stderr + second.stdout)
            self.assertIn("Refusing to reuse", second.stderr)

    def test_live_runner_clean_output_dir_allows_rerun(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            first, out = drive_live(Path(d))
            self.assertTrue((out / "analysis.json").exists(), first.stderr + first.stdout)
            second, _ = drive_live(Path(d), out=out, extra_env={"CLEAN_OUTPUT_DIR": "1"})
            # CLEAN_OUTPUT_DIR lets the rerun proceed past the no-stale-proof guard (not
            # exit 5); it re-analyzes and, being synthetic, stays non-production.
            self.assertNotEqual(second.returncode, 5, second.stderr + second.stdout)
            report = json.loads((out / "analysis.json").read_text())
            self.assertTrue(report["shape_ok"], report["failures"])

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

    # --- rev16 gate 4: the SHA spoof seam is removed entirely ----------------
    def test_live_runner_rejects_mismatched_commit_sha(self) -> None:
        # A caller-supplied stale/parent SHA must be rejected before build/install so it
        # cannot make the manifest expectation and the injected artifact identity agree
        # on a false value. Driven inside the clean temp repo, HEAD is the temp commit.
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), extra_env={
                "TAPTION_BUILD_COMMIT_SHA": "1" * 40,
            })
            self.assertEqual(completed.returncode, 2, completed.stderr + completed.stdout)
            self.assertIn("does not equal git HEAD", completed.stderr)
            # It exited before staging any manifest/analysis artifact.
            self.assertFalse((out / "manifest.json").exists())
            self.assertFalse((out / "analysis.json").exists())

    def test_removed_spoof_opt_in_has_no_effect(self) -> None:
        # rev16 removed the AB_TEST_ONLY_SPOOF_COMMIT_SHA opt-in and the runner-path
        # check. Even with the old opt-in set to 1 (which rev15 honored with a non-default
        # runner binary — the fake IS non-default), a mismatched SHA is still rejected: a
        # wrapper/symlink can no longer spoof provenance while doing real work.
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), extra_env={
                "TAPTION_BUILD_COMMIT_SHA": "1" * 40,
                "AB_TEST_ONLY_SPOOF_COMMIT_SHA": "1",
            })
            self.assertEqual(completed.returncode, 2, completed.stderr + completed.stdout)
            self.assertIn("does not equal git HEAD", completed.stderr)
            self.assertFalse((out / "manifest.json").exists())

    def test_no_spoof_seam_in_script_source(self) -> None:
        # Static guarantee: the spoof-seam identifiers are gone from BOTH the production
        # script and the shared library, so no future caller can re-enable a provenance
        # override.
        for text in (SCRIPT.read_text(), PIPELINE_LIB.read_text()):
            self.assertNotIn("AB_TEST_ONLY_SPOOF_COMMIT_SHA", text)
            self.assertNotIn("_ab_spoof_seam_available", text)

    def test_live_runner_binds_expected_sha_to_git_head(self) -> None:
        # The manifest expectation must equal the exact temp-repo HEAD, with no caller
        # override at all. Drive with no injection and confirm the manifest commit SHA is
        # the temp git rev-parse HEAD, and the in-app identity echoes the same value.
        with tempfile.TemporaryDirectory() as d:
            _, out = drive_live(Path(d))
            head = temp_repo_head(Path(d) / "repo")
            manifest = json.loads((out / "manifest.json").read_text())
            self.assertEqual(manifest["expected_commit_sha"], head)
            report = json.loads((out / "analysis.json").read_text())
            self.assertTrue(report["shape_ok"], report["failures"])

    # --- rev16 gate 5: fail-closed clean-source gate before build ------------
    def test_dirty_tracked_product_source_fails_closed(self) -> None:
        # Uncommitted changes to tracked product source must abort before build so a
        # binary built from that source cannot carry the clean HEAD SHA.
        def dirty(repo: Path) -> None:
            (repo / "ios/Taption/Core/Common/AppVersion.swift").write_text(
                'enum AppVersion {\n    static let current = "01.03.91"\n} // uncommitted\n'
            )
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=dirty)
            self.assertEqual(completed.returncode, 7, completed.stderr + completed.stdout)
            self.assertIn("product source is dirty", completed.stderr)
            self.assertFalse((out / "manifest.json").exists())

    def test_untracked_product_source_fails_closed(self) -> None:
        # An untracked new source file under a gated dir also aborts.
        def dirty(repo: Path) -> None:
            (repo / "ios/Scripts/rogue_helper.py").write_text("x = 1\n")
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=dirty)
            self.assertEqual(completed.returncode, 7, completed.stderr + completed.stdout)
            self.assertIn("product source is dirty", completed.stderr)

    def test_dirty_xcodeproj_fails_closed(self) -> None:
        def dirty(repo: Path) -> None:
            (repo / "ios/taption.xcodeproj/project.pbxproj").write_text(
                "objects = {\n    CURRENT_PROJECT_VERSION = 423;\n}; // tampered\n"
            )
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=dirty)
            self.assertEqual(completed.returncode, 7, completed.stderr + completed.stdout)
            self.assertIn("product source is dirty", completed.stderr)

    def test_dirty_docs_and_reports_do_not_trip_source_gate(self) -> None:
        # Build/runtime artifacts (Reports/) and repo docs/ are OUTSIDE the product
        # source gate: dirtying them must NOT abort the run.
        def dirty(repo: Path) -> None:
            (repo / "ios/Reports").mkdir(parents=True, exist_ok=True)
            (repo / "ios/Reports/artifact.txt").write_text("output\n")
            (repo / "docs").mkdir(parents=True, exist_ok=True)
            (repo / "docs/note.md").write_text("doc\n")
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=dirty)
            # The clean-source gate passes (docs/Reports are outside it) so the pipeline runs
            # to completion; being synthetic it stays non-production but shape-valid.
            report = json.loads((out / "analysis.json").read_text())
            self.assertTrue(report["shape_ok"], report["failures"])

    def test_no_dirty_source_override_exists(self) -> None:
        # rev17: the AB_ALLOW_DIRTY_SOURCE escape hatch is removed. Even set to 1, a dirty
        # tree must still fail closed — there is no way to build an acceptance from
        # uncommitted product source.
        def dirty(repo: Path) -> None:
            (repo / "ios/Scripts/rogue_helper.py").write_text("x = 1\n")
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=dirty,
                                        extra_env={"AB_ALLOW_DIRTY_SOURCE": "1"})
            self.assertEqual(completed.returncode, 7, completed.stderr + completed.stdout)
            self.assertIn("product source is dirty", completed.stderr)
            self.assertFalse((out / "manifest.json").exists())

    def test_dirty_tracked_each_gated_path_class_fails_closed(self) -> None:
        # Every build-linked path class must fail closed when a TRACKED file under it is
        # dirtied (rev16 omitted Packages/ThirdParty/Config and the test-host/UI-test dirs).
        for name in GATED_SOURCE_DIRS:
            with self.subTest(path=name), tempfile.TemporaryDirectory() as d:
                def dirty(repo: Path, _n=name) -> None:
                    (repo / "ios" / _n / ".gate_seed").write_text("tampered\n")
                completed, out = drive_live(Path(d), mutate_repo=dirty)
                self.assertEqual(completed.returncode, 7,
                                 f"{name}: {completed.stderr}{completed.stdout}")
                self.assertIn("product source is dirty", completed.stderr)
                self.assertFalse((out / "manifest.json").exists())

    def test_untracked_each_gated_path_class_fails_closed(self) -> None:
        # Every build-linked path class must fail closed on an UNTRACKED new file under it.
        for name in GATED_SOURCE_DIRS:
            with self.subTest(path=name), tempfile.TemporaryDirectory() as d:
                def dirty(repo: Path, _n=name) -> None:
                    (repo / "ios" / _n / ".gate_untracked").write_text("x\n")
                completed, out = drive_live(Path(d), mutate_repo=dirty)
                self.assertEqual(completed.returncode, 7,
                                 f"{name}: {completed.stderr}{completed.stdout}")
                self.assertIn("product source is dirty", completed.stderr)
                self.assertFalse((out / "manifest.json").exists())

    def test_clean_source_gate_is_fail_closed_in_source(self) -> None:
        # Static guarantee (rev18): the clean-source gate lives in the shared library, forces
        # command-line untracked enumeration inside a sanitized Git config env, has no
        # dirty-source override, does not swallow a Git error into an empty-clean result, and
        # covers the expanded pathspec set.
        text = PIPELINE_LIB.read_text()
        self.assertNotIn("AB_ALLOW_DIRTY_SOURCE", text)
        # rev18: forced untracked enumeration + sanitized config so a caller/global
        # status.showUntrackedFiles=no cannot hide an untracked build input.
        self.assertIn("-c status.showUntrackedFiles=all", text)
        self.assertIn("status --porcelain=v1 --untracked-files=all", text)
        self.assertIn("GIT_CONFIG_GLOBAL=/dev/null", text)
        self.assertIn("GIT_CONFIG_SYSTEM=/dev/null", text)
        self.assertIn("GIT_CONFIG_NOSYSTEM=1", text)
        # rev19: independent of EVERY exclude source. The command-line core.excludesFile
        # override neutralizes local/global core.excludesFile, and an `ls-files --others`
        # enumeration WITHOUT --exclude-standard ignores .git/info/exclude / .gitignore /
        # core.excludesFile entirely, so no exclude can hide an untracked build input.
        self.assertIn("-c core.excludesFile=/dev/null", text)
        self.assertIn("ls-files --others", text)
        gate = text.split("ab_clean_source_gate", 1)[-1]
        self.assertNotIn("--exclude-standard", gate)
        # No error-swallowing: status and gated-gitlink enumeration fail closed (exit 7).
        self.assertNotIn("2>/dev/null)\"", text.split("ab_clean_source_gate", 1)[-1][:1200])
        self.assertIn('if ! dirty_source="$(', text)
        self.assertIn('if ! gitlink_entries="$(', text)
        self.assertIn('ls-files --stage -- "${pathspecs[@]}"', text)
        self.assertIn('rev-parse --show-toplevel', text)
        self.assertIn('rev-parse HEAD', text)
        for name in GATED_SOURCE_DIRS:
            self.assertIn(name, text, name)

    def test_git_status_command_failure_fails_closed(self) -> None:
        # A failure of the `git status` command itself must fail closed (exit 7), never be
        # treated as a clean tree. A git shim that fails only on `status` (rev-parse HEAD
        # still succeeds) isolates the clean-source gate's fail-closed behavior.
        real_git = shutil.which("git") or "/usr/bin/git"
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            repo = make_temp_repo(d)
            media, srt, media_sha, srt_sha, fake = _make_fixtures(d)
            bindir = d / "bin"
            bindir.mkdir()
            (bindir / "git").write_text(
                "#!/bin/sh\n"
                'for a in "$@"; do [ "$a" = "status" ] && exit 128; done\n'
                f'exec {real_git} "$@"\n'
            )
            (bindir / "git").chmod(0o755)
            completed = subprocess.run(
                ["bash", str(repo / "ios/Scripts/test_project_open_waveform_ab_harness.sh")],
                check=False, text=True, capture_output=True,
                env={
                    "PATH": f"{bindir}:{os.environ.get('PATH', '/usr/bin:/bin')}",
                    "HOME": os.environ.get("HOME", "/tmp"),
                    "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null",
                    "DEVICE_ID": "fake-device", "RUN_STAMP": "test",
                    "OUTPUT_DIR": str(d / "out"),
                    "RUN_BETA_DEVICE_TEST_BIN": str(fake),
                    "REMOTE_NAMESPACE_PROBE_BIN": str(d / "fake_probe_absent.sh"),
                    "AB_INVOCATION_LOG": str(d / "inv.log"),
                    "CANONICAL_MEDIA_PATH": str(media),
                    "CANONICAL_SUBTITLE_PATH": str(srt),
                    "CANONICAL_MEDIA_SHA256": media_sha,
                    "CANONICAL_SUBTITLE_SHA256": srt_sha,
                },
            )
            self.assertEqual(completed.returncode, 7, completed.stderr + completed.stdout)
            self.assertIn("cannot prove the product source is clean", completed.stderr)

    def test_hidden_untracked_source_still_fails_closed(self) -> None:
        # rev18 R3: a caller/global `status.showUntrackedFiles=no` must NOT hide an untracked
        # build input under a gated dir (Packages / ThirdParty). The gate forces command-line
        # untracked enumeration in a sanitized Git config env, so the dirty tree still fails
        # closed (exit 7) even with the hostile global config pointed at the runner.
        for gated in ("Packages", "ThirdParty"):
            with self.subTest(path=gated), tempfile.TemporaryDirectory() as d:
                d = Path(d)
                # A global gitconfig that would suppress untracked files if honored.
                hostile = d / "hostile.gitconfig"
                hostile.write_text("[status]\n\tshowUntrackedFiles = no\n")
                def dirty(repo: Path, _g=gated) -> None:
                    (repo / "ios" / _g / ".gate_untracked").write_text("rogue\n")
                completed, out = drive_live(
                    d, mutate_repo=dirty,
                    extra_env={"GIT_CONFIG_GLOBAL": str(hostile)},
                )
                self.assertEqual(completed.returncode, 7,
                                 f"{gated}: {completed.stderr}{completed.stdout}")
                self.assertIn("product source is dirty", completed.stderr)
                self.assertFalse((out / "manifest.json").exists())

    def test_hidden_via_local_core_excludesfile_fails_closed(self) -> None:
        # rev19 R3: a repository-LOCAL core.excludesFile (in .git/config) that would hide a
        # rogue build input under a gated dir must NOT fool the gate. The command-line
        # `-c core.excludesFile=/dev/null` overrides it and the exclude-proof `ls-files
        # --others` enumeration ignores every exclude source, so the tree still fails closed.
        for gated in ("Packages", "ThirdParty"):
            with self.subTest(path=gated), tempfile.TemporaryDirectory() as d:
                d = Path(d)
                def dirty(repo: Path, _g=gated) -> None:
                    excludes = repo / ".git" / "local.excludes"
                    excludes.write_text(f"ios/{_g}/rogue.swift\n")
                    subprocess.run(
                        ["git", "-C", str(repo), "config", "--local",
                         "core.excludesFile", str(excludes)],
                        check=True, env=_GIT_ENV, text=True, capture_output=True)
                    (repo / "ios" / _g / "rogue.swift").write_text("class Rogue {}\n")
                completed, out = drive_live(d, mutate_repo=dirty)
                self.assertEqual(completed.returncode, 7,
                                 f"{gated}: {completed.stderr}{completed.stdout}")
                self.assertIn("product source is dirty", completed.stderr)
                self.assertFalse((out / "manifest.json").exists())

    def test_hidden_via_git_info_exclude_fails_closed(self) -> None:
        # rev19 R3: `.git/info/exclude` is NOT controlled by core.excludesFile, so the porcelain
        # status still honors it even with the config sanitized — this is the exact hole the
        # exclude-proof `git ls-files --others` (no --exclude-standard) enumeration closes.
        for gated in ("Packages", "ThirdParty"):
            with self.subTest(path=gated), tempfile.TemporaryDirectory() as d:
                d = Path(d)
                def dirty(repo: Path, _g=gated) -> None:
                    exclude = repo / ".git" / "info" / "exclude"
                    exclude.parent.mkdir(parents=True, exist_ok=True)
                    prior = exclude.read_text() if exclude.exists() else ""
                    exclude.write_text(prior + f"ios/{_g}/rogue.swift\n")
                    (repo / "ios" / _g / "rogue.swift").write_text("class Rogue {}\n")
                completed, out = drive_live(d, mutate_repo=dirty)
                self.assertEqual(completed.returncode, 7,
                                 f"{gated}: {completed.stderr}{completed.stdout}")
                self.assertIn("product source is dirty", completed.stderr)
                self.assertFalse((out / "manifest.json").exists())

    def test_clean_gate_pyc_noise_does_not_trip(self) -> None:
        # In the real repo `.pyc` is gitignored, so the porcelain status is clean and ONLY the
        # exclude-proof `ls-files --others` belt surfaces the bytecode caches. The belt filters
        # `*.pyc` (not an iOS build input) so a real acceptance run — which may have run the
        # in-tree Python tests — is not false-tripped. The `.gitignore` lives at ios/ (outside
        # the gated pathspecs) so it does not itself dirty the gate.
        def dirty(repo: Path) -> None:
            (repo / "ios/.gitignore").write_text("__pycache__/\n*.pyc\n")
            cache = repo / "ios/Scripts/__pycache__"
            cache.mkdir(parents=True, exist_ok=True)
            (cache / "analyze.cpython-314.pyc").write_bytes(b"\x00\x01")
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=dirty)
            self.assertNotEqual(completed.returncode, 7,
                                completed.stderr + completed.stdout)
            report = json.loads((out / "analysis.json").read_text())
            self.assertTrue(report["shape_ok"], report["failures"])

    # --- rev17 P1 #2/#4: production live seams + physical provenance ----------
    def test_production_script_has_no_synthetic_seam(self) -> None:
        # rev18 structural separation: the production script has NO harness branch and NO
        # caller-selectable runner/probe seam. It pins the committed device runner/probe
        # unconditionally and refuses the synthetic-harness env outright.
        text = SCRIPT.read_text()
        # It only NAMES the var in the refusal list; it never reads or assigns it.
        self.assertNotIn("AB_INTERNAL_TEST_HARNESS=", text)
        self.assertNotIn("${AB_INTERNAL_TEST_HARNESS", text)
        # The runner/probe are pinned to the committed executables with no env default.
        self.assertIn('AB_RUNNER_BIN="$SCRIPT_DIR/run_beta_device_test.sh"', text)
        self.assertIn('AB_PROBE_BIN="$SCRIPT_DIR/probe_remote_cold_namespace.sh"', text)
        self.assertNotIn("RUN_BETA_DEVICE_TEST_BIN:-", text)
        self.assertNotIn("REMOTE_NAMESPACE_PROBE_BIN:-", text)
        self.assertNotIn('HARNESS_MODE="test"', text)
        # It refuses the synthetic/override env before doing anything.
        self.assertIn("FORBIDDEN_PRODUCTION_ENV", text)
        self.assertIn('AB_HARNESS_MODE="production"', text)

    def test_production_script_refuses_synthetic_env(self) -> None:
        # Setting ANY synthetic-harness / identity-override env makes the production command
        # fail before it starts — it can never be degraded into a no-USB synthetic success.
        for var in ("AB_INTERNAL_TEST_HARNESS", "RUN_BETA_DEVICE_TEST_BIN",
                    "REMOTE_NAMESPACE_PROBE_BIN", "AB_RUNNER_BIN", "AB_PROBE_BIN",
                    "CANONICAL_MEDIA_SHA256", "CANONICAL_SUBTITLE_SHA256",
                    "CANONICAL_SOURCE_FPS", "AB_ALLOW_DIRTY_SOURCE", "AB_HARNESS_MODE"):
            with self.subTest(var=var):
                completed = subprocess.run(
                    ["bash", str(SCRIPT)], check=False, text=True, capture_output=True,
                    env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"),
                         "PLAN_ONLY": "1", var: "x"},
                )
                self.assertEqual(completed.returncode, 2, f"{var}: {completed.stderr}")
                self.assertIn("refuses the synthetic/override env", completed.stderr)

    def test_production_script_hard_pins_canonical_identity(self) -> None:
        # The canonical fixture identity is hard-pinned literals with no env override.
        text = SCRIPT.read_text()
        self.assertIn('AB_CANONICAL_MEDIA_SHA256="230239ebfb408d04ba1fae3edc15e64818448d9f606937b3742b2ff8ed350dae"', text)
        self.assertIn('AB_CANONICAL_SUBTITLE_COUNT="1000"', text)
        self.assertIn('AB_CANONICAL_VIDEO_TIMELINE_DURATION_SECONDS="1800.003"', text)
        self.assertIn('AB_CANONICAL_VIDEO_TRACK_DURATION_SECONDS="1800.002300"', text)
        self.assertIn('AB_CANONICAL_CONTAINER_DURATION_SECONDS="1800.021333"', text)
        self.assertIn('AB_CANONICAL_SOURCE_FPS="60000/1001"', text)
        # No caller-overridable canonical env defaults anywhere in the production script.
        self.assertNotIn("CANONICAL_MEDIA_SHA256:-", text)
        self.assertNotIn("CANONICAL_SOURCE_FPS:-", text)

    def test_test_harness_driver_never_invokes_production_script(self) -> None:
        # The test-only synthetic driver sources the shared library DIRECTLY and must never
        # call the production script (rev18 R2).
        text = HARNESS.read_text()
        self.assertIn("source \"$SCRIPT_DIR/lib/project_open_waveform_ab_pipeline.sh\"", text)
        self.assertIn('AB_HARNESS_MODE="test"', text)
        # No EXECUTABLE reference to the production script (comments may mention it by name).
        code_lines = [ln for ln in text.splitlines() if not ln.lstrip().startswith("#")]
        self.assertFalse(
            any("run_project_open_waveform_ab.sh" in ln for ln in code_lines),
            "the test driver must never invoke the production script",
        )

    def test_synthetic_pipeline_is_not_a_production_acceptance(self) -> None:
        # The synthetic (no-USB) pipeline may pass its SHAPE checks, but it is stamped
        # harness_mode="test", so report pass=false and the process exit is nonzero: a fake
        # device/runner can never manufacture an acceptance PASS (rev18 single success).
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d))
            self.assertNotEqual(completed.returncode, 0, completed.stderr + completed.stdout)
            report = json.loads((out / "analysis.json").read_text())
            self.assertTrue(report["shape_ok"], report["failures"])
            self.assertFalse(report["pass"])
            self.assertEqual(report["harness_mode"], "test")
            self.assertFalse(report["production_acceptance"])
            manifest = json.loads((out / "manifest.json").read_text())
            self.assertEqual(manifest["harness_mode"], "test")

    def test_analyzer_production_mode_requires_raw_device_evidence(self) -> None:
        # In production mode the analyzer demands raw devicectl evidence (device listing +
        # per-run launch/build/install/readback logs). A synthetic run relabeled
        # "production" — which only echoed JSON — fails closed with a physical-provenance
        # failure and is never a production acceptance.
        with tempfile.TemporaryDirectory() as d:
            _, out = drive_live(Path(d))
            manifest_path = out / "manifest.json"
            manifest = json.loads(manifest_path.read_text())
            manifest["harness_mode"] = "production"
            manifest["device_identity"] = {
                "device_id": "fake-device",
                "listing_log": "device-listing.log",
                "listing_present": False,
            }
            manifest_path.write_text(json.dumps(manifest))
            out2 = out / "analysis-production.json"
            subprocess.run(
                ["python3", str(ANALYZER), "--manifest", str(manifest_path),
                 "--json-out", str(out2), "--tsv-out", str(out / "a.tsv")],
                check=False, text=True, capture_output=True,
            )
            report = json.loads(out2.read_text())
            self.assertFalse(report["pass"])
            self.assertFalse(report["production_acceptance"])
            self.assertTrue(any("physical provenance" in f for f in report["failures"]),
                            report["failures"])

    def test_dirty_submodule_fails_closed(self) -> None:
        # A dirty submodule working tree under a gated dir aborts before build.
        def add_dirty_submodule(repo: Path) -> None:
            inner = repo.parent / "inner"
            inner.mkdir()
            _git(inner, "init", "-q")
            (inner / "f.txt").write_text("v1\n")
            _git(inner, "add", "-A")
            _git(inner, "commit", "-qm", "inner")
            _git(repo, "-c", "protocol.file.allow=always",
                 "submodule", "add", str(inner), "ios/Taption/Vendor/inner")
            _git(repo, "commit", "-qm", "add submodule")
            # Dirty the checked-out submodule working tree (uncommitted content).
            (repo / "ios/Taption/Vendor/inner/f.txt").write_text("v2-uncommitted\n")
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=add_dirty_submodule)
            self.assertEqual(completed.returncode, 7, completed.stderr + completed.stdout)
            self.assertFalse((out / "manifest.json").exists())

    def test_clean_mapped_submodule_passes_source_gate(self) -> None:
        def add_clean_submodule(repo: Path) -> None:
            inner = repo.parent / "inner"
            inner.mkdir()
            _git(inner, "init", "-q")
            (inner / "f.txt").write_text("v1\n")
            _git(inner, "add", "-A")
            _git(inner, "commit", "-qm", "inner")
            _git(repo, "-c", "protocol.file.allow=always",
                 "submodule", "add", str(inner), "ios/Taption/Vendor/inner")
            _git(repo, "commit", "-qm", "add clean submodule")
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=add_clean_submodule)
            self.assertNotEqual(completed.returncode, 7,
                                completed.stderr + completed.stdout)
            self.assertTrue((out / "analysis.json").exists())

    def test_clean_unmapped_gitlink_passes_source_gate(self) -> None:
        def add_clean_unmapped_gitlink(repo: Path) -> None:
            inner = repo.parent / "inner"
            inner.mkdir()
            _git(inner, "init", "-q")
            (inner / "f.txt").write_text("v1\n")
            _git(inner, "add", "-A")
            _git(inner, "commit", "-qm", "inner")
            oid = _git(inner, "rev-parse", "HEAD").stdout.strip()
            checkout = repo / "ios/Taption/Vendor/inner"
            checkout.parent.mkdir(parents=True, exist_ok=True)
            shutil.copytree(inner, checkout)
            _git(repo, "update-index", "--add", "--cacheinfo",
                 f"160000,{oid},ios/Taption/Vendor/inner")
            _git(repo, "commit", "-qm", "add clean unmapped gitlink")
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=add_clean_unmapped_gitlink)
            self.assertNotEqual(completed.returncode, 7,
                                completed.stderr + completed.stdout)
            self.assertTrue((out / "analysis.json").exists())

    def test_missing_unmapped_gitlink_fails_closed(self) -> None:
        def add_missing_gitlink(repo: Path) -> None:
            inner = repo.parent / "inner"
            inner.mkdir()
            _git(inner, "init", "-q")
            (inner / "f.txt").write_text("v1\n")
            _git(inner, "add", "-A")
            _git(inner, "commit", "-qm", "inner")
            oid = _git(inner, "rev-parse", "HEAD").stdout.strip()
            _git(repo, "update-index", "--add", "--cacheinfo",
                 f"160000,{oid},ios/Taption/Vendor/inner")
            _git(repo, "commit", "-qm", "add missing unmapped gitlink")
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=add_missing_gitlink)
            self.assertEqual(completed.returncode, 7, completed.stderr + completed.stdout)
            self.assertFalse((out / "manifest.json").exists())

    def test_mismatched_unmapped_gitlink_fails_closed(self) -> None:
        def add_mismatched_gitlink(repo: Path) -> None:
            inner = repo.parent / "inner"
            inner.mkdir()
            _git(inner, "init", "-q")
            (inner / "f.txt").write_text("v1\n")
            _git(inner, "add", "-A")
            _git(inner, "commit", "-qm", "inner-v1")
            expected = _git(inner, "rev-parse", "HEAD").stdout.strip()
            (inner / "f.txt").write_text("v2\n")
            _git(inner, "add", "-A")
            _git(inner, "commit", "-qm", "inner-v2")
            checkout = repo / "ios/Taption/Vendor/inner"
            checkout.parent.mkdir(parents=True, exist_ok=True)
            shutil.copytree(inner, checkout)
            _git(repo, "update-index", "--add", "--cacheinfo",
                 f"160000,{expected},ios/Taption/Vendor/inner")
            _git(repo, "commit", "-qm", "add mismatched unmapped gitlink")
        with tempfile.TemporaryDirectory() as d:
            completed, out = drive_live(Path(d), mutate_repo=add_mismatched_gitlink)
            self.assertEqual(completed.returncode, 7, completed.stderr + completed.stdout)
            self.assertFalse((out / "manifest.json").exists())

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
