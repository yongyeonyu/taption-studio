#!/usr/bin/env python3
"""App Store Connect credential resolution and validation.

One place decides which Issuer ID, Key ID and `.p8` file the TestFlight pipeline
uses. That matters because the failure mode being guarded against is silent:
an upload run with the wrong Issuer ID looks identical to a correct one until
Apple answers 401 at the very end, after a 20-minute archive.

Non-secret values live in `ios/Config/AppStoreConnect.json` (committed). The
private key never does — it stays in one of the standard directories, named
`AuthKey_<KEY_ID>.p8`. Environment overrides (`ASC_API_KEY`,
`ASC_API_ISSUER`) are honoured but are reported as overrides, so a run can
prove which value it actually used.

Run directly for the resolved view:

    python3 ios/Scripts/appstoreconnect_config.py --repo-root .
    python3 ios/Scripts/appstoreconnect_config.py --ipa build/x.ipa
"""

from __future__ import annotations

import argparse
import json
import plistlib
import re
import subprocess
import sys
import zipfile
from pathlib import Path
from typing import Any, Iterable

CONFIG_RELATIVE_PATH = Path("ios/Config/AppStoreConnect.json")
REQUIRED_CONFIG_KEYS = ("issuerID", "keyID", "bundleID", "teamID")

UUID_RE = re.compile(
    r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
)
# Apple key IDs are 10 upper-case alphanumerics.
KEY_ID_RE = re.compile(r"^[A-Z0-9]{10}$")


class ConfigError(Exception):
    """The declaration itself is missing or malformed."""


def key_search_dirs(home: Path | None = None) -> list[Path]:
    """The directories App Store Connect tooling looks in, in priority order."""
    home = home or Path.home()
    return [
        Path("./private_keys"),
        home / "private_keys",
        home / ".appstoreconnect" / "private_keys",
    ]


def machine_issuer_path(home: Path | None = None) -> Path:
    """Where this machine already records the Issuer ID, if it does.

    The Issuer ID is opaque: Apple assigns it, it is not derived from the Key ID,
    and nothing about its shape says whether it is right. `229c124e-...-3180eb81ff25`
    and `229c124e-...-3181eb81ff25` are both well-formed UUIDs and only one
    authenticates. That makes a hand-typed Issuer ID a silent 401 waiting to
    happen, so whenever the machine keeps its own copy we compare against it
    instead of trusting the committed value.
    """
    home = home or Path.home()
    return home / ".appstoreconnect" / "issuer-id.txt"


def read_machine_issuer(home: Path | None = None) -> str | None:
    """The Issuer ID recorded on this machine, or None when there is no record."""
    path = machine_issuer_path(home)
    try:
        value = path.read_text(encoding="utf-8").strip()
    except OSError:
        return None
    return value or None


def load_config(repo_root: Path) -> dict[str, Any]:
    """Read and structurally validate the committed declaration."""
    path = repo_root / CONFIG_RELATIVE_PATH
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as error:
        raise ConfigError(f"missing config: {path}") from error
    except json.JSONDecodeError as error:
        raise ConfigError(f"config is not valid JSON: {path}: {error}") from error
    if not isinstance(payload, dict):
        raise ConfigError(f"config must be a JSON object: {path}")

    missing = [name for name in REQUIRED_CONFIG_KEYS if not str(payload.get(name) or "").strip()]
    if missing:
        raise ConfigError(f"config missing required key(s): {', '.join(missing)}")
    return payload


def is_uuid(value: str) -> bool:
    return bool(UUID_RE.match(value or ""))


def is_key_id(value: str) -> bool:
    return bool(KEY_ID_RE.match(value or ""))


def resolve_key_path(key_id: str, search_dirs: Iterable[Path] | None = None) -> Path | None:
    """`AuthKey_<KEY_ID>.p8` in the first search directory that has it."""
    if not key_id:
        return None
    filename = f"AuthKey_{key_id}.p8"
    for directory in search_dirs if search_dirs is not None else key_search_dirs():
        candidate = directory / filename
        if candidate.is_file():
            return candidate
    return None


def key_is_ec_p256(path: Path) -> bool:
    """True when openssl parses the file as a 256-bit EC private key.

    Output is never captured into the result: the point is the shape, not the
    key material.
    """
    if not path.is_file():
        return False
    try:
        completed = subprocess.run(
            ["openssl", "pkey", "-in", str(path), "-noout", "-text"],
            capture_output=True,
            text=True,
            timeout=20,
        )
    except (OSError, subprocess.SubprocessError):
        return False
    if completed.returncode != 0:
        return False
    return "256 bit" in completed.stdout and "priv:" in completed.stdout


def read_ipa_identity(ipa_path: Path) -> dict[str, str]:
    """Bundle id, short version and build number actually inside the IPA.

    Reading the packaged Info.plist is the only way to prove the uploaded bytes
    match the candidate; the project file only states intent.
    """
    if not ipa_path.is_file():
        raise ConfigError(f"IPA not found: {ipa_path}")
    try:
        with zipfile.ZipFile(ipa_path) as archive:
            names = [
                name
                for name in archive.namelist()
                if re.match(r"^Payload/[^/]+\.app/Info\.plist$", name)
            ]
            if not names:
                raise ConfigError(f"no Payload/*.app/Info.plist in {ipa_path}")
            raw = archive.read(sorted(names)[0])
    except zipfile.BadZipFile as error:
        raise ConfigError(f"not a zip archive: {ipa_path}: {error}") from error

    try:
        plist = plistlib.loads(raw)
    except Exception as error:  # plistlib raises several unrelated types
        raise ConfigError(f"cannot parse packaged Info.plist: {error}") from error

    return {
        "bundleID": str(plist.get("CFBundleIdentifier") or ""),
        "version": str(plist.get("CFBundleShortVersionString") or ""),
        "build": str(plist.get("CFBundleVersion") or ""),
    }


def read_project_target_settings(
    project_path: Path, target: str, configuration: str = "Release"
) -> dict[str, str]:
    """Build settings of one target, from the project file.

    Necessary because a naive "the project's PRODUCT_BUNDLE_IDENTIFIER" is
    ambiguous: the app target and its test targets deliberately differ
    (`com.taption.studio` vs `com.taption.studioTests`). Resolving through the
    target's own configuration list is the only way to ask about *the app*.

    Returns an empty dict when the target or configuration cannot be resolved,
    so the caller reports "unknown" rather than guessing.
    """
    try:
        text = project_path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return {}

    # The configuration list is the one annotated with this target's name.
    list_match = re.search(
        r"([0-9A-Fa-f]{6,})\s*/\*\s*Build configuration list for PBXNativeTarget \""
        + re.escape(target)
        + r"\"\s*\*/ = \{(.*?)\n\t\t\};",
        text,
        re.DOTALL,
    )
    if not list_match:
        return {}
    list_body = list_match.group(2)

    config_ids = re.findall(r"([0-9A-Fa-f]{6,})\s*/\*\s*([^*]+?)\s*\*/", list_body)
    chosen_id = None
    for config_id, config_name in config_ids:
        if config_name.strip() == configuration:
            chosen_id = config_id
            break
    if chosen_id is None:
        return {}

    block = re.search(
        chosen_id + r"\s*/\*[^*]*\*/ = \{(.*?)\n\t\t\};", text, re.DOTALL
    )
    if not block:
        return {}
    body = block.group(1)

    settings: dict[str, str] = {}
    for name, raw_value in re.findall(r"([A-Z_][A-Z0-9_]*)\s*=\s*([^;]+);", body):
        settings[name] = raw_value.strip().strip('"')
    return settings


def resolve(repo_root: Path, env: dict[str, str] | None = None,
            home: Path | None = None) -> dict[str, Any]:
    """Everything the pipeline needs, plus every problem found on the way.

    `problems` is a list of `{"gate", "detail"}` so the caller can report all
    failures at once instead of stopping at the first one.
    """
    env = env if env is not None else {}
    problems: list[dict[str, str]] = []

    try:
        config = load_config(repo_root)
    except ConfigError as error:
        return {
            "ok": False,
            "problems": [{"gate": "config", "detail": str(error)}],
            "config_path": str(repo_root / CONFIG_RELATIVE_PATH),
        }

    issuer_env = (env.get("ASC_API_ISSUER") or "").strip()
    key_env = (env.get("ASC_API_KEY") or "").strip()
    issuer_id = issuer_env or str(config["issuerID"]).strip()
    key_id = key_env or str(config["keyID"]).strip()

    if not is_uuid(issuer_id):
        problems.append({"gate": "issuer_id_format",
                         "detail": f"Issuer ID is not a UUID: {issuer_id!r}"})
    if not is_key_id(key_id):
        problems.append({"gate": "key_id_format",
                         "detail": f"Key ID is not 10 upper-case alphanumerics: {key_id!r}"})

    key_path = resolve_key_path(key_id, key_search_dirs(home))
    if key_path is None:
        searched = ", ".join(str(d) for d in key_search_dirs(home))
        problems.append({"gate": "key_file",
                         "detail": f"AuthKey_{key_id}.p8 not found in: {searched}"})
    elif not key_is_ec_p256(key_path):
        problems.append({"gate": "key_file_format",
                         "detail": f"{key_path} is not a 256-bit EC private key"})

    # Two records of one credential must not disagree silently. When the machine
    # keeps its own copy, a mismatch means one of the two was typed by hand.
    machine_issuer = read_machine_issuer(home)
    if machine_issuer is not None and machine_issuer != issuer_id:
        problems.append({
            "gate": "issuer_drift",
            "detail": f"committed Issuer ID {issuer_id!r} != {machine_issuer_path(home)} "
                      f"{machine_issuer!r}",
        })

    return {
        "ok": not problems,
        "problems": problems,
        "config_path": str(repo_root / CONFIG_RELATIVE_PATH),
        "issuerID": issuer_id,
        "keyID": key_id,
        "bundleID": str(config["bundleID"]).strip(),
        "teamID": str(config["teamID"]).strip(),
        "keyPath": str(key_path) if key_path else None,
        # Which value actually won, so a run can prove it did not drift from
        # the committed declaration.
        "issuerSource": "environment" if issuer_env else "config",
        "keySource": "environment" if key_env else "config",
        "machineIssuer": machine_issuer,
        "envOverridesConfig": bool(issuer_env and issuer_env != str(config["issuerID"]).strip())
        or bool(key_env and key_env != str(config["keyID"]).strip()),
    }


def _parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--repo-root", default=".")
    parser.add_argument("--ipa", help="also report the identity inside this IPA")
    parser.add_argument("--json", action="store_true", help="machine-readable output")
    parser.add_argument(
        "--project-settings",
        nargs="?",
        const="",
        metavar="TARGET",
        help="print the target's Release build settings as KEY=VALUE lines "
             "(default target: the config's scheme)",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = _parse_args(argv)
    repo_root = Path(args.repo_root).resolve()

    if args.project_settings is not None:
        target = args.project_settings
        if not target:
            try:
                target = str(load_config(repo_root).get("scheme") or "Taption")
            except ConfigError as error:
                print(f"error: {error}", file=sys.stderr)
                return 1
        settings = read_project_target_settings(
            repo_root / "ios" / "taption.xcodeproj" / "project.pbxproj", target
        )
        if not settings:
            print(f"error: cannot resolve target {target!r} Release settings",
                  file=sys.stderr)
            return 1
        for key in (
            "PRODUCT_BUNDLE_IDENTIFIER",
            "DEVELOPMENT_TEAM",
            "MARKETING_VERSION",
            "CURRENT_PROJECT_VERSION",
        ):
            print(f"{key}={settings.get(key, '')}")
        return 0

    result = resolve(repo_root)

    if args.ipa:
        try:
            result["ipa"] = read_ipa_identity(Path(args.ipa))
            ipa_identity = result["ipa"]
            if ipa_identity["bundleID"] != result.get("bundleID"):
                result["problems"].append({
                    "gate": "ipa_bundle_id",
                    "detail": f"IPA bundle id {ipa_identity['bundleID']!r} "
                              f"!= config {result.get('bundleID')!r}",
                })
                result["ok"] = False
        except ConfigError as error:
            result["problems"].append({"gate": "ipa", "detail": str(error)})
            result["ok"] = False

    if args.json:
        print(json.dumps(result, indent=2, sort_keys=True))
    else:
        print(f"config    : {result.get('config_path')}")
        if "issuerID" in result:
            print(f"issuer ID : {result['issuerID']}  (from {result['issuerSource']})")
            print(f"key ID    : {result['keyID']}  (from {result['keySource']})")
            print(f"key file  : {result.get('keyPath') or '<not found>'}")
            print(f"bundle ID : {result.get('bundleID')}")
            print(f"team ID   : {result.get('teamID')}")
            print(f"machine   : {result.get('machineIssuer') or '<no local record'}")
        if result.get("envOverridesConfig"):
            print("NOTE      : environment overrides differ from the committed config")
        if result.get("ipa"):
            ipa_identity = result["ipa"]
            print(f"IPA       : {ipa_identity['bundleID']} "
                  f"{ipa_identity['version']} ({ipa_identity['build']})")
        if result["problems"]:
            print("problems  :")
            for problem in result["problems"]:
                print(f"  - {problem['gate']}: {problem['detail']}")
        else:
            print("problems  : none")

    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
