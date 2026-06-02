#!/usr/bin/env python3
"""Validate StoreKit premium cross-device proof automation logs.

This verifier is intentionally strict. It does not prove an Apple account by
itself; it only rejects collected JSONL bundles that are too weak for the
release-gate checklist.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import json
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable


PRODUCT_ID = "com.soseolgayumossi.easycaption.removeads"
APP_BUNDLE_ID = "com.soseolgayumossi.iPadSubtitleEditor"
STOREKIT_EVENTS = {
    "remove_ads_entitlement_restore_started",
    "remove_ads_transaction_updates_started",
    "purchase_state_changed",
    "remove_ads_storekit_result",
}


@dataclass(frozen=True)
class AppMetadata:
    label: str
    path: Path
    device_identifier: str
    bundle_identifier: str
    version: str
    build: str


@dataclass(frozen=True)
class LogBundle:
    label: str
    path: Path
    app_metadata: AppMetadata
    events: list[dict]


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Verify collected premium cross-device proof JSONL logs."
    )
    parser.add_argument(
        "--fresh-free-a",
        required=True,
        help="JSONL proving fresh free launch on proof device A.",
    )
    parser.add_argument(
        "--fresh-free-a-app",
        required=True,
        help="devicectl app metadata JSON captured with --fresh-free-a.",
    )
    parser.add_argument(
        "--fresh-free-b",
        required=True,
        help="JSONL proving fresh free launch on proof device B.",
    )
    parser.add_argument(
        "--fresh-free-b-app",
        required=True,
        help="devicectl app metadata JSON captured with --fresh-free-b.",
    )
    parser.add_argument("--purchase", required=True, help="JSONL proving manual purchase on device A.")
    parser.add_argument(
        "--purchase-app",
        required=True,
        help="devicectl app metadata JSON captured with --purchase.",
    )
    parser.add_argument(
        "--cross-device",
        required=True,
        help="JSONL proving same-account entitlement on device B.",
    )
    parser.add_argument(
        "--cross-device-app",
        required=True,
        help="devicectl app metadata JSON captured with --cross-device.",
    )
    parser.add_argument(
        "--restore",
        required=True,
        help="JSONL proving restore after reinstall on at least one device.",
    )
    parser.add_argument(
        "--restore-app",
        required=True,
        help="devicectl app metadata JSON captured with --restore.",
    )
    parser.add_argument(
        "--expected-bundle-id",
        default=APP_BUNDLE_ID,
        help="Bundle identifier required in every app metadata JSON.",
    )
    parser.add_argument(
        "--expected-version",
        help="Optional CFBundleShortVersionString required in every app_launched event used.",
    )
    parser.add_argument(
        "--expected-build",
        help="Optional CFBundleVersion required in every app_launched event used.",
    )
    parser.add_argument(
        "--min-timestamp",
        help="Optional ISO-8601 lower bound for every latest app_launched timestamp.",
    )
    return parser.parse_args()


def load_app_metadata(label: str, path_value: str) -> AppMetadata:
    path = Path(path_value)
    if not path.is_file():
        fail(f"{label}: app metadata file does not exist: {path}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        fail(f"{label}: invalid app metadata JSON: {error}")

    result = data.get("result")
    if not isinstance(result, dict):
        fail(f"{label}: app metadata missing result object")
    device_identifier = result.get("deviceIdentifier")
    apps = result.get("apps")
    if not isinstance(device_identifier, str) or not device_identifier:
        fail(f"{label}: app metadata missing deviceIdentifier")
    if not isinstance(apps, list) or not apps or not isinstance(apps[0], dict):
        fail(f"{label}: app metadata missing installed app record")

    app = apps[0]
    bundle_identifier = app.get("bundleIdentifier")
    version = app.get("version")
    build = app.get("bundleVersion")
    if not isinstance(bundle_identifier, str) or not bundle_identifier:
        fail(f"{label}: app metadata missing bundleIdentifier")
    if not isinstance(version, str) or not version:
        fail(f"{label}: app metadata missing app version")
    if not isinstance(build, str) or not build:
        fail(f"{label}: app metadata missing bundleVersion")

    return AppMetadata(
        label=label,
        path=path,
        device_identifier=device_identifier,
        bundle_identifier=bundle_identifier,
        version=version,
        build=build,
    )


def load_jsonl(label: str, path_value: str, app_metadata: AppMetadata) -> LogBundle:
    path = Path(path_value)
    if not path.is_file():
        fail(f"{label}: file does not exist: {path}")

    events: list[dict] = []
    with path.open("r", encoding="utf-8") as handle:
        for line_number, raw_line in enumerate(handle, start=1):
            line = raw_line.strip()
            if not line:
                continue
            try:
                value = json.loads(line)
            except json.JSONDecodeError as error:
                fail(f"{label}: invalid JSON on line {line_number}: {error}")
            if isinstance(value, dict):
                events.append(value)

    if not events:
        fail(f"{label}: no JSON object events found")
    return LogBundle(label=label, path=path, app_metadata=app_metadata, events=events)


def fail(message: str) -> None:
    print(f"FAIL: {message}", file=sys.stderr)
    raise SystemExit(1)


def event_name(event: dict) -> str:
    value = event.get("event")
    return value if isinstance(value, str) else ""


def find_events(bundle: LogBundle, name: str) -> list[dict]:
    return [event for event in bundle.events if event_name(event) == name]


def latest_launch_index(bundle: LogBundle) -> int:
    for index in range(len(bundle.events) - 1, -1, -1):
        if event_name(bundle.events[index]) == "app_launched":
            return index
    fail(f"{bundle.label}: missing app_launched")


def events_after_latest_launch(bundle: LogBundle) -> list[dict]:
    return bundle.events[latest_launch_index(bundle) + 1 :]


def find_events_after_latest_launch(bundle: LogBundle, name: str) -> list[dict]:
    return [event for event in events_after_latest_launch(bundle) if event_name(event) == name]


def require_event(bundle: LogBundle, name: str, *, after_latest_launch: bool = False) -> dict:
    matches = (
        find_events_after_latest_launch(bundle, name)
        if after_latest_launch
        else find_events(bundle, name)
    )
    if not matches:
        suffix = " after latest app_launched" if after_latest_launch else ""
        fail(f"{bundle.label}: missing event {name}{suffix}")
    return matches[-1]


def require_any_event(
    bundle: LogBundle,
    name: str,
    predicate,
    detail: str,
    *,
    after_latest_launch: bool = False,
) -> dict:
    events = (
        find_events_after_latest_launch(bundle, name)
        if after_latest_launch
        else find_events(bundle, name)
    )
    for event in reversed(events):
        if predicate(event):
            return event
    suffix = " after latest app_launched" if after_latest_launch else ""
    fail(f"{bundle.label}: missing {name}{suffix} where {detail}")


def require_launch(
    bundle: LogBundle,
    expected_version: str | None,
    expected_build: str | None,
) -> dict:
    launch = require_event(bundle, "app_launched")
    if launch.get("premium_backend_mode") != "storekit":
        fail(
            f"{bundle.label}: app_launched premium_backend_mode must be storekit "
            f"(got {launch.get('premium_backend_mode')!r})"
        )
    if expected_version and launch.get("version") != expected_version:
        fail(f"{bundle.label}: app_launched version mismatch")
    if expected_build and launch.get("build") != expected_build:
        fail(f"{bundle.label}: app_launched build mismatch")
    return launch


def require_app_metadata_matches(
    bundle: LogBundle,
    launch: dict,
    expected_bundle_id: str,
    expected_version: str | None,
    expected_build: str | None,
) -> None:
    metadata = bundle.app_metadata
    if metadata.bundle_identifier != expected_bundle_id:
        fail(f"{bundle.label}: app metadata bundle identifier mismatch")
    if expected_version and metadata.version != expected_version:
        fail(f"{bundle.label}: app metadata version mismatch")
    if expected_build and metadata.build != expected_build:
        fail(f"{bundle.label}: app metadata build mismatch")
    if launch.get("version") != metadata.version:
        fail(f"{bundle.label}: app_launched version does not match app metadata")
    if launch.get("build") != metadata.build:
        fail(f"{bundle.label}: app_launched build does not match app metadata")


def reject_debug_fallback(bundle: LogBundle) -> None:
    for event in bundle.events:
        message = event.get("message")
        if isinstance(message, str) and "Debug local unlock" in message:
            fail(f"{bundle.label}: debug local unlock fallback message found")
        if event.get("premium_backend_mode") == "local_unlock":
            fail(f"{bundle.label}: local_unlock backend mode found")


def require_product_id(event: dict, label: str) -> None:
    product_id = event.get("product_id")
    if product_id is not None and product_id != PRODUCT_ID:
        fail(f"{label}: wrong product_id {product_id!r}")


def require_fresh_free(bundle: LogBundle) -> None:
    result = require_any_event(
        bundle,
        "remove_ads_storekit_result",
        lambda event: event.get("status") == "not_purchased"
        and event.get("context") == "launch"
        and event.get("purchase_state") == "free"
        and event.get("entitlement_state") == "inactive",
        "status=not_purchased context=launch purchase_state=free entitlement_state=inactive",
        after_latest_launch=True,
    )
    require_product_id(result, bundle.label)


def require_purchase(bundle: LogBundle) -> None:
    purchase = require_any_event(
        bundle,
        "remove_ads_storekit_result",
        lambda event: event.get("status") == "purchased"
        and event.get("context") == "manual_purchase"
        and event.get("source") == "storekit"
        and event.get("purchase_state") == "remove_ads"
        and event.get("ads_removed") is True,
        "status=purchased context=manual_purchase source=storekit purchase_state=remove_ads",
        after_latest_launch=True,
    )
    require_product_id(purchase, bundle.label)
    require_any_event(
        bundle,
        "purchase_state_changed",
        lambda event: event.get("state") == "active"
        and event.get("source") == "storekit"
        and event.get("purchase_state") == "remove_ads"
        and event.get("ads_removed") is True,
        "state=active source=storekit purchase_state=remove_ads",
        after_latest_launch=True,
    )


def require_cross_device(bundle: LogBundle) -> None:
    restore_started = require_event(
        bundle,
        "remove_ads_entitlement_restore_started",
        after_latest_launch=True,
    )
    require_product_id(restore_started, bundle.label)
    require_event(
        bundle,
        "remove_ads_transaction_updates_started",
        after_latest_launch=True,
    )
    entitlement = require_any_event(
        bundle,
        "remove_ads_storekit_result",
        lambda event: event.get("status") in {"restored", "purchased"}
        and event.get("context") in {"launch", "transaction_update"}
        and event.get("purchase_state") == "remove_ads"
        and event.get("ads_removed") is True,
        "status=restored|purchased context=launch|transaction_update purchase_state=remove_ads",
        after_latest_launch=True,
    )
    require_product_id(entitlement, bundle.label)


def require_restore(bundle: LogBundle) -> None:
    restored = require_any_event(
        bundle,
        "remove_ads_storekit_result",
        lambda event: event.get("status") == "restored"
        and event.get("context") in {"manual_restore", "launch"}
        and event.get("purchase_state") == "remove_ads"
        and event.get("ads_removed") is True,
        "status=restored context=manual_restore|launch purchase_state=remove_ads",
        after_latest_launch=True,
    )
    require_product_id(restored, bundle.label)


def require_storekit_events_are_fresh(bundle: LogBundle) -> None:
    later_storekit = [
        event
        for event in events_after_latest_launch(bundle)
        if event_name(event) in STOREKIT_EVENTS
    ]
    if not later_storekit:
        fail(f"{bundle.label}: no StoreKit evidence after latest app_launched")


def require_not_same_file(bundles: Iterable[LogBundle]) -> None:
    seen: dict[Path, str] = {}
    for bundle in bundles:
        for path, label in [
            (bundle.path, f"{bundle.label} log"),
            (bundle.app_metadata.path, f"{bundle.label} app metadata"),
        ]:
            resolved = path.resolve()
            if resolved in seen:
                fail(f"{label}: reuses the same file as {seen[resolved]}")
            seen[resolved] = label


def require_device_relationships(bundles: list[LogBundle]) -> None:
    fresh_a, fresh_b, purchase, cross_device, restore = bundles
    fresh_device_ids = {
        fresh_a.app_metadata.device_identifier,
        fresh_b.app_metadata.device_identifier,
    }
    if len(fresh_device_ids) != 2:
        fail("fresh-free-a and fresh-free-b must come from different devices")
    if purchase.app_metadata.device_identifier not in fresh_device_ids:
        fail("purchase device must match one of the fresh-free devices")
    if cross_device.app_metadata.device_identifier not in fresh_device_ids:
        fail("cross-device proof must match one of the fresh-free devices")
    if purchase.app_metadata.device_identifier == cross_device.app_metadata.device_identifier:
        fail("purchase and cross-device proof must come from different devices")
    if restore.app_metadata.device_identifier not in fresh_device_ids:
        fail("restore device must match one of the fresh-free devices")


def parse_timestamp(value: str, label: str) -> datetime:
    normalized = value.strip()
    if normalized.endswith("Z"):
        normalized = f"{normalized[:-1]}+00:00"
    try:
        parsed = datetime.fromisoformat(normalized)
    except ValueError:
        fail(f"{label}: invalid timestamp {value!r}")
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def require_min_timestamp(bundle: LogBundle, min_timestamp: datetime | None) -> None:
    if min_timestamp is None:
        return
    launch = require_event(bundle, "app_launched")
    timestamp = launch.get("timestamp")
    if not isinstance(timestamp, str):
        fail(f"{bundle.label}: latest app_launched missing timestamp")
    if parse_timestamp(timestamp, bundle.label) < min_timestamp:
        fail(f"{bundle.label}: latest app_launched timestamp is before --min-timestamp")


def main() -> None:
    args = parse_args()
    bundles = [
        load_jsonl(
            "fresh-free-a",
            args.fresh_free_a,
            load_app_metadata("fresh-free-a", args.fresh_free_a_app),
        ),
        load_jsonl(
            "fresh-free-b",
            args.fresh_free_b,
            load_app_metadata("fresh-free-b", args.fresh_free_b_app),
        ),
        load_jsonl(
            "purchase",
            args.purchase,
            load_app_metadata("purchase", args.purchase_app),
        ),
        load_jsonl(
            "cross-device",
            args.cross_device,
            load_app_metadata("cross-device", args.cross_device_app),
        ),
        load_jsonl(
            "restore",
            args.restore,
            load_app_metadata("restore", args.restore_app),
        ),
    ]
    require_not_same_file(bundles)
    require_device_relationships(bundles)

    min_timestamp = (
        parse_timestamp(args.min_timestamp, "--min-timestamp")
        if args.min_timestamp
        else None
    )

    for bundle in bundles:
        reject_debug_fallback(bundle)
        launch = require_launch(bundle, args.expected_version, args.expected_build)
        require_app_metadata_matches(
            bundle,
            launch,
            args.expected_bundle_id,
            args.expected_version,
            args.expected_build,
        )
        require_min_timestamp(bundle, min_timestamp)
        require_storekit_events_are_fresh(bundle)

    require_fresh_free(bundles[0])
    require_fresh_free(bundles[1])
    require_purchase(bundles[2])
    require_cross_device(bundles[3])
    require_restore(bundles[4])

    print("PASS: premium cross-device evidence logs satisfy the release-gate event checklist")


if __name__ == "__main__":
    main()
