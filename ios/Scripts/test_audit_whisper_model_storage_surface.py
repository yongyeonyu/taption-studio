#!/usr/bin/env python3

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import textwrap
import unittest


REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT = REPO_ROOT / "ios/Scripts/audit_whisper_model_storage_surface.py"


def run_audit(repo_root: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), "--repo-root", str(repo_root), *args],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )


def write_fixture_repo(
    root: Path,
    *,
    file_sharing: bool = True,
    opens_in_place: bool = True,
    primary_source: str | None = None,
    catalog_source: str | None = None,
    ui_source: str | None = None,
) -> None:
    info_path = root / "ios/Taption/Info.plist"
    info_path.parent.mkdir(parents=True, exist_ok=True)
    info_path.write_text(
        textwrap.dedent(
            f"""\
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>UIFileSharingEnabled</key>
                <{str(file_sharing).lower()}/>
                <key>LSSupportsOpeningDocumentsInPlace</key>
                <{str(opens_in_place).lower()}/>
            </dict>
            </plist>
            """
        ),
        encoding="utf-8",
    )
    source_path = root / "ios/Taption/UI/Release/ContentViewModel+WhisperMenuModelStorage.swift"
    source_path.parent.mkdir(parents=True, exist_ok=True)
    source_path.write_text(
        primary_source
        or textwrap.dedent(
            """\
            enum Fixture {
                static let whisperMenuModelInstallInfoFilename = "taption-model-install.json"

                static func whisperMenuModelBaseURL(fileManager: FileManager) -> URL {
                    let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                        ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
                    return baseURL
                        .appendingPathComponent("WhisperModels", isDirectory: true)
                        .appendingPathComponent("Menu", isDirectory: true)
                }

                static func legacyWhisperMenuModelBaseURL(fileManager: FileManager) -> URL {
                    let baseURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
                    return baseURL!
                        .appendingPathComponent("WhisperModels", isDirectory: true)
                        .appendingPathComponent("Menu", isDirectory: true)
                }

                static func markWhisperMenuStorageUserVisible(at url: URL) {
                    var values = URLResourceValues()
                    values.isExcludedFromBackup = true
                }

                static func migrate() {
                    _ = ".cache/huggingface/download"
                    _ = "migratedModelIDs"
                }

                static func whisperMenuModelInstallInfo(modelURL: URL) {
                    _ = WhisperRecognitionModelChecksum.byteCount
                    _ = WhisperRecognitionModelChecksum.algorithm
                    _ = WhisperRecognitionModelChecksumSource.artifactDigest
                    _ = WhisperRecognitionModelLocalPathCategory.category(for: modelURL)
                }
            }
            """
        ),
        encoding="utf-8",
    )
    catalog_path = root / "ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift"
    catalog_path.parent.mkdir(parents=True, exist_ok=True)
    catalog_path.write_text(
        catalog_source
        or textwrap.dedent(
            """\
            struct WhisperRecognitionModelInstallInfo {
                let checksumAlgorithm: String?
                let checksumSource: String?
                let installedByteCount: Int?
                let localPathCategory: String?
                var installedSizeText: String? { nil }
            }

            enum WhisperRecognitionModelLocalPathCategory {
                static let documentsWhisperMenu = "documents_whisper_menu"
            }
            """
        ),
        encoding="utf-8",
    )
    runtime_path = root / "ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift"
    runtime_path.parent.mkdir(parents=True, exist_ok=True)
    runtime_path.write_text(
        textwrap.dedent(
            """\
            enum RuntimeFixture {
                static func modelInstallInfo(modelURL: URL) {
                    _ = WhisperRecognitionModelChecksum.byteCount
                    _ = WhisperRecognitionModelChecksum.algorithm
                    _ = WhisperRecognitionModelChecksumSource.artifactDigest
                    _ = WhisperRecognitionModelLocalPathCategory.category(for: modelURL)
                }
            }
            """
        ),
        encoding="utf-8",
    )
    for path in [
        root / "ios/Taption/UI/Release/VideoTimelinePanels.swift",
        root / "ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift",
    ]:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(ui_source or "let label = info.installedSizeText\n", encoding="utf-8")


class WhisperModelStorageSurfaceAuditTests(unittest.TestCase):
    def test_current_repo_passes_storage_surface_audit(self) -> None:
        completed = run_audit(REPO_ROOT, "--require-pass")

        self.assertEqual(completed.returncode, 0, completed.stderr + completed.stdout)
        payload = json.loads(completed.stdout)
        self.assertEqual(payload["status"], "pass")
        self.assertTrue(payload["user_visible_model_storage_ready"])

    def test_file_sharing_must_remain_enabled(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_fixture_repo(root, file_sharing=False)
            completed = run_audit(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["file_sharing_enabled"])

    def test_primary_storage_must_prefer_application_support(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_fixture_repo(
                root,
                primary_source=textwrap.dedent(
                    """\
                    enum Fixture {
                        static let whisperMenuModelInstallInfoFilename = "taption-model-install.json"

                        static func whisperMenuModelBaseURL(fileManager: FileManager) -> URL {
                            let baseURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
                                ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                            return baseURL!
                                .appendingPathComponent("WhisperModels", isDirectory: true)
                                .appendingPathComponent("Menu", isDirectory: true)
                        }

                        static func legacyWhisperMenuModelBaseURL(fileManager: FileManager) -> URL {
                            let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                            return baseURL!
                        }

                        static func markWhisperMenuStorageUserVisible(at url: URL) {
                            var values = URLResourceValues()
                            values.isExcludedFromBackup = true
                        }

                        static func migrate() {
                            _ = ".cache/huggingface/download"
                            _ = "migratedModelIDs"
                        }
                    }
                    """
                ),
            )
            completed = run_audit(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["primary_storage_uses_application_support_first"])

    def test_install_info_metadata_must_remain_visible(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            write_fixture_repo(
                root,
                catalog_source="struct WhisperRecognitionModelInstallInfo {}\n",
                ui_source="let label = \"Version\"\n",
            )
            completed = run_audit(root, "--require-pass")

        self.assertEqual(completed.returncode, 5)
        payload = json.loads(completed.stdout)
        self.assertFalse(payload["gates"]["install_info_byte_count_present"])
        self.assertFalse(payload["gates"]["install_info_checksum_algorithm_present"])
        self.assertFalse(payload["gates"]["install_info_checksum_source_present"])
        self.assertFalse(payload["gates"]["install_info_path_category_present"])
        self.assertFalse(payload["gates"]["ui_model_size_display_present"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
