#!/usr/bin/env python3

from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("lib") / "xcode_logging.sh"


class XcodeLoggingTests(unittest.TestCase):
    def make_environment(self, root: Path, provider: str) -> tuple[dict[str, str], Path]:
        fake_bin = root / "bin"
        fake_bin.mkdir()
        command_log = root / "commands.log"
        xcodebuild = fake_bin / "xcodebuild"
        xcodebuild.write_text(
            "#!/usr/bin/env bash\n"
            "set -euo pipefail\n"
            'printf "%s\\n" "$*" >> "$FAKE_COMMAND_LOG"\n'
            'if [[ " $* " == *" -showBuildSettings "* ]]; then\n'
            '  printf "    PRODUCT_BUNDLE_IDENTIFIER = com.taption.fixture\\n"\n'
            "fi\n",
            encoding="utf-8",
        )
        xcodebuild.chmod(0o755)

        environment = os.environ.copy()
        environment.update(
            {
                "PATH": f"{fake_bin}:{environment['PATH']}",
                "FAKE_COMMAND_LOG": str(command_log),
                "TAPTION_XCODEBUILD_PACKAGE_AUTH_PROVIDER": provider,
            }
        )
        return environment, command_log

    def test_quiet_runner_allows_explicitly_empty_provider(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            environment, command_log = self.make_environment(root, "")
            log_path = root / "build.log"
            completed = subprocess.run(
                [
                    "bash",
                    "-c",
                    'source "$1"; run_xcodebuild_quiet "$2" -project fixture.xcodeproj build',
                    "bash",
                    str(SCRIPT),
                    str(log_path),
                ],
                check=False,
                env=environment,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)
            command = command_log.read_text(encoding="utf-8")
            self.assertNotIn("-packageAuthorizationProvider", command)
            manifest = json.loads(
                Path(f"{log_path}.json").read_text(encoding="utf-8")
            )
            self.assertEqual(manifest["exit_status"], 0)

    def test_quiet_runner_keeps_default_provider(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            environment, command_log = self.make_environment(root, "netrc")
            completed = subprocess.run(
                [
                    "bash",
                    "-c",
                    'source "$1"; run_xcodebuild_quiet "$2" -scheme Taption build',
                    "bash",
                    str(SCRIPT),
                    str(root / "build.log"),
                ],
                check=False,
                env=environment,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)
            self.assertIn(
                "-packageAuthorizationProvider netrc",
                command_log.read_text(encoding="utf-8"),
            )

    def test_build_setting_lookup_allows_empty_provider(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            environment, command_log = self.make_environment(root, "")
            completed = subprocess.run(
                [
                    "bash",
                    "-c",
                    'source "$1"; read_xcode_build_setting PRODUCT_BUNDLE_IDENTIFIER "$2" -project fixture.xcodeproj',
                    "bash",
                    str(SCRIPT),
                    str(root / "settings.log"),
                ],
                check=False,
                env=environment,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)
            self.assertEqual(completed.stdout.strip(), "com.taption.fixture")
            self.assertNotIn(
                "-packageAuthorizationProvider",
                command_log.read_text(encoding="utf-8"),
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)
