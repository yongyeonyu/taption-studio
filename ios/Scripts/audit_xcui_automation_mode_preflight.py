#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


def read_text(path: Path | None) -> str:
    if not path:
        return ""
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""


def load_json(path: Path | None) -> dict[str, Any]:
    if not path:
        return {}
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, json.JSONDecodeError):
        return {}
    return payload if isinstance(payload, dict) else {}


def classify_status(text: str) -> dict[str, bool]:
    lower = text.lower()
    disabled = "automation mode is disabled" in lower
    enabled = "automation mode is enabled" in lower and not disabled
    auth_bypass = "does not require user authentication" in lower
    return {
        "automation_mode_enabled": enabled,
        "automation_mode_disabled": disabled,
        "authentication_bypass_enabled": auth_bypass,
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Audit host Automation Mode preflight evidence for physical-device XCUITest."
    )
    parser.add_argument("--report-dir", type=Path)
    parser.add_argument("--status-log", type=Path)
    parser.add_argument("--preflight-json", type=Path)
    parser.add_argument("--require-enabled", action="store_true")
    parser.add_argument("--summary", type=Path)
    args = parser.parse_args()

    report_dir = args.report_dir
    status_log = args.status_log or (report_dir / "host-automation-mode.log" if report_dir else None)
    preflight_json = args.preflight_json or (
        report_dir / "host-automation-mode-preflight.json" if report_dir else None
    )

    status_text = read_text(status_log)
    preflight_payload = load_json(preflight_json)
    status_flags = classify_status(status_text)
    failures: list[str] = []

    if not status_text.strip():
        failures.append("host_automation_mode_status_missing")
    if args.require_enabled and not status_flags["automation_mode_enabled"]:
        if status_flags["automation_mode_disabled"]:
            failures.append("host_automation_mode_disabled")
        else:
            failures.append("host_automation_mode_not_enabled")
    if preflight_payload.get("status") == "blocked":
        failures.append(str(preflight_payload.get("reason") or "host_automation_mode_preflight_blocked"))

    summary = {
        "report_dir": str(report_dir) if report_dir else "",
        "status_log": str(status_log) if status_log else "",
        "status_log_exists": bool(status_text.strip()),
        "preflight_json": str(preflight_json) if preflight_json else "",
        "preflight_json_exists": bool(preflight_payload),
        "preflight_status": str(preflight_payload.get("status") or ""),
        "preflight_reason": str(preflight_payload.get("reason") or ""),
        "require_enabled": args.require_enabled,
        "automation_mode_enabled": status_flags["automation_mode_enabled"],
        "automation_mode_disabled": status_flags["automation_mode_disabled"],
        "authentication_bypass_enabled": status_flags["authentication_bypass_enabled"],
        "status_excerpt": " ".join(status_text.split())[:240],
        "failures": failures,
    }
    text = json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True)
    print(text)
    if args.summary:
        args.summary.write_text(text + "\n", encoding="utf-8")
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
