#!/usr/bin/env python3
"""Regression tests for premium cross-device evidence verification."""

from __future__ import annotations

import json
import subprocess
import tempfile
from pathlib import Path


SCRIPT_DIR = Path(__file__).resolve().parent
VERIFY_SCRIPT = SCRIPT_DIR / "verify_premium_cross_device_evidence.py"
BUNDLE_ID = "com.soseolgayumossi.iPadSubtitleEditor"
PRODUCT_ID = "com.soseolgayumossi.easycaption.removeads"
VERSION = "00.00.03"
BUILD = "2"


def write_json(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, separators=(",", ":")), encoding="utf-8")


def write_jsonl(path: Path, events: list[dict]) -> None:
    with path.open("w", encoding="utf-8") as handle:
        for event in events:
            handle.write(json.dumps(event, separators=(",", ":")) + "\n")


def write_app_metadata(
    path: Path,
    device_identifier: str,
    *,
    version: str = VERSION,
    build: str = BUILD,
    bundle_id: str = BUNDLE_ID,
) -> None:
    write_json(
        path,
        {
            "result": {
                "deviceIdentifier": device_identifier,
                "matchingBundleIdentifier": bundle_id,
                "apps": [
                    {
                        "bundleIdentifier": bundle_id,
                        "bundleVersion": build,
                        "name": "Taption",
                        "version": version,
                    }
                ],
            }
        },
    )


def launch(
    timestamp: str = "2026-06-02T00:00:01.000Z",
    *,
    backend: str = "storekit",
    version: str = VERSION,
    build: str = BUILD,
) -> dict:
    return {
        "event": "app_launched",
        "timestamp": timestamp,
        "version": version,
        "build": build,
        "premium_backend_mode": backend,
    }


def transaction_listener(timestamp: str = "2026-06-02T00:00:02.000Z") -> dict:
    return {
        "event": "remove_ads_transaction_updates_started",
        "timestamp": timestamp,
        "product_id": PRODUCT_ID,
        "entitlement": "remove_ads",
        "status": "listening",
    }


def restore_started(timestamp: str = "2026-06-02T00:00:02.500Z") -> dict:
    return {
        "event": "remove_ads_entitlement_restore_started",
        "timestamp": timestamp,
        "product_id": PRODUCT_ID,
        "entitlement": "remove_ads",
        "context": "launch",
        "status": "started",
    }


def storekit_result(
    status: str,
    context: str,
    *,
    purchase_state: str,
    entitlement_state: str,
    source: str,
    ads_removed: bool,
    timestamp: str = "2026-06-02T00:00:03.000Z",
    message: str = "",
) -> dict:
    return {
        "event": "remove_ads_storekit_result",
        "timestamp": timestamp,
        "product_id": PRODUCT_ID,
        "status": status,
        "context": context,
        "purchase_state": purchase_state,
        "entitlement_state": entitlement_state,
        "source": source,
        "ads_removed": ads_removed,
        "message": message,
    }


def purchase_state_changed(timestamp: str = "2026-06-02T00:00:03.100Z") -> dict:
    return {
        "event": "purchase_state_changed",
        "timestamp": timestamp,
        "state": "active",
        "source": "storekit",
        "purchase_state": "remove_ads",
        "ads_removed": True,
    }


def make_valid_fixture(root: Path) -> dict[str, dict[str, Path]]:
    paths: dict[str, dict[str, Path]] = {}
    for label in ["fresh_a", "fresh_b", "purchase", "cross", "restore"]:
        paths[label] = {
            "log": root / f"{label}.jsonl",
            "app": root / f"{label}-app.json",
        }

    write_app_metadata(paths["fresh_a"]["app"], "device-a")
    write_app_metadata(paths["fresh_b"]["app"], "device-b")
    write_app_metadata(paths["purchase"]["app"], "device-a")
    write_app_metadata(paths["cross"]["app"], "device-b")
    write_app_metadata(paths["restore"]["app"], "device-a")

    fresh_free_result = storekit_result(
        "not_purchased",
        "launch",
        purchase_state="free",
        entitlement_state="inactive",
        source="default_free",
        ads_removed=False,
    )
    write_jsonl(paths["fresh_a"]["log"], [launch(), transaction_listener(), restore_started(), fresh_free_result])
    write_jsonl(paths["fresh_b"]["log"], [launch(), transaction_listener(), restore_started(), fresh_free_result])
    write_jsonl(
        paths["purchase"]["log"],
        [
            launch(),
            transaction_listener(),
            storekit_result(
                "purchased",
                "manual_purchase",
                purchase_state="remove_ads",
                entitlement_state="active",
                source="storekit",
                ads_removed=True,
            ),
            purchase_state_changed(),
        ],
    )
    write_jsonl(
        paths["cross"]["log"],
        [
            launch(),
            transaction_listener(),
            restore_started(),
            storekit_result(
                "restored",
                "launch",
                purchase_state="remove_ads",
                entitlement_state="active",
                source="storekit",
                ads_removed=True,
            ),
        ],
    )
    write_jsonl(
        paths["restore"]["log"],
        [
            launch(),
            transaction_listener(),
            restore_started(),
            storekit_result(
                "restored",
                "manual_restore",
                purchase_state="remove_ads",
                entitlement_state="active",
                source="storekit",
                ads_removed=True,
            ),
        ],
    )
    return paths


def verifier_command(paths: dict[str, dict[str, Path]]) -> list[str]:
    return [
        str(VERIFY_SCRIPT),
        "--fresh-free-a",
        str(paths["fresh_a"]["log"]),
        "--fresh-free-a-app",
        str(paths["fresh_a"]["app"]),
        "--fresh-free-b",
        str(paths["fresh_b"]["log"]),
        "--fresh-free-b-app",
        str(paths["fresh_b"]["app"]),
        "--purchase",
        str(paths["purchase"]["log"]),
        "--purchase-app",
        str(paths["purchase"]["app"]),
        "--cross-device",
        str(paths["cross"]["log"]),
        "--cross-device-app",
        str(paths["cross"]["app"]),
        "--restore",
        str(paths["restore"]["log"]),
        "--restore-app",
        str(paths["restore"]["app"]),
        "--expected-version",
        VERSION,
        "--expected-build",
        BUILD,
        "--min-timestamp",
        "2026-06-01T23:59:59Z",
    ]


def run_verifier(paths: dict[str, dict[str, Path]]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(verifier_command(paths), text=True, capture_output=True, check=False)


def expect_pass(paths: dict[str, dict[str, Path]]) -> None:
    result = run_verifier(paths)
    if result.returncode != 0:
        raise AssertionError(f"expected verifier pass, got {result.returncode}: {result.stderr}")
    if "PASS:" not in result.stdout:
        raise AssertionError(f"expected PASS output, got: {result.stdout!r}")


def expect_fail(paths: dict[str, dict[str, Path]], message: str) -> None:
    result = run_verifier(paths)
    if result.returncode == 0:
        raise AssertionError("expected verifier failure")
    if message not in result.stderr:
        raise AssertionError(f"expected failure containing {message!r}, got: {result.stderr!r}")


def with_fixture(test_body) -> None:
    with tempfile.TemporaryDirectory() as temporary_directory:
        paths = make_valid_fixture(Path(temporary_directory))
        test_body(paths)


def test_valid_cross_device_fixture_passes() -> None:
    with_fixture(expect_pass)


def test_rejects_same_log_file_reuse() -> None:
    def body(paths: dict[str, dict[str, Path]]) -> None:
        paths["purchase"]["log"] = paths["fresh_a"]["log"]
        expect_fail(paths, "reuses the same file")

    with_fixture(body)


def test_rejects_same_device_purchase_and_cross_device_evidence() -> None:
    def body(paths: dict[str, dict[str, Path]]) -> None:
        write_app_metadata(paths["cross"]["app"], "device-a")
        expect_fail(paths, "purchase and cross-device proof must come from different devices")

    with_fixture(body)


def test_rejects_stale_role_event_before_latest_launch() -> None:
    def body(paths: dict[str, dict[str, Path]]) -> None:
        write_jsonl(
            paths["purchase"]["log"],
            [
                launch("2026-06-02T00:00:01.000Z"),
                storekit_result(
                    "purchased",
                    "manual_purchase",
                    purchase_state="remove_ads",
                    entitlement_state="active",
                    source="storekit",
                    ads_removed=True,
                ),
                purchase_state_changed(),
                launch("2026-06-02T00:00:10.000Z"),
                transaction_listener("2026-06-02T00:00:11.000Z"),
            ],
        )
        expect_fail(paths, "purchase: missing remove_ads_storekit_result after latest app_launched")

    with_fixture(body)


def test_rejects_app_metadata_version_mismatch() -> None:
    def body(paths: dict[str, dict[str, Path]]) -> None:
        write_app_metadata(paths["cross"]["app"], "device-b", version="00.00.04")
        expect_fail(paths, "cross-device: app metadata version mismatch")

    with_fixture(body)


def test_rejects_debug_local_unlock_fallback() -> None:
    def body(paths: dict[str, dict[str, Path]]) -> None:
        write_jsonl(
            paths["purchase"]["log"],
            [
                launch(),
                transaction_listener(),
                storekit_result(
                    "purchased",
                    "manual_purchase",
                    purchase_state="remove_ads",
                    entitlement_state="active",
                    source="storekit",
                    ads_removed=True,
                    message="Debug local unlock activated after purchase tap.",
                ),
                purchase_state_changed(),
            ],
        )
        expect_fail(paths, "debug local unlock fallback message found")

    with_fixture(body)


def test_rejects_missing_fresh_free_on_second_device() -> None:
    def body(paths: dict[str, dict[str, Path]]) -> None:
        write_jsonl(
            paths["fresh_b"]["log"],
            [
                launch(),
                transaction_listener(),
                restore_started(),
                storekit_result(
                    "restored",
                    "launch",
                    purchase_state="remove_ads",
                    entitlement_state="active",
                    source="storekit",
                    ads_removed=True,
                ),
            ],
        )
        expect_fail(paths, "fresh-free-b: missing remove_ads_storekit_result")

    with_fixture(body)


def main() -> None:
    tests = [
        test_valid_cross_device_fixture_passes,
        test_rejects_same_log_file_reuse,
        test_rejects_same_device_purchase_and_cross_device_evidence,
        test_rejects_stale_role_event_before_latest_launch,
        test_rejects_app_metadata_version_mismatch,
        test_rejects_debug_local_unlock_fallback,
        test_rejects_missing_fresh_free_on_second_device,
    ]
    for test in tests:
        test()
        print(f"PASS: {test.__name__}")


if __name__ == "__main__":
    main()
