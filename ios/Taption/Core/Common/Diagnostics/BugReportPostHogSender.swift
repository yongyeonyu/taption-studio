import Foundation

/// Sends the consented, already sanitized problem report to FINALiER's PostHog
/// project as one `bug_report_submitted` event (BGXPOS1126). The project key is
/// PostHog's public, write-only ingestion key. Each report gets a fresh random
/// distinct ID and no person profile, so reports are not linked to each other
/// or to a user.
enum BugReportPostHogPolicy {
    static let captureURL = URL(string: "https://us.i.posthog.com/i/v0/e/")!
    static let projectAPIKey = "phc_sWiiQ4pogo2wCwmnuBEwSnMNHUNt7AxEoe7mukkkVCQe"
    static let eventName = "bug_report_submitted"
    /// PostHog rejects events over 1 MB; the report text keeps headroom for the
    /// other properties and JSON escaping.
    static let maximumReportTextByteCount = 600_000
    static let timeout: TimeInterval = 30
}

struct BugReportPostHogSender {
    enum SendError: Error, Equatable {
        case encodingFailed
        case rejected(statusCode: Int)
        case invalidResponse
    }

    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    var transport: Transport = { request in
        try await URLSession.shared.data(for: request)
    }

    /// Returns the report ID the user quotes to have the report deleted.
    @discardableResult
    func send(
        reportText: String,
        environment: BugReportEnvironment,
        reportID: UUID = UUID()
    ) async throws -> String {
        let request = try Self.makeRequest(
            reportText: reportText,
            environment: environment,
            reportID: reportID
        )
        let (_, response) = try await transport(request)
        guard let http = response as? HTTPURLResponse else { throw SendError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw SendError.rejected(statusCode: http.statusCode)
        }
        return reportID.uuidString
    }

    static func makeRequest(
        reportText: String,
        environment: BugReportEnvironment,
        reportID: UUID
    ) throws -> URLRequest {
        let (text, truncated) = boundedReportText(reportText)
        var properties: [String: Any] = [
            "$process_person_profile": false,
            "report_id": reportID.uuidString,
            "report_text": text,
            "report_truncated": truncated,
            "report_byte_count": reportText.utf8.count,
            "app_version": environment.appVersion,
            "app_build": environment.appBuild,
            "system_name": environment.systemName,
            "system_version": environment.systemVersion,
            "device_model": environment.deviceModel,
            "locale": environment.localeIdentifier
        ]
        if let freeDiskBytes = environment.freeDiskBytes {
            properties["free_disk_bytes"] = freeDiskBytes
        }
        let body: [String: Any] = [
            "api_key": BugReportPostHogPolicy.projectAPIKey,
            "event": BugReportPostHogPolicy.eventName,
            "distinct_id": reportID.uuidString,
            "timestamp": AutomationLogger.timestampString(from: environment.generatedAt),
            "properties": properties
        ]
        guard JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]) else {
            throw SendError.encodingFailed
        }
        var request = URLRequest(
            url: BugReportPostHogPolicy.captureURL,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: BugReportPostHogPolicy.timeout
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        return request
    }

    /// Over the limit, keeps the device header (everything before the first
    /// `## ` section) and then the newest whole lines that still fit.
    static func boundedReportText(_ text: String) -> (String, Bool) {
        let limit = BugReportPostHogPolicy.maximumReportTextByteCount
        guard text.utf8.count > limit else { return (text, false) }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let headerCount = lines.firstIndex { $0.hasPrefix("## ") } ?? 0
        let header = lines[..<headerCount]
        var byteCount = header.reduce(0) { $0 + $1.utf8.count + 1 }
        guard byteCount <= limit else {
            return (String(decoding: Array(text.utf8.prefix(limit)), as: UTF8.self), true)
        }
        var tail: [Substring] = []
        for line in lines[headerCount...].reversed() {
            let next = byteCount + line.utf8.count + 1
            guard next <= limit else { break }
            tail.append(line)
            byteCount = next
        }
        return ((Array(header) + tail.reversed()).joined(separator: "\n"), true)
    }
}
