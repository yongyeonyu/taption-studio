#!/usr/bin/env python3
"""Real-schema tests for the remote cold-namespace absence probe (PR19 rev14).

rev13's probe was fail-open: any errored/failed direct-target `devicectl device info
files` result was treated as proof the namespace was absent, and a SUCCESSFUL listing
of the exact target with an empty files array was also treated as absent. These tests
drive the probe with a devicectl stand-in (DEVICECTL_FILES_BIN) emitting the REAL
devicectl JSON schema (`info.outcome`, `result.files[]` with relativePath/resources/
metadata) and lock the hardened contract:

  * exit 12 — a successful direct listing of the target (even empty) is PRESENT.
  * exit 13 — an invalid/disconnected device, permission/query failure, malformed
    JSON, or non-success outcome on the known parent cannot prove absence.
  * exit 0  — absence proven ONLY by a successful known-parent listing whose entries
    do not include the exact namespace relative path.
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
PROBE = REPO_ROOT / "ios/Scripts/probe_remote_cold_namespace.sh"

TARGET_DIR = "Library/Caches/TaptionBetaDeviceTest/reuse-teststamp-ns-reuse0-rep1"
KNOWN_PARENT = "Library/Caches"
TARGET_REL = "TaptionBetaDeviceTest/reuse-teststamp-ns-reuse0-rep1"

# Real devicectl failure payload for an invalid device (Dex rev13: CoreDeviceError 1000,
# outcome failed). devicectl also exits nonzero, but the schema is included so the probe
# is exercised against the real failure shape, not a bare nonzero.
INVALID_DEVICE_JSON = json.dumps({
    "error": {
        "code": 1000,
        "domain": "com.apple.dt.CoreDeviceError",
        "userInfo": {"NSLocalizedDescription": {"string": "The specified device was not found."}},
    },
    "info": {"outcome": "failed", "commandType": "device.info.files"},
})

# A successful, EMPTY listing of the exact target namespace.
EMPTY_TARGET_SUCCESS_JSON = json.dumps({
    "info": {"outcome": "success", "commandType": "device.info.files"},
    "result": {"files": []},
})

# A successful listing of the exact target namespace that contains files.
NONEMPTY_TARGET_SUCCESS_JSON = json.dumps({
    "info": {"outcome": "success"},
    "result": {"files": [{
        "relativePath": "canonical.mp4", "name": "canonical.mp4",
        "resources": {"isDirectory": False, "isReadable": True},
        "metadata": {"size": 1861234567},
    }]},
})

# A successful known-parent (Library/Caches) listing that does NOT contain the target.
PARENT_SUCCESS_ABSENT_JSON = json.dumps({
    "info": {"outcome": "success"},
    "result": {"files": [
        {"relativePath": "Snapshots", "name": "Snapshots",
         "resources": {"isDirectory": True, "isReadable": True}, "metadata": {}},
        {"relativePath": "WebKit", "name": "WebKit",
         "resources": {"isDirectory": True, "isReadable": True}, "metadata": {}},
    ]},
})

# A successful known-parent listing whose recursive entries DO include the target.
PARENT_SUCCESS_PRESENT_JSON = json.dumps({
    "info": {"outcome": "success"},
    "result": {"files": [
        {"relativePath": TARGET_REL, "name": "reuse-teststamp-ns-reuse0-rep1",
         "resources": {"isDirectory": True, "isReadable": True}, "metadata": {}},
    ]},
})

# A parent listing that returns rc 0 but a non-success / malformed body.
PARENT_MALFORMED_JSON = json.dumps({"info": {"outcome": "failed"}, "result": {}})


FAKE_DEVICECTL = textwrap.dedent(
    """\
    #!/usr/bin/env bash
    # args: <subdirectory> <json-output-path>
    sub="$1"; out="$2"
    if [[ "$sub" == "$FAKE_TARGET_DIR" ]]; then
      [[ -n "${FAKE_TARGET_JSON:-}" ]] && printf '%s' "$FAKE_TARGET_JSON" > "$out"
      exit "${FAKE_TARGET_RC:-0}"
    elif [[ "$sub" == "$FAKE_PARENT_DIR" ]]; then
      [[ -n "${FAKE_PARENT_JSON:-}" ]] && printf '%s' "$FAKE_PARENT_JSON" > "$out"
      exit "${FAKE_PARENT_RC:-0}"
    fi
    exit 1
    """
)


def run_probe(tmp: Path, *, target_rc: int = 0, target_json: str = "",
              parent_rc: int = 0, parent_json: str = "",
              target_dir: str = TARGET_DIR) -> subprocess.CompletedProcess:
    fake = tmp / "fake_devicectl.sh"
    fake.write_text(FAKE_DEVICECTL)
    fake.chmod(0o755)
    env = {
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
        "DEVICE_ID": "fake-device",
        "BUNDLE_ID": "com.taption.app",
        "REMOTE_TEST_DIR": target_dir,
        "REMOTE_NAMESPACE_PARENT": KNOWN_PARENT,
        "REMOTE_NAMESPACE_PROBE_JSON": str(tmp / "probe.json"),
        "REMOTE_NAMESPACE_PARENT_PROBE_JSON": str(tmp / "probe.parent.json"),
        "DEVICECTL_FILES_BIN": str(fake),
        "FAKE_TARGET_DIR": target_dir,
        "FAKE_PARENT_DIR": KNOWN_PARENT,
        "FAKE_TARGET_RC": str(target_rc),
        "FAKE_TARGET_JSON": target_json,
        "FAKE_PARENT_RC": str(parent_rc),
        "FAKE_PARENT_JSON": parent_json,
    }
    return subprocess.run(
        ["bash", str(PROBE)], check=False, text=True, capture_output=True, env=env,
    )


class ProbeRemoteColdNamespaceTests(unittest.TestCase):
    def test_absent_verified_via_successful_parent_listing(self) -> None:
        # Target does not exist (devicectl errors on it); the known parent lists
        # successfully and does not contain the target -> ABSENT (exit 0).
        with tempfile.TemporaryDirectory() as d:
            result = run_probe(Path(d),
                               target_rc=1, target_json=INVALID_DEVICE_JSON,
                               parent_rc=0, parent_json=PARENT_SUCCESS_ABSENT_JSON)
            self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
            self.assertIn("absent", result.stdout)

    def test_invalid_device_failed_json_fails_closed(self) -> None:
        # Dex rev13 failure 2: an invalid device (CoreDeviceError 1000, outcome failed)
        # returned "absent". Both target and parent fail -> cannot prove absence (exit 13).
        with tempfile.TemporaryDirectory() as d:
            result = run_probe(Path(d),
                               target_rc=1, target_json=INVALID_DEVICE_JSON,
                               parent_rc=1, parent_json=INVALID_DEVICE_JSON)
            self.assertEqual(result.returncode, 13, result.stderr + result.stdout)
            self.assertIn("probe FAILED", result.stderr)

    def test_existing_empty_target_is_present(self) -> None:
        # Dex rev13 failure 3: a successful listing of the exact target with files=[]
        # returned "absent". A successful direct listing means PRESENT (exit 12).
        with tempfile.TemporaryDirectory() as d:
            result = run_probe(Path(d),
                               target_rc=0, target_json=EMPTY_TARGET_SUCCESS_JSON)
            self.assertEqual(result.returncode, 12, result.stderr + result.stdout)
            self.assertIn("PRESENT", result.stderr)

    def test_nonempty_target_is_present(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            result = run_probe(Path(d),
                               target_rc=0, target_json=NONEMPTY_TARGET_SUCCESS_JSON)
            self.assertEqual(result.returncode, 12, result.stderr + result.stdout)
            self.assertIn("PRESENT", result.stderr)

    def test_parent_query_failure_fails_closed(self) -> None:
        # Target unlistable and the known parent listing fails (permission/query error)
        # -> absence cannot be proven (exit 13).
        with tempfile.TemporaryDirectory() as d:
            result = run_probe(Path(d),
                               target_rc=1, target_json=INVALID_DEVICE_JSON,
                               parent_rc=1, parent_json="")
            self.assertEqual(result.returncode, 13, result.stderr + result.stdout)
            self.assertIn("probe FAILED", result.stderr)

    def test_parent_non_success_outcome_fails_closed(self) -> None:
        # Parent returns rc 0 but a non-success / malformed body -> fail closed (exit 13).
        with tempfile.TemporaryDirectory() as d:
            result = run_probe(Path(d),
                               target_rc=1, target_json=INVALID_DEVICE_JSON,
                               parent_rc=0, parent_json=PARENT_MALFORMED_JSON)
            self.assertEqual(result.returncode, 13, result.stderr + result.stdout)
            self.assertIn("probe FAILED", result.stderr)

    def test_parent_malformed_json_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as d:
            result = run_probe(Path(d),
                               target_rc=1, target_json=INVALID_DEVICE_JSON,
                               parent_rc=0, parent_json="{not json")
            self.assertEqual(result.returncode, 13, result.stderr + result.stdout)
            self.assertIn("probe FAILED", result.stderr)

    def test_target_found_in_parent_listing_is_present(self) -> None:
        # Even when the direct target listing errored, if the successful parent listing
        # includes the exact namespace relative path, it is PRESENT (exit 12).
        with tempfile.TemporaryDirectory() as d:
            result = run_probe(Path(d),
                               target_rc=1, target_json=INVALID_DEVICE_JSON,
                               parent_rc=0, parent_json=PARENT_SUCCESS_PRESENT_JSON)
            self.assertEqual(result.returncode, 12, result.stderr + result.stdout)
            self.assertIn("found in known-parent listing", result.stderr)


if __name__ == "__main__":
    unittest.main()
