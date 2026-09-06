#!/usr/bin/env python3

from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("run_all_simulator_xcui_tests.sh")


class RunAllSimulatorXCUITestsContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.source = SCRIPT.read_text(encoding="utf-8")

    def test_shell_syntax_is_valid(self) -> None:
        completed = subprocess.run(
            ["bash", "-n", str(SCRIPT)],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)

    def test_build_is_reused_for_test_execution(self) -> None:
        self.assertIn("build-for-testing", self.source)
        self.assertIn("test-without-building", self.source)
        self.assertNotIn("xcode_args+=(test)", self.source)

    def test_noninteractive_package_validation_is_explicit(self) -> None:
        self.assertIn("-skipPackagePluginValidation", self.source)
        self.assertIn("-skipMacroValidation", self.source)

    def test_parallel_workers_are_enabled_with_an_opt_out(self) -> None:
        self.assertIn('PARALLEL_TESTING_ENABLED="${PARALLEL_TESTING_ENABLED:-YES}"', self.source)
        self.assertIn('PARALLEL_WORKER_COUNT="${PARALLEL_WORKER_COUNT:-2}"', self.source)
        self.assertIn('-parallel-testing-worker-count "$PARALLEL_WORKER_COUNT"', self.source)

    def test_optional_timing_manifest_selects_only_the_requested_shard(self) -> None:
        self.assertIn('TIMING_SHARD_MANIFEST="${TIMING_SHARD_MANIFEST:-}"', self.source)
        self.assertIn('SHARD_COUNT="${SHARD_COUNT:-1}"', self.source)
        self.assertIn('SHARD_INDEX="${SHARD_INDEX:-0}"', self.source)
        self.assertIn("Scripts/shard_xcui_test_filters.py", self.source)
        self.assertIn('only_testing_args+=("-only-testing:$test_filter")', self.source)

    def test_privacy_preflight_grants_only_named_services(self) -> None:
        self.assertIn("for service in photos microphone", self.source)
        self.assertIn(
            'simctl privacy "$simulator_udid" grant "$service" com.taption.studio',
            self.source,
        )
        self.assertNotIn("privacy booted grant all", self.source)
        self.assertNotIn('grant "all"', self.source)

    def test_privacy_preflight_installs_built_app_before_grant(self) -> None:
        install_index = self.source.index(
            'simctl install "$simulator_udid" "$app_path"'
        )
        grant_index = self.source.index(
            'simctl privacy "$simulator_udid" grant "$service"'
        )
        self.assertLess(install_index, grant_index)

    def test_simulator_destination_uses_tested_resolver(self) -> None:
        self.assertIn("resolve_simulator_destination.py", self.source)
        self.assertIn("simctl list devices available -j", self.source)

    def test_physical_only_skip_contract_is_preserved(self) -> None:
        self.assertIn("physical_only_tests=(", self.source)
        self.assertIn(
            '"testPhysicalHardwareKeyboardKeepsNormalEditorLayoutDuringInlineEditing"',
            self.source,
        )
        self.assertIn(
            '"testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag"',
            self.source,
        )
        self.assertIn(
            '"testTrackpadDragKeepsMovedFrameAfterRelease"',
            self.source,
        )
        self.assertIn(
            '"testNLEClipTrimHandleTapArmsStagedStateForcedFixture"',
            self.source,
        )
        self.assertIn(
            'base_xcode_args+=("-skip-testing:TaptionUITests/TaptionUITests/$test_name")',
            self.source,
        )

    def test_phone_only_tests_are_excluded_from_ipad_destination(self) -> None:
        self.assertIn("phone_only_tests=(", self.source)
        self.assertIn('if [[ "$DESTINATION" != *"iPhone"* ]]; then', self.source)
        self.assertIn('"testPhoneMoreTabOpensPopupContainingHome"', self.source)
        self.assertIn('"testPhoneLandscapePopupBudgetsStayInsideViewport"', self.source)
        self.assertIn('"testKeyboardFocusedLayoutShowsWaveformEditBar"', self.source)

    def test_bench_fixture_overrides_reach_the_xctest_runner(self) -> None:
        self.assertIn(
            'export TEST_RUNNER_TAPTION_UI_TEST_BENCH_VIDEO="$TAPTION_UI_TEST_BENCH_VIDEO"',
            self.source,
        )
        self.assertIn(
            'export TEST_RUNNER_TAPTION_UI_TEST_BENCH_SRT="$TAPTION_UI_TEST_BENCH_SRT"',
            self.source,
        )

    def test_shared_source_package_cache_is_optional(self) -> None:
        self.assertIn(
            'CLONED_SOURCE_PACKAGES_DIR_PATH="${CLONED_SOURCE_PACKAGES_DIR_PATH:-}"',
            self.source,
        )
        self.assertIn('if [[ -n "$CLONED_SOURCE_PACKAGES_DIR_PATH" ]]; then', self.source)
        self.assertIn(
            '-clonedSourcePackagesDirPath "$CLONED_SOURCE_PACKAGES_DIR_PATH"',
            self.source,
        )

    def test_code_coverage_override_is_optional(self) -> None:
        self.assertIn('ENABLE_CODE_COVERAGE="${ENABLE_CODE_COVERAGE:-}"', self.source)
        self.assertIn('if [[ -n "$ENABLE_CODE_COVERAGE" ]]; then', self.source)
        self.assertIn('-enableCodeCoverage "$ENABLE_CODE_COVERAGE"', self.source)

    def test_runner_disables_unneeded_index_store(self) -> None:
        self.assertIn("COMPILER_INDEX_STORE_ENABLE=NO", self.source)

    def test_runner_builds_installs_grants_then_tests_without_rebuilding(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            fake_bin = root / "bin"
            fake_bin.mkdir()
            command_log = root / "commands.log"
            derived_data = root / "derived"
            report_dir = root / "reports"
            simulator_payload = {
                "devices": {
                    "com.apple.CoreSimulator.SimRuntime.iOS-26-5": [
                        {
                            "name": "iPad Air 11-inch (M4)",
                            "udid": "FIXTURE-UDID",
                            "isAvailable": True,
                        }
                    ]
                }
            }

            xcodebuild = fake_bin / "xcodebuild"
            xcodebuild.write_text(
                "#!/usr/bin/env bash\n"
                "set -euo pipefail\n"
                'printf "xcodebuild %s\\n" "$*" >> "$FAKE_COMMAND_LOG"\n'
                'if [[ " $* " == *" build-for-testing "* ]]; then\n'
                '  mkdir -p "$DERIVED_DATA_PATH/Build/Products/Debug-iphonesimulator/Taption.app"\n'
                "fi\n",
                encoding="utf-8",
            )
            xcodebuild.chmod(0o755)

            xcrun = fake_bin / "xcrun"
            xcrun.write_text(
                "#!/usr/bin/env bash\n"
                "set -euo pipefail\n"
                'printf "xcrun %s\\n" "$*" >> "$FAKE_COMMAND_LOG"\n'
                'if [[ "$*" == "simctl list devices available -j" ]]; then\n'
                '  printf "%s\\n" "$SIMULATOR_LIST_JSON"\n'
                "fi\n",
                encoding="utf-8",
            )
            xcrun.chmod(0o755)

            environment = os.environ.copy()
            environment.update(
                {
                    "PATH": f"{fake_bin}:{environment['PATH']}",
                    "FAKE_COMMAND_LOG": str(command_log),
                    "DERIVED_DATA_PATH": str(derived_data),
                    "REPORT_DIR": str(report_dir),
                    "SIMULATOR_DESTINATION": (
                        "platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.5"
                    ),
                    "SIMULATOR_LIST_JSON": json.dumps(simulator_payload),
                }
            )
            completed = subprocess.run(
                ["bash", str(SCRIPT)],
                check=False,
                env=environment,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            self.assertEqual(completed.returncode, 0, completed.stderr)

            commands = command_log.read_text(encoding="utf-8").splitlines()
            build_index = next(
                index for index, line in enumerate(commands) if "build-for-testing" in line
            )
            install_index = commands.index(
                "xcrun simctl install FIXTURE-UDID "
                f"{derived_data}/Build/Products/Debug-iphonesimulator/Taption.app"
            )
            photos_index = commands.index(
                "xcrun simctl privacy FIXTURE-UDID grant photos com.taption.studio"
            )
            microphone_index = commands.index(
                "xcrun simctl privacy FIXTURE-UDID grant microphone com.taption.studio"
            )
            test_index = next(
                index
                for index, line in enumerate(commands)
                if "test-without-building" in line
            )
            self.assertLess(build_index, install_index)
            self.assertLess(install_index, photos_index)
            self.assertLess(photos_index, microphone_index)
            self.assertLess(microphone_index, test_index)
            self.assertEqual(
                sum("build-for-testing" in line for line in commands),
                1,
            )
            self.assertEqual(
                sum("test-without-building" in line for line in commands),
                1,
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)
