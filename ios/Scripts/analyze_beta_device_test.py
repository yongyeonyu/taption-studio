#!/usr/bin/env python3
import argparse
import json
from pathlib import Path


def iter_records(path: Path):
    with path.open("r", encoding="utf-8") as handle:
        for line_number, line in enumerate(handle, start=1):
            line = line.strip()
            if not line:
                continue
            try:
                yield line_number, json.loads(line)
            except json.JSONDecodeError as exc:
                yield line_number, {"event": "invalid_json", "error": str(exc)}


def field(record, name, default=None):
    return record.get(name, default)


def find_artifact(artifact_dir: Path | None, filename: str) -> Path | None:
    if not artifact_dir or not filename:
        return None
    direct = artifact_dir / filename
    if direct.exists():
        return direct
    matches = list(artifact_dir.rglob(filename))
    return matches[0] if matches else None


def main() -> int:
    parser = argparse.ArgumentParser(description="Analyze Taption beta device test proof logs.")
    parser.add_argument("--log", required=True, type=Path)
    parser.add_argument("--artifact-dir", type=Path)
    parser.add_argument("--summary", type=Path)
    parser.add_argument("--require-ok", action="store_true")
    args = parser.parse_args()

    records = list(iter_records(args.log))
    completed = [record for _, record in records if field(record, "event") == "beta_device_test_completed"]
    failed = [record for _, record in records if field(record, "event") == "beta_device_test_failed"]
    assertions = [record for _, record in records if field(record, "event") == "beta_device_test_assertion"]
    snapshots = [record for _, record in records if field(record, "event") == "beta_device_test_visual_snapshot"]
    workflow_completed = [
        record
        for _, record in records
        if str(field(record, "event", "")).startswith("beta_device_test_")
        and str(field(record, "event", "")).endswith("_completed")
    ]

    failures: list[str] = []
    if not completed:
        failures.append("missing_completed_event")
    elif field(completed[-1], "status") != "ok":
        failures.append(f"completed_status_{field(completed[-1], 'status', 'missing')}")

    if failed:
        failures.append(f"failed_event_count_{len(failed)}")

    assertion_failures = [record for record in assertions if field(record, "status") != "ok"]
    if assertion_failures:
        failures.append(f"assertion_failure_count_{len(assertion_failures)}")

    workflow_failures = [record for record in workflow_completed if field(record, "status") != "ok"]
    if workflow_failures:
        failures.append(f"workflow_failure_count_{len(workflow_failures)}")

    snapshot_failures = [
        record for record in snapshots
        if field(record, "status") not in ("ok",)
    ]
    if snapshot_failures:
        failures.append(f"visual_snapshot_failure_count_{len(snapshot_failures)}")

    missing_snapshot_files = []
    for record in snapshots:
        filename = str(field(record, "filename", ""))
        if field(record, "status") == "ok" and args.artifact_dir and not find_artifact(args.artifact_dir, filename):
            missing_snapshot_files.append(filename)
    if missing_snapshot_files:
        failures.append(f"missing_snapshot_files_{len(missing_snapshot_files)}")

    summary = {
        "log": str(args.log),
        "artifact_dir": str(args.artifact_dir) if args.artifact_dir else "",
        "record_count": len(records),
        "completed_count": len(completed),
        "completed_status": field(completed[-1], "status") if completed else "",
        "workflow_completed_count": len(workflow_completed),
        "workflow_failure_count": len(workflow_failures),
        "failed_event_count": len(failed),
        "assertion_count": len(assertions),
        "assertion_failure_count": len(assertion_failures),
        "visual_snapshot_count": len(snapshots),
        "visual_snapshot_failure_count": len(snapshot_failures),
        "missing_snapshot_files": missing_snapshot_files,
        "failures": failures,
    }

    text = json.dumps(summary, ensure_ascii=False, indent=2, sort_keys=True)
    print(text)
    if args.summary:
        args.summary.write_text(text + "\n", encoding="utf-8")

    if args.require_ok and failures:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
