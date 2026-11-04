import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// Consent-gated external support report. No package exists before consent and
/// MessageUI remains the only transmission surface.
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

    @Test func consentStartsUncheckedCancelsCleanlyAndIsConsumedOnce() {
        var session = BugReportConsentSession()
        #expect(!session.isPresented)
        #expect(!session.isGranted)
        let beforeOpening = session.consumeSubmission()
        #expect(!beforeOpening)

        session.open()
        #expect(session.isPresented)
        #expect(!session.isGranted)
        let beforeAgreement = session.consumeSubmission()
        #expect(!beforeAgreement)
        session.toggleAgreement()
        let agreedSubmission = session.consumeSubmission()
        #expect(agreedSubmission)
        #expect(!session.isPresented)
        #expect(!session.isGranted)
        let duplicateSubmission = session.consumeSubmission()
        #expect(!duplicateSubmission)

        session.open()
        session.toggleAgreement()
        session.cancel()
        #expect(!session.isPresented)
        #expect(!session.isGranted)
    }

    @Test func theExistingICloudUploadActionIsUntouched() {
        var uploaded = false
        let popup = EditorSettingsPopupView(
            settings: EditorInterfaceSettings(),
            isPremiumActive: true,
            showsVoiceSettings: true,
            showsSpeakerSettings: true,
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
            subject: "FINALiER problem report",
            guidance: "Send a screen recording."
        )
        #expect(text.hasPrefix("FINALiER problem report\n"))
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

    // MARK: - External package and Mail contract

    @Test func externalSanitizerDropsOldRecordsAndRedactsEveryStringPayload() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let current = AutomationLogger.timestampString(from: now.addingTimeInterval(-60))
        let old = AutomationLogger.timestampString(
            from: now.addingTimeInterval(-TaptionExternalBugReportPolicy.coveredTime - 1)
        )
        let secret = "owner@example.com /private/var/여행/원본.mov 안녕하세요"
        let currentLine = "{\"event\":\"subtitle_edit\",\"timestamp\":\"\(current)\",\"status\":\"ok\",\"frame\":42,\"project_path\":\"\(secret)\",\"reason\":\"\(secret)\"}"
        let oldLine = "{\"event\":\"old_event\",\"timestamp\":\"\(old)\",\"status\":\"ok\"}"

        let sanitized = try #require(
            TaptionExternalBugReportSanitizer.sanitizedRecord(currentLine, now: now)
        )
        #expect(sanitized.contains("subtitle_edit"))
        #expect(sanitized.contains("\"status\":\"ok\""))
        #expect(sanitized.contains("\"frame\":42"))
        #expect(sanitized.contains("len="))
        #expect(!sanitized.contains(secret))
        #expect(!sanitized.contains("owner@example.com"))
        #expect(!sanitized.contains("/private/"))
        #expect(TaptionExternalBugReportSanitizer.sanitizedRecord(oldLine, now: now) == nil)
    }

    @Test func externalPackageIsBoundedVerifiedGzipAndDeletable() throws {
        let fileManager = FileManager.default
        let base = fileManager.temporaryDirectory
            .appendingPathComponent("BugReportShareTests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: base) }
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let timestamp = AutomationLogger.timestampString(from: now.addingTimeInterval(-10))
        let automation = base.appendingPathComponent("latest.jsonl")
        let interaction = base.appendingPathComponent("input.jsonl")
        let secret = "private-project@example.com"
        let line = "{\"event\":\"editor_input\",\"timestamp\":\"\(timestamp)\",\"text\":\"\(secret)\",\"frame\":7}\n"
        try Data(line.utf8).write(to: automation)
        try Data(line.utf8).write(to: interaction)

        let packageURL = try TaptionExternalBugReportPackageBuilder.makePackage(
            fileManager: fileManager,
            baseDirectoryURL: base,
            now: now,
            automationLogURL: automation,
            interactionLogURL: interaction,
            metricSummaryLines: []
        )
        #expect(packageURL.pathExtension == "gz")
        #expect(TaptionExternalBugReportPolicy.attachmentMIMEType == "application/gzip")
        let compressed = try Data(contentsOf: packageURL)
        let restored = try #require(
            TaptionGzip.decompressed(
                compressed,
                maximumOutputByteCount: TaptionExternalBugReportPolicy.maximumUncompressedByteCount
            )
        )
        #expect(restored.count <= TaptionExternalBugReportPolicy.maximumUncompressedByteCount)
        let text = String(decoding: restored, as: UTF8.self)
        #expect(text.contains("redaction=forced"))
        #expect(!text.contains(secret))

        TaptionExternalBugReportPackageBuilder.removePackage(packageURL, fileManager: fileManager)
        #expect(!fileManager.fileExists(atPath: packageURL.path))
    }

    @Test func snapshotPrintsCountsAndHashesAndNoProjectLine() {
        let empty = BugReportSupportSnapshot()
        #expect(empty.reportLines.contains("open_project=none"))
        #expect(empty.reportLines.contains("installed_model_count=0"))

        let name = "Private Interview.finalier"
        let snapshot = BugReportSupportSnapshot(
            thermalState: "serious",
            isLowPowerModeEnabled: true,
            installedModels: [
                .init(id: "zeta", version: "2"),
                .init(id: "alpha", version: "1")
            ],
            openProject: .init(
                identityToken: DiagnosticsUserContentMask.token(name),
                subtitleCount: 12,
                clipCount: 3,
                sourceFPS: 29.97,
                totalFrames: 900,
                pixelWidth: 1_920,
                pixelHeight: 1_080
            )
        )
        let text = snapshot.reportLines.joined(separator: "\n")
        #expect(text.contains("thermal_state=serious"))
        #expect(text.contains("low_power_mode=true"))
        #expect(text.contains("project_subtitle_count=12"))
        #expect(text.contains("project_clip_count=3"))
        #expect(text.contains("project_pixel_size=1920x1080"))
        #expect(text.contains("open_project=\(DiagnosticsUserContentMask.token(name))"))
        #expect(!text.contains("Private"))
        let alpha = snapshot.reportLines.firstIndex(of: "installed_model=alpha version=1")
        let zeta = snapshot.reportLines.firstIndex(of: "installed_model=zeta version=2")
        #expect(alpha != nil && zeta != nil && alpha! < zeta!)
    }

    @Test func reviewTextIsTheTextThePackageCarries() throws {
        let fileManager = FileManager.default
        let base = fileManager.temporaryDirectory
            .appendingPathComponent("BugReportShareTests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: base) }
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let timestamp = AutomationLogger.timestampString(from: now.addingTimeInterval(-10))
        let log = base.appendingPathComponent("latest.jsonl")
        let secret = "private-project@example.com"
        try Data("{\"event\":\"editor_input\",\"timestamp\":\"\(timestamp)\",\"text\":\"\(secret)\"}\n".utf8)
            .write(to: log)
        let snapshot = BugReportSupportSnapshot(thermalState: "nominal")

        let review = try TaptionExternalBugReportPackageBuilder.makeReportText(
            fileManager: fileManager,
            now: now,
            automationLogURL: log,
            interactionLogURL: log,
            metricSummaryLines: [],
            supportSnapshot: snapshot
        )
        #expect(review.contains("schema=taption.external-support.v2"))
        #expect(review.contains("commit_sha="))
        #expect(review.contains("thermal_state=nominal"))
        #expect(!review.contains(secret))
        // Reviewing writes nothing; only the package call creates a file.
        let reportsDirectory = TaptionTemporaryWorkspace
            .diagnosticsDirectory(fileManager: fileManager, baseDirectoryURL: base)
            .appendingPathComponent("ExternalReports", isDirectory: true)
        #expect(!fileManager.fileExists(atPath: reportsDirectory.path))

        let packageURL = try TaptionExternalBugReportPackageBuilder.makePackage(
            fileManager: fileManager,
            baseDirectoryURL: base,
            now: now,
            automationLogURL: log,
            interactionLogURL: log,
            metricSummaryLines: [],
            supportSnapshot: snapshot
        )
        let restored = try #require(
            TaptionGzip.decompressed(
                Data(contentsOf: packageURL),
                maximumOutputByteCount: TaptionExternalBugReportPolicy.maximumUncompressedByteCount
            )
        )
        // Disk totals are read live on each call; everything else must match.
        func withoutLiveDiskTotals(_ text: String) -> [Substring] {
            text.split(separator: "\n").filter {
                !$0.hasPrefix("free_disk_bytes=") && !$0.hasPrefix("container_total_bytes=")
            }
        }
        #expect(withoutLiveDiskTotals(String(decoding: restored, as: UTF8.self)) == withoutLiveDiskTotals(review))
    }

    @Test func shareItemDefaultsToKeepingItsFileAndTheReportOptsIntoRemoval() {
        let url = URL(fileURLWithPath: "/tmp/report.txt.gz")
        #expect(!DiagnosticsLogPackageShareItem(fileURL: url).removesFileAfterSharing)
        #expect(DiagnosticsLogPackageShareItem(fileURL: url, removesFileAfterSharing: true).removesFileAfterSharing)
    }

    @Test func theMailFlowAddsNoNetworkCodeAndUsesExternalPackageOnly() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let popups = try String(
            contentsOf: iosRoot.appendingPathComponent("Taption/UI/Release/EditorCanvasView+Popups.swift"),
            encoding: .utf8
        )
        #expect(popups.contains("func shareBugReportPackage(anchor _: CGRect)"))
        #expect(popups.contains("onPrepareBugReportLogPackage()"))
        #expect(popups.contains("BugReportMailPresenter.canSendMail()"))
        #expect(popups.contains("BugReportMailPresenter.present"))
        // The iCloud upload path stays exactly as it was, alongside the new one.
        #expect(popups.contains("prepareDiagnosticsLogPackageForSharing()"))

        let presenter = try String(
            contentsOf: iosRoot.appendingPathComponent("Taption/UI/Release/BugReportShareSheetPresenter.swift"),
            encoding: .utf8
        )
        for networkSymbol in ["URLSession", "URLRequest", "CKContainer", "setUbiquitous"] {
            #expect(!presenter.contains(networkSymbol), "Mail presenter must stay offline: \(networkSymbol)")
        }
        #expect(presenter.contains("import MessageUI"))
        #expect(presenter.contains("setBccRecipients([TaptionExternalBugReportPolicy.supportBccAddress])"))
        #expect(presenter.contains("addAttachmentData"))
        #expect(presenter.contains("TaptionExternalBugReportPackageBuilder.removePackage"))

        let contentView = try String(
            contentsOf: iosRoot.appendingPathComponent("Taption/ContentView.swift"),
            encoding: .utf8
        )
        #expect(contentView.contains("onPrepareBugReportLogPackage: {"))
        #expect(contentView.contains("try TaptionExternalBugReportPackageBuilder.makePackage("))
        #expect(contentView.contains("try await model.exportDiagnosticsLogPackageToICloud().destinationURL"))
    }
}
