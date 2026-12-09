#!/usr/bin/env python3
"""Unit tests for inventory_app_brand.classify (W8 reviewed exceptions)."""

import json
import unittest

from inventory_app_brand import classify

PROVENANCE = "ios/Taption/Core/Release/Speech/SpeechAnalysisProvenance.swift"
LOG_PACKAGE = "ios/Taption/Core/Common/Diagnostics/TaptionDiagnosticsLogPackage.swift"


def categories(path, text):
    return [row["category"] for row in classify(path, text)]


class ReviewedInternalTests(unittest.TestCase):
    def test_reviewed_licence_id_is_internal(self):
        self.assertEqual(
            categories(PROVENANCE, '            codeLicense: "Taption-proprietary",'),
            ["swift_internal"],
        )

    def test_reviewed_legacy_read_prefix_is_internal(self):
        line = '    static let legacyLogPackageFilePrefix = "TaptionLogs-"'
        self.assertEqual(categories(LOG_PACKAGE, line), ["swift_internal"])

    def test_new_visible_literal_in_a_reviewed_file_is_still_reported(self):
        line = '        let message = "Taption saved your file"'
        self.assertEqual(categories(PROVENANCE, line), ["swift_visible"])

    def test_same_literal_in_another_file_is_still_reported(self):
        path = "ios/Taption/UI/Release/SomeNewView.swift"
        line = '        let name = "TaptionLogs-\\(stamp)"'
        self.assertEqual(categories(path, line), ["swift_visible_filename"])


class TestConsoleCatalogTests(unittest.TestCase):
    def catalog(self, key):
        return json.dumps({"entries": [{"key": key, "eng": "Taption Tests",
                                        "source": "Taption Tests"}]})

    def test_debug_test_console_copy_is_not_shipping_copy(self):
        rows = classify("Language/screens/internal.json",
                        self.catalog("literal_testconsoleview_416_ceaf24e8"))
        self.assertEqual({row["category"] for row in rows}, {"test_or_script"})

    def test_other_internal_copy_is_still_catalog_copy(self):
        rows = classify("Language/screens/internal.json",
                        self.catalog("literal_settingsview_1_abc"))
        self.assertEqual({row["category"] for row in rows}, {"catalog_copy"})


if __name__ == "__main__":
    unittest.main()
