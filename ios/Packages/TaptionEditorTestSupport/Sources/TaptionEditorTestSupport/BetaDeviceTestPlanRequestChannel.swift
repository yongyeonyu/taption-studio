import Foundation

#if DEBUG

/// File-based front end for the beta device test runner (KPD-151 slice 1).
///
/// Dropping a JSON request at `Documents/TaptionTests/inbox/plan-request.json`
/// triggers a beta device test on the next launch without a Mac: the request
/// is translated into synthesized environment entries (including
/// `TAPTION_BETA_DEVICE_TEST=1`, so a valid file alone triggers a run) that
/// are overlaid on the process environment, and the merged dictionary is fed
/// through the existing `BetaDeviceTestConfiguration.make(environment:)`
/// parser — the file channel never grows a second configuration parser.
///
/// Merge precedence, lowest to highest:
/// 1. process environment
/// 2. the request's `environment` key/value overrides
/// 3. the request's typed fields (`plan`, `run_id`)
/// 4. the synthesized `TAPTION_BETA_DEVICE_TEST=1` trigger flag
///
/// The request file is always consumed (moved to `processed/`, or deleted if
/// the move fails) once it has been read — even when its content turns out to
/// be malformed — so a crash or relaunch can never re-trigger the same run in
/// a loop. A request that could not be moved or deleted must not start a run
/// for the same reason (`allowsRun(after:)`).
///
/// The channel sits behind the same gate as the runner itself: DEBUG builds
/// on the internal channel only. Release users are never affected.
public nonisolated enum BetaDeviceTestPlanRequestChannel {
    public static let supportedSchemaVersion = 1
    /// Container-root-relative run directory root, mirroring the
    /// `REMOTE_TEST_DIR` convention in `Scripts/run_beta_device_test.sh`.
    public static let runDirectoryRootRelativePath = "Library/Caches/TaptionBetaDeviceTest"
    /// Environment keys the request file may override. Mirrors the launch
    /// environment families injected by `Scripts/run_beta_device_test.sh`.
    public static let allowedEnvironmentKeyPrefixes = ["TAPTION_", "AISS_"]

    private static let runIDAllowedCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"
    )

    public struct Request: Codable, Equatable, Sendable {
        public let schemaVersion: Int
        public let plan: String?
        public let runID: String?
        public let environment: [String: String]?

        enum CodingKeys: String, CodingKey {
            case schemaVersion = "schema_version"
            case plan
            case runID = "run_id"
            case environment
        }
    }

    /// State of the inbox file as observed by the IO wrapper.
    public enum RequestFile: Equatable, Sendable {
        /// No request file exists — the env channel behavior is unchanged.
        case absent
        /// A file exists but its bytes could not be read.
        case unreadable(detail: String)
        /// The request file's raw bytes.
        case contents(Data)
    }

    /// How the IO wrapper disposed of a present request file.
    public enum Consumption: Equatable, Sendable {
        case movedToProcessed(URL)
        case deletedAfterMoveFailure(detail: String)
        /// The file could neither be moved nor deleted and may still be
        /// present — running now would re-trigger on every launch.
        case failed(detail: String)
    }

    public struct Decision: Equatable, Sendable {
        /// Environment the runner should use: the process environment overlaid
        /// by the request file's synthesized entries (file wins). Identical to
        /// the process environment when there is no accepted request.
        public let effectiveEnvironment: [String: String]
        /// True whenever a request file was present (readable or not). The
        /// caller must move the file aside regardless of acceptance.
        public let shouldConsumeRequestFile: Bool
        /// snake_case token describing why a present file produced no run.
        public let rejectionReason: String?
        /// Free-form detail for diagnostics (decode errors, offending keys).
        public let rejectionDetail: String?
        /// The parsed request when the file was accepted.
        public let acceptedRequest: Request?
    }

    public static func decide(
        requestFile: RequestFile,
        processEnvironment: [String: String]
    ) -> Decision {
        switch requestFile {
        case .absent:
            return Decision(
                effectiveEnvironment: processEnvironment,
                shouldConsumeRequestFile: false,
                rejectionReason: nil,
                rejectionDetail: nil,
                acceptedRequest: nil
            )
        case .unreadable(let detail):
            return rejection(
                processEnvironment,
                reason: "request_file_unreadable",
                detail: detail
            )
        case .contents(let data):
            return decideContents(data, processEnvironment: processEnvironment)
        }
    }

    /// A request file that could not be moved or deleted must not start a
    /// run — otherwise every relaunch would re-trigger the same plan.
    public static func allowsRun(after consumption: Consumption) -> Bool {
        switch consumption {
        case .movedToProcessed, .deletedAfterMoveFailure:
            return true
        case .failed:
            return false
        }
    }

    public static func isValidRunID(_ runID: String) -> Bool {
        guard runID != ".", runID != ".." else { return false }
        return runID.unicodeScalars.allSatisfy { runIDAllowedCharacters.contains($0) }
    }

    private static func decideContents(
        _ data: Data,
        processEnvironment: [String: String]
    ) -> Decision {
        let decoder = JSONDecoder()
        let probe: SchemaVersionProbe
        do {
            probe = try decoder.decode(SchemaVersionProbe.self, from: data)
        } catch {
            return rejection(
                processEnvironment,
                reason: "malformed_json",
                detail: String(describing: error)
            )
        }
        guard let schemaVersion = probe.schemaVersion else {
            return rejection(
                processEnvironment,
                reason: "missing_schema_version",
                detail: "schema_version is required and must be an integer"
            )
        }
        guard schemaVersion == supportedSchemaVersion else {
            return rejection(
                processEnvironment,
                reason: "unsupported_schema_version",
                detail: "schema_version \(schemaVersion) is not supported; this build supports \(supportedSchemaVersion)"
            )
        }
        let request: Request
        do {
            request = try decoder.decode(Request.self, from: data)
        } catch {
            return rejection(
                processEnvironment,
                reason: "malformed_request",
                detail: String(describing: error)
            )
        }

        let environmentOverrides = request.environment ?? [:]
        let invalidKeys = environmentOverrides.keys
            .filter { key in !allowedEnvironmentKeyPrefixes.contains(where: key.hasPrefix) }
            .sorted()
        guard invalidKeys.isEmpty else {
            return rejection(
                processEnvironment,
                reason: "unsupported_environment_key",
                detail: "environment keys must start with TAPTION_ or AISS_: \(invalidKeys.joined(separator: ", "))"
            )
        }

        let runID = normalizedOptional(request.runID)
        if let runID, !isValidRunID(runID) {
            return rejection(
                processEnvironment,
                reason: "invalid_run_id",
                detail: "run_id may only contain letters, digits, '.', '_', '-' and may not be '.' or '..'"
            )
        }

        var effectiveEnvironment = processEnvironment
        for (key, value) in environmentOverrides {
            effectiveEnvironment[key] = value
        }
        if let plan = normalizedOptional(request.plan) {
            // Unknown plan names are intentionally not validated here: the
            // existing make(environment:) parser falls back to nle_playback,
            // exactly as it does for the env channel.
            effectiveEnvironment["TAPTION_BETA_DEVICE_TEST_PLAN"] = plan
        }
        if let runID {
            effectiveEnvironment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] =
                "\(runDirectoryRootRelativePath)/\(runID)"
        }
        // A valid request always triggers a run; the trigger flag cannot be
        // disabled through the request's own environment overrides.
        effectiveEnvironment["TAPTION_BETA_DEVICE_TEST"] = "1"

        return Decision(
            effectiveEnvironment: effectiveEnvironment,
            shouldConsumeRequestFile: true,
            rejectionReason: nil,
            rejectionDetail: nil,
            acceptedRequest: request
        )
    }

    private static func rejection(
        _ processEnvironment: [String: String],
        reason: String,
        detail: String
    ) -> Decision {
        Decision(
            effectiveEnvironment: processEnvironment,
            shouldConsumeRequestFile: true,
            rejectionReason: reason,
            rejectionDetail: detail,
            acceptedRequest: nil
        )
    }

    private static func normalizedOptional(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private struct SchemaVersionProbe: Decodable {
        let schemaVersion: Int?

        enum CodingKeys: String, CodingKey {
            case schemaVersion = "schema_version"
        }
    }
}

/// Thin FileManager wrapper around the plan-request inbox. All decision logic
/// lives in `BetaDeviceTestPlanRequestChannel`; this type only reads the file
/// and moves it aside.
public nonisolated struct BetaDeviceTestPlanRequestInbox {
    public struct TakenRequest: Equatable {
        /// Never `.absent` — `takeRequestFile` returns nil in that case.
        public let requestFile: BetaDeviceTestPlanRequestChannel.RequestFile
        public let consumption: BetaDeviceTestPlanRequestChannel.Consumption
    }

    let fileManager: FileManager
    public let documentsDirectory: URL

    public init(fileManager: FileManager = .default, documentsDirectory: URL? = nil) {
        self.fileManager = fileManager
        self.documentsDirectory = documentsDirectory
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    public var inboxDirectoryURL: URL {
        documentsDirectory
            .appendingPathComponent("TaptionTests", isDirectory: true)
            .appendingPathComponent("inbox", isDirectory: true)
    }

    public var requestFileURL: URL {
        inboxDirectoryURL.appendingPathComponent("plan-request.json", isDirectory: false)
    }

    public var processedDirectoryURL: URL {
        inboxDirectoryURL.appendingPathComponent("processed", isDirectory: true)
    }

    /// Reads the pending request file and immediately moves it aside — even
    /// when the bytes could not be read — so a crash or relaunch can never
    /// re-trigger the same run. Returns nil when no request file exists.
    public func takeRequestFile(now: Date = Date()) -> TakenRequest? {
        let requestURL = requestFileURL
        guard fileManager.fileExists(atPath: requestURL.path) else { return nil }

        let requestFile: BetaDeviceTestPlanRequestChannel.RequestFile
        do {
            requestFile = .contents(try Data(contentsOf: requestURL))
        } catch {
            requestFile = .unreadable(detail: error.localizedDescription)
        }

        let processedURL = processedDirectoryURL.appendingPathComponent(
            Self.processedFilename(now: now),
            isDirectory: false
        )
        do {
            try fileManager.createDirectory(
                at: processedDirectoryURL,
                withIntermediateDirectories: true
            )
            try fileManager.moveItem(at: requestURL, to: processedURL)
            return TakenRequest(
                requestFile: requestFile,
                consumption: .movedToProcessed(processedURL)
            )
        } catch {
            let moveFailure = error.localizedDescription
            do {
                try fileManager.removeItem(at: requestURL)
                return TakenRequest(
                    requestFile: requestFile,
                    consumption: .deletedAfterMoveFailure(
                        detail: "move failed (\(moveFailure)); request file deleted instead"
                    )
                )
            } catch {
                return TakenRequest(
                    requestFile: requestFile,
                    consumption: .failed(
                        detail: "could not move (\(moveFailure)) or delete (\(error.localizedDescription)) request file"
                    )
                )
            }
        }
    }

    public static func processedFilename(now: Date) -> String {
        // Compact UTC stamp plus a random suffix so repeated consumes within
        // the same second never collide.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let suffix = UUID().uuidString.prefix(8).lowercased()
        return "plan-request-\(formatter.string(from: now))-\(suffix).json"
    }
}
#endif
