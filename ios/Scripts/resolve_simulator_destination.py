#!/usr/bin/env python3
"""Resolve an xcodebuild simulator destination against `simctl list -j`."""

from __future__ import annotations

import argparse
import json
import sys
from typing import Any


def destination_fields(destination: str) -> dict[str, str]:
    fields: dict[str, str] = {}
    for component in destination.split(","):
        key, separator, value = component.strip().partition("=")
        if separator and key:
            fields[key] = value
    return fields


def runtime_version(runtime_identifier: str) -> str:
    marker = "SimRuntime.iOS-"
    if marker not in runtime_identifier:
        return ""
    return runtime_identifier.rsplit(marker, 1)[-1].replace("-", ".")


def resolve_simulator_udid(payload: dict[str, Any], destination: str) -> str:
    fields = destination_fields(destination)
    explicit_id = fields.get("id", "").strip()
    if explicit_id:
        return explicit_id

    name = fields.get("name", "").strip()
    target_os = fields.get("OS", "").strip()
    if not name:
        raise ValueError(f"destination has neither id nor name: {destination}")

    matches: list[tuple[str, str]] = []
    for runtime, devices in payload.get("devices", {}).items():
        current_os = runtime_version(str(runtime))
        if not current_os:
            continue
        if target_os and target_os != "latest" and current_os != target_os:
            continue
        for raw_device in devices:
            if not isinstance(raw_device, dict):
                continue
            if raw_device.get("isAvailable") is not True:
                continue
            if str(raw_device.get("name") or "") != name:
                continue
            udid = str(raw_device.get("udid") or "").strip()
            if udid:
                matches.append((current_os, udid))

    if not matches:
        raise ValueError(f"no available simulator matches destination: {destination}")
    if target_os == "latest" or not target_os:
        matches.sort(key=lambda item: tuple(int(part) for part in item[0].split(".")), reverse=True)
    return matches[0][1]


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--destination", required=True)
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    try:
        payload = json.load(sys.stdin)
        print(resolve_simulator_udid(payload, args.destination))
    except (ValueError, json.JSONDecodeError) as error:
        print(str(error), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
