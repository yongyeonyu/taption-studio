#!/usr/bin/env python3
"""Run or plan TaptionUITests only when a connected physical iPad is available."""

from __future__ import annotations

import argparse
from datetime import UTC, datetime
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from typing import Any


DEFAULT_TEST_FILTERS = [
    "TaptionUITests/TaptionUITests/testEditorAutomationIdentifiersExist",
]

DEFAULT_SKIP_TEST_FILTERS = [
    # This harness owns only TaptionUITests. Under a Release configuration the
    # unit-test target's @testable import otherwise forces the Release app
    # module to be rebuilt with ENABLE_TESTABILITY and can fail before the
    # requested physical UI test starts.
    "TaptionTests",
]


def load_real_touch_filters() -> list[str]:
    """Import LANE A filters from lib/test_lane_manifest.py (pure, device-free)."""
    manifest_path = Path(__file__).resolve().with_name("lib") / "test_lane_manifest.py"
    spec = importlib.util.spec_from_file_location("test_lane_manifest", manifest_path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load manifest at {manifest_path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return list(module.real_touch_test_filters())

PROOF_BOUNDARY = [
    "This harness runs TaptionUITests/XCUITest on a connected physical iPad only.",
    "status=skipped_no_connected_ipad is a recorded skip, not simulator proof.",
    "Host Automation Mode preflight must pass or warn before xcodebuild starts.",
    "status=skipped_host_automation_preflight is host readiness failure, not app UX proof.",
    "XCUITest can collect fixture, log, screenshot, tap, and drag proof.",
    "XCUITest does not replace physical multi-touch, real external keyboard, or manual feel proof.",
    "--lane real-touch runs LANE A REAL_TOUCH_XCUI_TESTS; per-test outcome unknown means the test never ran (no false pass).",
]

RECOVERY_COMMAND = "ios/Scripts/enable_xcui_host_automation.sh"


def run_command(command: list[str], cwd: Path, output_path: Path | None = None) -> dict[str, Any]:
    completed = subprocess.run(
        command,
        cwd=cwd,
        check=False,
        text=True,
        capture_output=True,
    )
    if output_path is not None:
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(completed.stdout + completed.stderr, encoding="utf-8")
    return {
        "command": command,
        "exit_code": completed.returncode,
        "stdout": completed.stdout,
        "stderr": completed.stderr,
        "output_path": str(output_path) if output_path else None,
    }


def copy_text_or_run_command(
    *,
    fixture_path: Path | None,
    command: list[str],
    cwd: Path,
    output_path: Path,
    dry_run: bool,
) -> dict[str, Any]:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    if fixture_path is not None:
        text = fixture_path.read_text(encoding="utf-8")
        output_path.write_text(text, encoding="utf-8")
        return {
            "command": command,
            "command_text": quote_shell(command),
            "exit_code": 0,
            "output_path": str(output_path),
            "fixture_path": str(fixture_path),
            "dry_run_skipped": False,
            "stdout": text,
            "stderr": "",
        }
    if dry_run:
        return {
            "command": command,
            "command_text": quote_shell(command),
            "exit_code": None,
            "output_path": str(output_path),
            "fixture_path": None,
            "dry_run_skipped": True,
            "stdout": "",
            "stderr": "",
        }
    return run_command(command, cwd, output_path)


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""


def write_json(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def classify_developer_tools_status(text: str) -> dict[str, Any]:
    lower = text.lower()
    enabled = "developer mode is currently enabled" in lower
    disabled = "developer mode is currently disabled" in lower
    return {
        "developer_tools_security_enabled": enabled,
        "developer_tools_security_disabled": disabled,
        "developer_tools_status_excerpt": " ".join(text.split())[:240],
    }


def classify_automation_mode_status(text: str) -> dict[str, Any]:
    lower = text.lower()
    disabled = "automation mode is disabled" in lower
    enabled = "automation mode is enabled" in lower and not disabled
    auth_bypass = "does not require user authentication" in lower
    if enabled:
        status = "enabled"
    elif disabled and auth_bypass:
        status = "disabled_auth_bypass_on_demand"
    elif disabled:
        status = "disabled_authentication_required"
    elif text.strip():
        status = "unknown"
    else:
        status = "not_checked"
    return {
        "automation_mode_status": status,
        "automation_mode_enabled": enabled,
        "automation_mode_disabled": disabled,
        "authentication_bypass_enabled": auth_bypass,
        "automation_mode_status_excerpt": " ".join(text.split())[:240],
    }


def run_host_automation_preflight(
    *,
    repo_root: Path,
    report_dir: Path,
    args: argparse.Namespace,
    required: bool,
) -> dict[str, Any]:
    developer_tools_log = report_dir / "host-developer-tools-security.log"
    automation_mode_log = report_dir / "host-automation-mode.log"
    preflight_json = report_dir / "host-automation-mode-preflight.json"
    preflight_analysis_json = report_dir / "host-automation-mode-preflight-analysis.json"
    developer_tools_command = ["/usr/sbin/DevToolsSecurity", "-status"]
    automation_mode_tool = shutil.which("automationmodetool") or "/usr/bin/automationmodetool"
    automation_mode_command = [automation_mode_tool, "status"]

    base_payload: dict[str, Any] = {
        "required": required,
        "host_developer_tools_security_log": str(developer_tools_log),
        "host_automation_mode_log": str(automation_mode_log),
        "host_automation_preflight_json": str(preflight_json),
        "host_automation_preflight_analysis_json": str(preflight_analysis_json),
        "developer_tools_command": developer_tools_command,
        "developer_tools_command_text": quote_shell(developer_tools_command),
        "automation_mode_command": automation_mode_command,
        "automation_mode_command_text": quote_shell(automation_mode_command),
        "recovery_command": RECOVERY_COMMAND,
        "should_run_xcodebuild": True,
    }

    if not required:
        preflight_payload = {
            "status": "skipped",
            "reason": "not_required_no_connected_ipad",
            "tool_available": bool(shutil.which("automationmodetool")),
            "require_enabled": False,
        }
        write_json(preflight_json, preflight_payload)
        return {
            **base_payload,
            **preflight_payload,
            "automation_preflight_status": "not_required_no_connected_ipad",
            "automation_mode_status": "not_checked",
        }

    developer_result = copy_text_or_run_command(
        fixture_path=args.developer_tools_status_log,
        command=developer_tools_command,
        cwd=repo_root,
        output_path=developer_tools_log,
        dry_run=args.dry_run,
    )
    automation_result = copy_text_or_run_command(
        fixture_path=args.automation_mode_status_log,
        command=automation_mode_command,
        cwd=repo_root,
        output_path=automation_mode_log,
        dry_run=args.dry_run,
    )

    if args.dry_run and args.developer_tools_status_log is None and args.automation_mode_status_log is None:
        preflight_payload = {
            "status": "dry_run_not_executed",
            "reason": "dry_run_preflight_commands_recorded",
            "tool_available": bool(shutil.which("automationmodetool")),
            "require_enabled": False,
        }
        write_json(preflight_json, preflight_payload)
        return {
            **base_payload,
            **preflight_payload,
            "developer_tools_result": developer_result,
            "automation_mode_result": automation_result,
            "automation_preflight_status": "dry_run_not_executed",
            "automation_mode_status": "not_checked",
        }

    developer_flags = classify_developer_tools_status(read_text(developer_tools_log))
    automation_flags = classify_automation_mode_status(read_text(automation_mode_log))
    status = "ready"
    reason = "host_automation_mode_available"
    should_run_xcodebuild = True
    if developer_flags["developer_tools_security_disabled"]:
        status = "blocked"
        reason = "host_developer_tools_security_disabled"
        should_run_xcodebuild = False
    elif automation_flags["automation_mode_status"] == "disabled_authentication_required":
        status = "blocked"
        reason = "host_automation_mode_disabled_authentication_required"
        should_run_xcodebuild = False
    elif automation_flags["automation_mode_status"] == "disabled_auth_bypass_on_demand":
        status = "warning"
        reason = "host_automation_mode_disabled_auth_bypass_on_demand"
    elif not automation_flags["automation_mode_enabled"]:
        status = "blocked"
        reason = "host_automation_mode_status_missing_or_unknown"
        should_run_xcodebuild = False

    preflight_payload = {
        "status": status,
        "reason": reason,
        "tool_available": bool(shutil.which("automationmodetool")),
        "require_enabled": False,
        **developer_flags,
        **automation_flags,
    }
    write_json(preflight_json, preflight_payload)

    audit_command = [
        sys.executable,
        str(repo_root / "ios/Scripts/audit_xcui_automation_mode_preflight.py"),
        "--report-dir",
        str(report_dir),
        "--summary",
        str(preflight_analysis_json),
    ]
    audit_result = run_command(audit_command, repo_root, None)
    if not preflight_analysis_json.exists() and audit_result["stdout"]:
        preflight_analysis_json.write_text(audit_result["stdout"], encoding="utf-8")

    preflight_status = "ready"
    if status == "blocked":
        preflight_status = "blocked"
    elif status == "warning":
        preflight_status = "preflight_needed"

    return {
        **base_payload,
        **preflight_payload,
        "developer_tools_result": developer_result,
        "automation_mode_result": automation_result,
        "audit_command": audit_command,
        "audit_command_text": quote_shell(audit_command),
        "audit_exit_code": audit_result["exit_code"],
        "automation_preflight_status": preflight_status,
        "should_run_xcodebuild": should_run_xcodebuild,
    }


def load_device_list(repo_root: Path, report_dir: Path, fixture_json: Path | None) -> dict[str, Any]:
    if fixture_json is not None:
        return {
            "status": "fixture",
            "command": None,
            "exit_code": 0,
            "json_path": str(fixture_json),
            "log_path": None,
            "payload": json.loads(fixture_json.read_text(encoding="utf-8")),
        }

    with tempfile.NamedTemporaryFile(prefix="taption-devices-", suffix=".json", delete=False) as json_file:
        json_path = Path(json_file.name)
    log_path = report_dir / "devicectl-list-devices.log"
    command = [
        "xcrun",
        "devicectl",
        "list",
        "devices",
        "--json-output",
        str(json_path),
        "--log-output",
        str(log_path),
        "--quiet",
    ]
    result = run_command(command, repo_root)
    payload: dict[str, Any] = {}
    if json_path.exists() and json_path.stat().st_size > 0:
        payload = json.loads(json_path.read_text(encoding="utf-8"))
    return {
        "status": "loaded" if result["exit_code"] == 0 else "failed",
        "command": command,
        "exit_code": result["exit_code"],
        "json_path": str(json_path),
        "log_path": str(log_path),
        "stdout": result["stdout"],
        "stderr": result["stderr"],
        "payload": payload,
    }


def hardware_value(device: dict[str, Any], key: str) -> str:
    value = device.get("hardwareProperties", {}).get(key)
    return value if isinstance(value, str) else ""


def device_name(device: dict[str, Any]) -> str:
    value = device.get("deviceProperties", {}).get("name")
    return value if isinstance(value, str) else ""


def is_physical_ipad(device: dict[str, Any]) -> bool:
    hardware = device.get("hardwareProperties", {})
    device_type = hardware.get("deviceType")
    marketing_name = hardware.get("marketingName")
    reality = hardware.get("reality")
    platform = hardware.get("platform")
    is_ipad = device_type == "iPad" or (
        isinstance(marketing_name, str) and "iPad" in marketing_name
    )
    is_physical = reality in (None, "", "physical")
    return is_ipad and is_physical and platform in (None, "", "iOS", "iPadOS")


def summarize_device(device: dict[str, Any]) -> dict[str, Any]:
    hardware = device.get("hardwareProperties", {})
    connection = device.get("connectionProperties", {})
    identifier = device.get("identifier")
    udid = hardware.get("udid")
    return {
        "identifier": identifier if isinstance(identifier, str) else None,
        "hardware_udid": udid if isinstance(udid, str) else None,
        "name": device_name(device),
        "device_type": hardware.get("deviceType"),
        "marketing_name": hardware.get("marketingName"),
        "platform": hardware.get("platform"),
        "reality": hardware.get("reality"),
        "pairing_state": connection.get("pairingState"),
        "transport_type": connection.get("transportType"),
    }


def select_connected_ipad(
    payload: dict[str, Any],
    requested_device_id: str | None,
) -> tuple[dict[str, Any] | None, dict[str, Any]]:
    devices = payload.get("result", {}).get("devices", [])
    if not isinstance(devices, list):
        devices = []
    ipad_devices = [device for device in devices if isinstance(device, dict) and is_physical_ipad(device)]
    if requested_device_id:
        selected = next(
            (
                device
                for device in ipad_devices
                if device.get("identifier") == requested_device_id
                or hardware_value(device, "udid") == requested_device_id
            ),
            None,
        )
        return selected, {
            "status": "requested_available" if selected else "requested_unavailable",
            "requested_device_id": requested_device_id,
            "physical_ipad_count": len(ipad_devices),
            "available_ipads": [summarize_device(device) for device in ipad_devices],
        }

    selected = ipad_devices[0] if ipad_devices else None
    return selected, {
        "status": "available" if selected else "skipped_no_connected_ipad",
        "physical_ipad_count": len(ipad_devices),
        "available_ipads": [summarize_device(device) for device in ipad_devices],
    }


def quote_shell(command: list[str]) -> str:
    return " ".join(subprocess.list2cmdline([part]) for part in command)


def build_xcodebuild_command(
    ios_root: Path,
    args: argparse.Namespace,
    report_dir: Path,
    destination_id: str,
) -> list[str]:
    result_bundle = args.result_bundle_path or report_dir / "taption-ui-tests.xcresult"
    derived_data_path = args.derived_data_path or ios_root / "build/ConnectedIPadTaptionUITestsDerivedData"
    command = [
        "xcodebuild",
        "test",
        "-project",
        str(ios_root / "taption.xcodeproj"),
        "-scheme",
        args.scheme,
        "-configuration",
        args.configuration,
        "-destination",
        f"platform=iOS,id={destination_id}",
        "-derivedDataPath",
        str(derived_data_path),
        "-parallel-testing-enabled",
        "NO",
        # Headless physical runs must never enter devicectl's host-sysdiagnose
        # sudo prompt. The xcresult and app/device logs remain the canonical
        # failure evidence; collect an explicit diagnose archive separately
        # when an investigation actually requires one.
        "-collect-test-diagnostics",
        "never",
        "-skipPackagePluginValidation",
        "-skipMacroValidation",
        "-resultBundlePath",
        str(result_bundle),
    ]
    command.extend(build_environment_overrides())
    for test_filter in args.test_filter:
        command.append(f"-only-testing:{test_filter}")
    for test_filter in args.skip_test_filter:
        command.append(f"-skip-testing:{test_filter}")
    return command


def build_environment_overrides() -> list[str]:
    """Build-setting overrides that only a restricted host needs.

    Both are OFF by default: a normal `xcodebuild` from Terminal resolves
    packages over the network and lets the compiler sandbox its macro plugin
    server, and neither should be weakened just because this harness exists.

    1. ``TAPTION_SWIFTPM_CACHE_DIR`` — point ``-clonedSourcePackagesDirPath``
       at an already-populated ``SourcePackages`` tree. A fresh derived data
       path otherwise has to clone 18 remote packages, and on a host without
       outbound network that fails as the unhelpful
       ``Could not resolve package dependencies``.
    2. ``TAPTION_DISABLE_NESTED_SANDBOX=1`` — the compiler runs macro
       expansion inside ``sandbox-exec``, and the Xcode "User Script
       Sandboxing" setting wraps script phases in it too. When the *outer*
       environment already denies ``sandbox_apply`` (a CI/agent sandbox), both
       fail with ``sandbox-exec: sandbox_apply: Operation not permitted``,
       which surfaces as the misleading
       ``external macro implementation type 'SwiftMacros.TaskLocalMacro' could
       not be found … produced malformed response``. Neither flag is needed on
       an unrestricted host.
    """
    overrides: list[str] = []
    cache_dir = os.environ.get("TAPTION_SWIFTPM_CACHE_DIR", "").strip()
    if cache_dir:
        overrides.extend(["-clonedSourcePackagesDirPath", cache_dir])
    if os.environ.get("TAPTION_DISABLE_NESTED_SANDBOX", "") == "1":
        overrides.append("OTHER_SWIFT_FLAGS=$(inherited) -disable-sandbox")
        overrides.append("ENABLE_USER_SCRIPT_SANDBOXING=NO")
    return overrides



def summarize_test_results(log_text: str, filters: list[str]) -> dict[str, Any]:
    """Parse per-test pass/fail from an xcodebuild log's 'Test Case' lines.

    Honest by construction: a test that never appears in the log is recorded as
    'unknown' (e.g. run skipped by preflight or no device), never as passed.

    Filters come in two shapes and both must resolve, because the two disagree
    about what the last path component means:

    - ``Target/Class`` — a CLASS filter (the default for this repo's lane
      scripts). xcodebuild still logs one ``Test Case`` line per method, so the
      filter is satisfied by matching every method of that class. Keying the
      outcomes by method name alone made a passing class filter report
      ``unknown``: the log said ``test Case '… testStagedQueueRows…' passed``
      while the summary looked for a *method* named
      ``BatchCaptionQueuePhysicalDeviceUITests`` and found none.
    - ``Target/Class/method`` — a METHOD filter, matched exactly.
    """
    # (class, method) -> verb. Class is the receiver's last dotted component,
    # so `TaptionUITests.BatchCaptionQueuePhysicalDeviceUITests` becomes
    # `BatchCaptionQueuePhysicalDeviceUITests` and lines up with a class filter.
    outcomes: dict[tuple[str, str], str] = {}
    for line in log_text.splitlines():
        stripped = line.strip()
        if not stripped.startswith("Test Case '") or "[" not in stripped or "]" not in stripped:
            continue
        # Example: Test Case '-[TaptionUITests.TaptionUITests testFoo]' passed (1.2 seconds).
        inner = stripped[stripped.index("[") + 1 : stripped.index("]")]
        parts = inner.split(" ")
        if len(parts) < 2:
            continue
        method = parts[-1]
        class_name = parts[-2].split(".")[-1]
        for verb in ("passed", "failed", "skipped"):
            if f"' {verb}" in stripped:
                outcomes[(class_name, method)] = verb
                break
    counts = {"passed": 0, "failed": 0, "skipped": 0, "unknown": 0}
    per_test = []
    for flt in filters:
        segments = [segment for segment in flt.split("/") if segment]
        if len(segments) >= 3:
            class_name, method = segments[-2], segments[-1]
            matched = [(method, outcomes[(class_name, method)])] if (
                class_name, method
            ) in outcomes else []
        else:
            class_name = segments[-1] if segments else flt
            matched = sorted(
                (name, verb) for (owner, name), verb in outcomes.items() if owner == class_name
            )
        # A class filter is one row in the report, so its methods have to be
        # folded into one verb. Failures win, then passes, then skips: a class
        # that both passed and skipped something is reported as passed, and the
        # `matched_methods` breakdown below keeps the skip visible rather than
        # letting the fold hide it.
        verbs = [verb for _, verb in matched]
        if "failed" in verbs:
            outcome = "failed"
        elif "passed" in verbs:
            outcome = "passed"
        elif "skipped" in verbs:
            outcome = "skipped"
        else:
            outcome = "unknown"
        counts[outcome] += 1
        per_test.append({
            "filter": flt,
            "method": class_name if len(segments) < 3 else f"{class_name}/{segments[-1]}",
            "outcome": outcome,
            "matched_methods": [{"method": name, "outcome": verb} for name, verb in matched],
        })
    return {"counts": counts, "per_test": per_test}


def classify_xcodebuild_outcome(
    exit_code: int,
    log_text: str,
    test_summary: dict[str, Any] | None,
) -> dict[str, Any]:
    counts = (test_summary or {}).get("counts", {})
    executed_count = sum(
        int(counts.get(key, 0))
        for key in ("passed", "failed", "skipped")
    )
    if exit_code == 0:
        return {
            "category": "passed",
            "reason": "xcodebuild_and_requested_tests_passed",
            "requested_tests_executed": executed_count > 0,
            "executed_test_count": executed_count,
            "product_verdict": "passed",
            "recovery": None,
        }
    if "Timed out while enabling automation mode." in log_text:
        return {
            "category": "device_ui_automation_prerequisite",
            "reason": "timed_out_enabling_device_ui_automation",
            "requested_tests_executed": False,
            "executed_test_count": executed_count,
            "product_verdict": "not_evaluated",
            "recovery": (
                "On the iPad enable Settings > Developer > Enable UI Automation, "
                "keep the device unlocked, then rerun this harness."
            ),
        }
    if "Testing cancelled because the build failed." in log_text:
        return {
            "category": "build_failure",
            "reason": "test_bundle_build_failed_before_execution",
            "requested_tests_executed": executed_count > 0,
            "executed_test_count": executed_count,
            "product_verdict": "not_evaluated",
            "recovery": "Resolve the build error and rerun the same requested filters.",
        }
    return {
        "category": "test_or_harness_failure",
        "reason": "xcodebuild_failed_requires_product_or_harness_classification",
        "requested_tests_executed": executed_count > 0,
        "executed_test_count": executed_count,
        "product_verdict": "unclassified",
        "recovery": "Inspect the xcresult, xcodebuild log, and current-session app log before assigning a product verdict.",
    }


def current_git_sha(repo_root: Path) -> str:
    result = run_command(["git", "-C", str(repo_root), "rev-parse", "HEAD"], repo_root)
    return result["stdout"].strip() if result["exit_code"] == 0 else ""


def write_manifest(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo-root", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--run-id")
    parser.add_argument("--report-dir", type=Path)
    parser.add_argument("--manifest-path", type=Path)
    parser.add_argument("--device-list-json", type=Path)
    parser.add_argument("--device-id", default=os.environ.get("DEVICE_ID"))
    parser.add_argument("--xcode-destination-id")
    parser.add_argument(
        "--scheme",
        default=os.environ.get("SCHEME", "TaptionPhysicalUITests"),
    )
    parser.add_argument("--configuration", default=os.environ.get("CONFIGURATION", "Debug"))
    parser.add_argument("--derived-data-path", type=Path)
    parser.add_argument("--result-bundle-path", type=Path)
    parser.add_argument("--xcodebuild-log-path", type=Path)
    parser.add_argument("--test-filter", action="append", default=[])
    parser.add_argument(
        "--skip-test-filter",
        action="append",
        default=list(DEFAULT_SKIP_TEST_FILTERS),
    )
    parser.add_argument(
        "--lane",
        choices=["default", "real-touch"],
        default="default",
        help="'real-touch' runs the full LANE A REAL_TOUCH_XCUI_TESTS set from the manifest.",
    )
    parser.add_argument(
        "--all-real-touch",
        action="store_true",
        help="Alias for --lane real-touch: run every LANE A real-touch XCUITest.",
    )
    parser.add_argument("--developer-tools-status-log", type=Path)
    parser.add_argument("--automation-mode-status-log", type=Path)
    parser.add_argument("--dry-run", action="store_true")
    return parser


def main() -> int:
    args = build_parser().parse_args()
    repo_root = args.repo_root.resolve()
    ios_root = repo_root / "ios"
    run_id = args.run_id or f"{datetime.now(UTC).strftime('%Y%m%dT%H%M%SZ')}-connected-ipad-taption-ui-tests"
    # DEX-203: resolve to an ABSOLUTE path so xcodebuild's -resultBundlePath
    # (resolved against the repo-root cwd) and the Python-written summary land in
    # the SAME directory instead of splitting between repo-root Reports/ and
    # ios/Reports/.
    report_dir = (args.report_dir or ios_root / "Reports/BetaDeviceTest" / run_id).resolve()
    manifest_path = args.manifest_path or report_dir / "connected-ipad-taption-ui-tests.json"
    xcodebuild_log_path = args.xcodebuild_log_path or report_dir / "taption-ui-tests-xcodebuild.log"
    report_dir.mkdir(parents=True, exist_ok=True)
    lane = "real-touch" if args.all_real_touch else args.lane
    if not args.test_filter:
        if lane == "real-touch":
            args.test_filter = load_real_touch_filters()
        else:
            args.test_filter = list(DEFAULT_TEST_FILTERS)

    device_list = load_device_list(repo_root, report_dir, args.device_list_json)
    selected_device, device_check = select_connected_ipad(device_list["payload"], args.device_id)
    connected_ipad_present = selected_device is not None

    command: list[str] | None = None
    xcode_result: dict[str, Any] | None = None
    status = "skipped_no_connected_ipad"
    exit_code = 0
    destination_id: str | None = None
    selected_summary = summarize_device(selected_device) if selected_device else None
    host_automation_preflight = run_host_automation_preflight(
        repo_root=repo_root,
        report_dir=report_dir,
        args=args,
        required=connected_ipad_present,
    )

    if connected_ipad_present:
        device_identifier = selected_device.get("identifier")
        hardware_udid = hardware_value(selected_device, "udid")
        destination_id = args.xcode_destination_id or hardware_udid or (
            device_identifier if isinstance(device_identifier, str) else None
        )
        if destination_id is None:
            status = "device_destination_unavailable"
            exit_code = 2
        elif not host_automation_preflight["should_run_xcodebuild"]:
            status = "skipped_host_automation_preflight"
            exit_code = 4
        else:
            command = build_xcodebuild_command(ios_root, args, report_dir, destination_id)
            if args.dry_run:
                status = "command_available"
            else:
                xcode_result = run_command(command, repo_root, xcodebuild_log_path)
                status = "passed" if xcode_result["exit_code"] == 0 else "failed"
                exit_code = int(xcode_result["exit_code"])

    test_summary: dict[str, Any] | None = None
    xcodebuild_outcome: dict[str, Any] | None = None
    if xcode_result is not None:
        xcodebuild_log = read_text(xcodebuild_log_path)
        test_summary = summarize_test_results(xcodebuild_log, args.test_filter)
        xcodebuild_outcome = classify_xcodebuild_outcome(
            int(xcode_result["exit_code"]),
            xcodebuild_log,
            test_summary,
        )
        write_json(report_dir / "real-touch-lane-summary.json", {
            "lane": lane,
            "run_id": run_id,
            "status": status,
            "xcodebuild_outcome": xcodebuild_outcome,
            **test_summary,
        })

    payload = {
        "schema_version": 1,
        "run_id": run_id,
        "git_sha": current_git_sha(repo_root),
        "status": status,
        "dry_run": args.dry_run,
        "lane": lane,
        "connected_ipad_present": connected_ipad_present,
        "simulator_substituted": False,
        "ui_test_harness_required_for_applicable_proof": connected_ipad_present,
        "command_available": command is not None,
        "selected_device": selected_summary,
        "xcode_destination_id": destination_id,
        "test_filters": args.test_filter,
        "skip_test_filters": args.skip_test_filter,
        "test_summary": test_summary,
        "xcodebuild_outcome": xcodebuild_outcome,
        "device_list": {
            "status": device_list["status"],
            "exit_code": device_list["exit_code"],
            "json_path": device_list["json_path"],
            "log_path": device_list["log_path"],
        },
        "device_check": device_check,
        "command": command,
        "command_text": quote_shell(command) if command else None,
        "xcodebuild_log_path": str(xcodebuild_log_path) if command else None,
        "xcodebuild_exit_code": xcode_result["exit_code"] if xcode_result else None,
        "host_developer_tools_security_log": host_automation_preflight["host_developer_tools_security_log"],
        "host_automation_mode_log": host_automation_preflight["host_automation_mode_log"],
        "host_automation_preflight_json": host_automation_preflight["host_automation_preflight_json"],
        "host_automation_preflight_analysis_json": host_automation_preflight[
            "host_automation_preflight_analysis_json"
        ],
        "automation_mode_status": host_automation_preflight["automation_mode_status"],
        "automation_preflight_status": host_automation_preflight["automation_preflight_status"],
        "host_automation_preflight": host_automation_preflight,
        "proof_boundary": PROOF_BOUNDARY,
    }
    write_manifest(manifest_path, payload)
    print(json.dumps(payload, indent=2, sort_keys=True))
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
