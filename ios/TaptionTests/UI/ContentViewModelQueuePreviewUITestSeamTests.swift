import Foundation
import Testing
@testable import Taption

/// UITSEAM019: on the physical iPad the restored Caption Queue previewed its first
/// job into the empty editor at launch and replaced the UI tests' staged fixture
/// (DEVUI017 d6). `TAPTION_UI_TEST_SKIP_QUEUE_PREVIEW=1` lets a UI test skip that
/// preview, but only beside an XCTest configuration or an existing fixture flag
/// in a Debug build. These tests pin the seam's gate and its wiring.
struct ContentViewModelQueuePreviewUITestSeamTests {
    private let key = ContentViewModel.uiTestSkipQueuePreviewEnvironmentKey

    @Test func seamKeyIsTheDocumentedLaunchEnvironmentName() {
        #expect(key == "TAPTION_UI_TEST_SKIP_QUEUE_PREVIEW")
    }

    @Test func productionDefaultIsUnchangedWithoutTheFlag() {
        #expect(ContentViewModel.shouldSkipQueuePreviewForUITests(environment: [:]) == false)
        // Existing fixture flags alone never suppress the queue preview.
        #expect(ContentViewModel.shouldSkipQueuePreviewForUITests(
            environment: ["AISS_PRELOAD_LOCAL_FIXTURE": "1", "TAPTION_BETA_DEVICE_TEST": "1",
                          "TAPTION_XCUI_STAGED_FIXTURE": "1",
                          "XCTestConfigurationFilePath": "/tmp/test.xctestconfiguration"]
        ) == false)
    }

    @Test func flagAloneWithoutATestConfigurationIsInert() {
        #expect(ContentViewModel.shouldSkipQueuePreviewForUITests(environment: [key: "1"]) == false)
        #expect(ContentViewModel.shouldSkipQueuePreviewForUITests(
            environment: [key: "1", "AISS_APP_CHANNEL": "internal", "AISS_PRODUCT_SURFACE": "beta"]
        ) == false)
        // Only the exact value "1" arms the seam.
        #expect(ContentViewModel.shouldSkipQueuePreviewForUITests(
            environment: [key: "true", "AISS_PRELOAD_LOCAL_FIXTURE": "1"]
        ) == false)
    }

    @Test func flagIsHonoredBesideEachTestConfiguration() {
        for companion in [
            ["XCTestConfigurationFilePath": "/tmp/test.xctestconfiguration"],
            ["AISS_PRELOAD_LOCAL_FIXTURE": "1"],
            ["TAPTION_XCUI_STAGED_FIXTURE": "1"],
            ["TAPTION_BETA_DEVICE_TEST": "1"]
        ] {
            var environment = companion
            environment[key] = "1"
            #expect(ContentViewModel.shouldSkipQueuePreviewForUITests(environment: environment),
                    "seam not honored beside \(companion)")
        }
    }

    @Test func releaseBuildConfigurationKeepsTheSeamInert() {
        #expect(ContentViewModel.shouldSkipQueuePreviewForUITests(
            environment: [key: "1", "AISS_PRELOAD_LOCAL_FIXTURE": "1",
                          "XCTestConfigurationFilePath": "/tmp/test.xctestconfiguration"],
            buildConfiguration: .release
        ) == false)
    }

    // MARK: - Wiring pins

    @Test func queuePreviewEntryPointConsultsTheSeamFirst() throws {
        let source = try sourceText("Taption/ContentView.swift")
        let function = try sourceSlice(
            in: source,
            from: "private func previewFirstQueueVideoIfNeeded() {",
            to: "private func startBatchCaptionQueue("
        )
        let seamIndex = try #require(function.range(of: "ContentViewModel.shouldSkipQueuePreviewForUITests()"))
        let previewIndex = try #require(function.range(of: "batchCaptionQueueAdapter?.preview("))
        #expect(seamIndex.lowerBound < previewIndex.lowerBound)
    }

    @Test func deviceSmokeSuitesArmTheSeamBeforeLaunch() throws {
        let helper = try sourceText("TaptionUITests/XCUIApplication+CaptionQueue.swift")
        #expect(helper.contains("launchEnvironment[\"\(key)\"] = \"1\""))
        for suite in [
            "TaptionUITests/BasicInteractionCoverageUITests.swift",
            "TaptionUITests/BasicFlowSmokeUITests.swift",
            "TaptionUITests/PopupCancelSubtitleEditorUITests.swift",
            "TaptionUITests/SubtitleRowTimeTagSpeakerPopupUITests.swift"
        ] {
            let source = try sourceText(suite)
            let arm = try #require(source.range(of: "suppressRestoredCaptionQueuePreviewForUITests()"),
                                   "\(suite) does not arm the seam")
            let launch = try #require(source.range(of: "app.launch()"))
            #expect(arm.lowerBound < launch.lowerBound, "\(suite) arms the seam after launch")
        }
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private func sourceSlice(in source: String, from startNeedle: String, to endNeedle: String) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(source.range(of: endNeedle, range: start.upperBound..<source.endIndex))
        return source[start.lowerBound..<end.lowerBound]
    }
}
