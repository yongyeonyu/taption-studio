#!/usr/bin/env python3
"""Locks that the console-capture PID discovery loop survives `set -euo
pipefail` when the on-device process has not registered yet.

`grep` (and a transiently failing `xcrun devicectl device info processes`,
plausible under concurrent multi-agent device use) exits non-zero when no
line matches yet — the ordinary case on the loop's first iterations, before
the just-launched app shows up in `devicectl device info processes`. With
`pipefail`, that failure propagates through the pipeline into the
`LAUNCHED_PID="$(...)"` assignment, and bash's `set -e` then aborts the WHOLE
script immediately and silently. Reproduced twice on a real device as an
orphaned console-capture background job with zero script output. This test
extracts the exact shipped assignment (not a reimplementation) and proves it
survives a `grep`-miss under `set -euo pipefail`.
"""
from __future__ import annotations

import re
import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("run_beta_device_test.sh")


def extract_pid_discovery_assignment() -> str:
    text = SCRIPT.read_text(encoding="utf-8")
    match = re.search(
        r'LAUNCHED_PID="\$\(\n(?:.*\n)*?\s*\)"\n',
        text,
    )
    assert match, "could not find the LAUNCHED_PID discovery assignment in run_beta_device_test.sh"
    snippet = match.group(0)
    assert "xcrun devicectl device info processes" in snippet
    return snippet


class ConsolePidDiscoverySurvivesSetETests(unittest.TestCase):
    def run_snippet_under_set_e(self, *, grep_matches: bool) -> subprocess.CompletedProcess[str]:
        assignment = extract_pid_discovery_assignment()
        with tempfile.TemporaryDirectory() as temp:
            bin_dir = Path(temp) / "bin"
            bin_dir.mkdir()
            # Fake `xcrun` that only understands the one subcommand this
            # snippet calls, printing a processes table that either does or
            # does not contain a line the real grep pattern would match.
            table_line = (
                "858   /Taption Tests.app/Taption Tests\n" if grep_matches else "858   /Taption Tests.app/OtherThing\n"
            )
            (bin_dir / "xcrun").write_text(
                textwrap.dedent(
                    f"""\
                    #!/usr/bin/env bash
                    if [[ "$1 $2 $3" == "devicectl device info" ]]; then
                      printf '%s' "{table_line}"
                      exit 0
                    fi
                    exit 0
                    """
                ),
                encoding="utf-8",
            )
            (bin_dir / "xcrun").chmod(0o755)

            script_path = Path(temp) / "harness.sh"
            script_path.write_text(
                textwrap.dedent(
                    """\
                    #!/usr/bin/env bash
                    set -euo pipefail
                    DEVICE_ID="fake-device"
                    SCHEME="TaptionPhysicalUITests"
                    UI_TEST_HOST_PRODUCT_NAME="Taption Tests"
                    CONSOLE_LAUNCH_BG_PID=$$
                    CONSOLE_PID_DISCOVERY_LOG_PATH="/dev/null"
                    """
                )
                + assignment
                + textwrap.dedent(
                    """\
                    echo "REACHED_AFTER_ASSIGNMENT"
                    echo "LAUNCHED_PID=[$LAUNCHED_PID]"
                    """
                ),
                encoding="utf-8",
            )
            script_path.chmod(0o755)
            env = {"PATH": f"{bin_dir}:/usr/bin:/bin"}
            return subprocess.run(
                ["bash", str(script_path)],
                check=False,
                text=True,
                capture_output=True,
                env=env,
            )

    def test_snippet_contains_the_set_e_safety_guard(self) -> None:
        assignment = extract_pid_discovery_assignment()
        self.assertIn("|| true", assignment)

    def test_survives_a_grep_miss_under_set_e_and_pipefail(self) -> None:
        completed = self.run_snippet_under_set_e(grep_matches=False)
        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        self.assertIn("REACHED_AFTER_ASSIGNMENT", completed.stdout)
        self.assertIn("LAUNCHED_PID=[]", completed.stdout)

    def test_still_discovers_the_pid_on_a_grep_hit(self) -> None:
        completed = self.run_snippet_under_set_e(grep_matches=True)
        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        self.assertIn("REACHED_AFTER_ASSIGNMENT", completed.stdout)
        self.assertIn("LAUNCHED_PID=[858]", completed.stdout)


if __name__ == "__main__":
    unittest.main()
