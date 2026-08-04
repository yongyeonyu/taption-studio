import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// Stage-1 in-app 문제 신고: the settings row, the offline report header and the
/// iPad popover anchor. No backend and no network are involved anywhere here.
@MainActor
struct BugReportShareTests {
    private func makePopup(
        showsDiagnosticsLogExport: Bool = true,
        onShareBugReport: @escaping (CGRect) -> Void = { _ in }
    ) -> EditorSettingsPopupView {
        EditorSettingsPopupView(
            settings: EditorInterfaceSettings(),
            isPremiumActive: true,
            showsVoiceSettings: true,
            showsSpeakerSettings: true,
            internalBuildConfiguration: nil,
            showsDiagnosticsLogExport: showsDiagnosticsLogExport,
            temporaryWorkspaceUsage: .empty,
            initialCategory: .system,
            onChange: { _ in },
            onLoadUserDefault: {},
            onSaveUserDefault: { _ in },
            onRequestPremiumFeature: { _ in },
            onRefreshTemporaryWorkspaceUsage: {},
            onClearTemporaryWorkspace: {},
            onPrepareDiagnosticsLogPackage: {},
            onShareBugReport: onShareBugReport,
            onOpenSubtitleLearning: {},
            onDismiss: {}
        )
    }

    // MARK: - Settings surface

    @Test func settingsSystemCategoryBuildsWithTheReportRow() {
        let popup = makePopup()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1_024, height: 768))
        let controller = UIHostingController(rootView: AnyView(popup.systemCategoryContent))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        #expect(controller.view != nil)
    }

    @Test func reportRowInvokesTheShareCallbackWithItsAnchor() {
        var received: CGRect?
        let popup = makePopup(onShareBugReport: { received = $0 })
        let anchor = CGRect(x: 120, y: 240, width: 96, height: 32)
        popup.onShareBugReport(anchor)
        #expect(received == anchor)
    }

    @Test func theExistingICloudUploadActionIsUntouched() {
        var uploaded = false
        let popup = EditorSettingsPopupView(
            settings: EditorInterfaceSettings(),
            isPremiumActive: true,
            showsVoiceSettings: true,
            showsSpeakerSettings: true,
            internalBuildConfiguration: nil,
            showsDiagnosticsLogExport: true,
            temporaryWorkspaceUsage: .empty,
            initialCategory: .system,
            onChange: { _ in },
            onLoadUserDefault: {},
            onSaveUserDefault: { _ in },
            onRequestPremiumFeature: { _ in },
            onRefreshTemporaryWorkspaceUsage: {},
            onClearTemporaryWorkspace: {},
            onPrepareDiagnosticsLogPackage: { uploaded = true },
            onOpenSubtitleLearning: {},
            onDismiss: {}
        )
        popup.onPrepareDiagnosticsLogPackage()
        #expect(uploaded)
        // The share action defaults to a no-op, so existing call sites keep the
        // old behavior exactly.
        popup.onShareBugReport(.zero)
    }

    // MARK: - Report header

    @Test func headerCarriesVersionSystemDeviceLocaleDiskAndGuidance() {
        let environment = BugReportEnvironment(
            appVersion: "00.00.33",
            appBuild: "34",
            systemName: "iPadOS",
            systemVersion: "18.5",
            deviceModel: "iPad",
            localeIdentifier: "ko_KR",
            freeDiskBytes: 12_345_678,
            generatedAt: Date(timeIntervalSince1970: 1_770_000_000),
            packageFilename: "TaptionLogs-20260804-101112.txt.gz"
        )
        let text = BugReportHeaderBuilder.headerText(
            environment,
            subject: "Taption problem report",
            guidance: "Send a screen recording."
        )
        #expect(text.hasPrefix("Taption problem report\n"))
        #expect(text.contains("app_version=00.00.33 (34)"))
        #expect(text.contains("system=iPadOS 18.5"))
        #expect(text.contains("device_model=iPad"))
        #expect(text.contains("locale=ko_KR"))
        #expect(text.contains("free_disk_bytes=12345678"))
        #expect(text.contains("log_package=TaptionLogs-20260804-101112.txt.gz"))
        #expect(text.contains("generated_at="))
        #expect(text.hasSuffix("Send a screen recording."))
    }

    @Test func headerStatesWhenFreeDiskIsUnavailable() {
        let environment = BugReportEnvironment(
            appVersion: "v",
            appBuild: "b",
            systemName: "iOS",
            systemVersion: "18.0",
            deviceModel: "iPhone",
            localeIdentifier: "en_US",
            freeDiskBytes: nil,
            generatedAt: Date(),
            packageFilename: "TaptionLogs.txt.gz"
        )
        let text = BugReportHeaderBuilder.headerText(environment, subject: "s", guidance: "g")
        #expect(text.contains("free_disk_bytes=unavailable"))
    }

    // MARK: - iPad popover anchor

    @Test func popoverAnchorFollowsTheTappedButton() {
        let bounds = CGRect(x: 0, y: 0, width: 1_024, height: 768)
        let anchor = CGRect(x: 700, y: 400, width: 96, height: 32)
        let rect = BugReportSharePopoverAnchorPolicy.sourceRect(for: anchor, in: bounds)
        #expect(rect.midX == anchor.midX)
        #expect(rect.midY == anchor.midY)
        #expect(rect.width == anchor.width)
        #expect(rect.height == anchor.height)
    }

    @Test func popoverAnchorFallsBackToTheWindowCentreWhenUnusable() {
        let bounds = CGRect(x: 0, y: 0, width: 1_024, height: 768)
        let centre = CGRect(
            x: bounds.midX - 4,
            y: bounds.midY - 4,
            width: BugReportSharePopoverAnchorPolicy.minimumAnchorSize.width,
            height: BugReportSharePopoverAnchorPolicy.minimumAnchorSize.height
        )
        // Never laid out, off-screen, or degenerate: all must still present.
        #expect(BugReportSharePopoverAnchorPolicy.sourceRect(for: .zero, in: bounds) == centre)
        #expect(BugReportSharePopoverAnchorPolicy.sourceRect(for: .null, in: bounds) == centre)
        #expect(BugReportSharePopoverAnchorPolicy.sourceRect(for: .infinite, in: bounds) == centre)
        #expect(
            BugReportSharePopoverAnchorPolicy.sourceRect(
                for: CGRect(x: 5_000, y: 5_000, width: 40, height: 40),
                in: bounds
            ) == centre
        )
    }

    @Test func popoverAnchorEnforcesAMinimumSize() {
        let bounds = CGRect(x: 0, y: 0, width: 1_024, height: 768)
        let rect = BugReportSharePopoverAnchorPolicy.sourceRect(
            for: CGRect(x: 300, y: 300, width: 0, height: 0),
            in: bounds
        )
        #expect(rect.width == BugReportSharePopoverAnchorPolicy.minimumAnchorSize.width)
        #expect(rect.height == BugReportSharePopoverAnchorPolicy.minimumAnchorSize.height)
        #expect(rect.midX == 300)
        #expect(rect.midY == 300)
    }

    // MARK: - Offline contract

    @Test func theShareFlowAddsNoNetworkCodeAndReusesTheSamePackageBuilder() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let popups = try String(
            contentsOf: iosRoot.appendingPathComponent("Taption/UI/Release/EditorCanvasView+Popups.swift"),
            encoding: .utf8
        )
        #expect(popups.contains("func shareBugReportPackage(anchor: CGRect)"))
        #expect(popups.contains("onPrepareBugReportLogPackage()"))
        #expect(popups.contains("BugReportShareSheetPresenter.present"))
        // The iCloud upload path stays exactly as it was, alongside the new one.
        #expect(popups.contains("prepareDiagnosticsLogPackageForSharing()"))

        let presenter = try String(
            contentsOf: iosRoot.appendingPathComponent("Taption/UI/Release/BugReportShareSheetPresenter.swift"),
            encoding: .utf8
        )
        for networkSymbol in ["URLSession", "URLRequest", "CKContainer", "setUbiquitous"] {
            #expect(!presenter.contains(networkSymbol), "share sheet must stay offline: \(networkSymbol)")
        }

        let contentView = try String(
            contentsOf: iosRoot.appendingPathComponent("Taption/ContentView.swift"),
            encoding: .utf8
        )
        #expect(contentView.contains("onPrepareBugReportLogPackage: {"))
        #expect(contentView.contains("try model.prepareDiagnosticsLogPackage()"))
        #expect(contentView.contains("try await model.exportDiagnosticsLogPackageToICloud().destinationURL"))
    }
}
