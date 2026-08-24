import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Everything the in-app problem report states about the device, captured once
/// so the header text itself stays a pure function.
struct BugReportEnvironment: Equatable, Sendable {
    let appVersion: String
    let appBuild: String
    let systemName: String
    let systemVersion: String
    let deviceModel: String
    let localeIdentifier: String
    let freeDiskBytes: Int64?
    let generatedAt: Date
    let packageFilename: String
}

struct BugReportConsentSession: Equatable, Sendable {
    private(set) var isPresented = false
    private(set) var isGranted = false

    mutating func open() {
        isPresented = true
        isGranted = false
    }

    mutating func toggleAgreement() {
        guard isPresented else { return }
        isGranted.toggle()
    }

    mutating func cancel() {
        isPresented = false
        isGranted = false
    }

    mutating func consumeSubmission() -> Bool {
        guard isPresented, isGranted else { return false }
        cancel()
        return true
    }
}

/// Builds the short human-readable header that travels with the `.txt.gz` in
/// Mail / Messages / AirDrop. Pure so the exact contract is unit-testable.
enum BugReportHeaderBuilder {
    static func headerText(
        _ environment: BugReportEnvironment,
        subject: String,
        guidance: String
    ) -> String {
        var lines = [
            subject,
            "generated_at=\(AutomationLogger.timestampString(from: environment.generatedAt))",
            "app_version=\(environment.appVersion) (\(environment.appBuild))",
            "system=\(environment.systemName) \(environment.systemVersion)",
            "device_model=\(environment.deviceModel)",
            "locale=\(environment.localeIdentifier)"
        ]
        if let freeDiskBytes = environment.freeDiskBytes {
            lines.append("free_disk_bytes=\(freeDiskBytes)")
        } else {
            lines.append("free_disk_bytes=unavailable")
        }
        lines.append("log_package=\(environment.packageFilename)")
        lines.append("")
        lines.append(guidance)
        return lines.joined(separator: "\n")
    }
}

#if canImport(UIKit)
extension BugReportEnvironment {
    @MainActor
    static func current(
        packageFilename: String,
        now: Date = Date(),
        fileManager: FileManager = .default
    ) -> BugReportEnvironment {
        BugReportEnvironment(
            appVersion: AppVersion.bundleShortVersion,
            appBuild: AppVersion.bundleBuildNumber,
            systemName: UIDevice.current.systemName,
            systemVersion: UIDevice.current.systemVersion,
            deviceModel: UIDevice.current.model,
            localeIdentifier: Locale.current.identifier,
            freeDiskBytes: freeDiskBytes(fileManager: fileManager),
            generatedAt: now,
            packageFilename: packageFilename
        )
    }

    static func freeDiskBytes(fileManager: FileManager = .default) -> Int64? {
        guard let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first,
              let values = try? documents.resourceValues(
                forKeys: [.volumeAvailableCapacityForImportantUsageKey]
              ) else {
            return nil
        }
        return values.volumeAvailableCapacityForImportantUsage
    }
}
#endif
