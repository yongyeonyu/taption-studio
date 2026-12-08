import Foundation

/// Anonymous usage-flow events (PHG1208A01): app open, screen entry, finished
/// features, user-visible failures and long operations.
///
/// This file never imports the SDK. `FinalierAnalyticsSDK` (app target only)
/// installs the sink at launch; with no sink every call returns quietly, which
/// is also what a build without a project key and the unit-test host do.
///
/// Nothing the user wrote or opened may reach an event: no media, subtitle
/// text, file name, path, URL or project name. Call sites pass closed values
/// (enums, buckets), and `sanitized(event:properties:)` drops every property
/// that is not on the allowlist or does not look like a closed token.
nonisolated enum FinalierAnalytics {
    static let appName = "bokki-studio"
    static let schemaVersion = 1
    static let installIDDefaultsKey = "finalier_analytics_install_id"
    /// Settings > "Send Anonymous Usage Statistics". Stored as the opt-out so
    /// a missing value means on (owner decision 2026-12-08: default on).
    static let usageOptOutDefaultsKey = "finalier_analytics_usage_opt_out"

    enum Screen: String, CaseIterable, Sendable {
        case home, editor, timeline, subtitle_editor, export, settings, help, batch_caption, ai_tools
    }

    enum Outcome: String, Sendable {
        case ok, fail, cancel
    }

    enum Entry: String, Sendable {
        case direct, file, recent_project, deeplink
    }

    static let eventNames: Set<String> = ["app_open", "screen_view", "feature_used", "error", "perf"]

    /// The only property names an event may carry.
    static let allowedPropertyKeys: Set<String> = [
        "app", "schema", "app_version", "build", "build_channel", "locale",
        "$process_person_profile", "$geoip_disable",
        "launch_ms", "is_first_open", "entry",
        "screen", "from_screen", "stay_ms",
        "feature", "action", "result", "value_bucket",
        "error_domain", "error_code", "error_type",
        "operation", "duration_ms", "size_bucket", "duration_bucket", "codec", "resolution",
        "page", "key", "value"
    ]

    /// Device context the SDK adds by itself and that may stay. The device's
    /// user-given name, screen name and every other SDK property are dropped.
    static let sdkContextKeys: Set<String> = [
        "$lib", "$lib_version", "$os_name", "$os_version", "$device_type", "$device_model", "$session_id"
    ]

    /// What the SDK is allowed to do. `FinalierAnalyticsSDK` copies these onto
    /// the SDK configuration, so a test can pin them without linking the SDK.
    struct SDKSettings: Equatable, Sendable {
        var captureScreenViews = false
        var captureApplicationLifecycleEvents = false
        var captureElementInteractions = false
        var sessionReplay = false
        var preloadFeatureFlags = false
        var createsPersonProfiles = false
        var errorAutoCapture = false
        static let shipping = SDKSettings()
    }

    struct Config: Equatable, Sendable {
        let token: String
        let host: String

        /// Reads the build-time values. An empty value, or one where the
        /// `$(…)` placeholder survived, counts as missing.
        static func read(from info: [String: Any]?) -> Config? {
            guard let token = resolved(info?["POSTHOG_API_KEY"]) else { return nil }
            let host = resolved(info?["POSTHOG_HOST"]) ?? "us.i.posthog.com"
            return Config(token: token, host: host)
        }

        static var bundled: Config? { read(from: Bundle.main.infoDictionary) }

        var hostURLString: String { "https://\(host)" }

        private static func resolved(_ raw: Any?) -> String? {
            guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty, !text.contains("$(") else { return nil }
            return text
        }
    }

    /// No SDK under XCTest, nor in a UI-test or automation launch: `AISS_…`
    /// variables are set only by those.
    static func shouldStartSDK(environment: [String: String]) -> Bool {
        environment["XCTestConfigurationFilePath"] == nil
            && !environment.keys.contains { $0.hasPrefix("AISS_") }
    }

    typealias Sink = @Sendable (_ event: String, _ properties: [String: Any]) -> Void

    // MARK: - Events

    static func appOpen(launchMilliseconds: Int, isFirstOpen: Bool, entry: Entry = .direct) {
        guard state.markAppOpened() else { return }
        capture("app_open", [
            "launch_ms": max(0, launchMilliseconds),
            "is_first_open": isFirstOpen,
            "entry": entry.rawValue
        ])
    }

    /// `from` defaults to the screen reported last; `stay_ms` is the time spent there.
    static func screen(_ screen: Screen, from: Screen? = nil) {
        guard hasSink else { return }
        let previous = state.enter(screen)
        guard previous.screen != screen else { return }
        var properties: [String: Any] = ["screen": screen.rawValue]
        if let origin = from ?? previous.screen {
            properties["from_screen"] = origin.rawValue
        }
        if let stay = previous.stayMilliseconds {
            properties["stay_ms"] = stay
        }
        capture("screen_view", properties)
    }

    static func feature(
        _ feature: String,
        _ action: String,
        result: Outcome = .ok,
        _ extra: [String: Any] = [:]
    ) {
        var properties = extra
        properties["feature"] = feature
        properties["action"] = action
        properties["result"] = result.rawValue
        capture("feature_used", properties)
    }

    /// Sends the error's domain, code and type only. `localizedDescription` is
    /// never read: it can carry a file name.
    static func error(_ error: Error, feature: String) {
        guard hasSink else { return }
        let bridged = error as NSError
        capture("error", [
            "error_domain": bridged.domain,
            "error_code": bridged.code,
            "error_type": String(describing: type(of: error)),
            "feature": feature
        ])
    }

    static func perf(_ operation: String, ms: Int, result: Outcome = .ok, _ extra: [String: Any] = [:]) {
        var properties = extra
        properties["operation"] = operation
        properties["duration_ms"] = max(0, ms)
        properties["result"] = result.rawValue
        capture("perf", properties)
    }

    /// One finished video export: the feature event and, when the elapsed time
    /// is known, its `perf` event. Sizes and lengths go as ranges.
    static func exportFinished(
        elapsedMilliseconds: Int?,
        outputBytes: Int64?,
        format: String,
        mediaSeconds: Double? = nil
    ) {
        var extra: [String: Any] = ["codec": format]
        if let outputBytes { extra["size_bucket"] = sizeBucket(bytes: outputBytes) }
        if let mediaSeconds { extra["duration_bucket"] = durationBucket(seconds: mediaSeconds) }
        feature("export", "finish", result: .ok, extra)
        if let elapsedMilliseconds {
            perf("export", ms: elapsedMilliseconds, result: .ok, extra)
        }
    }

    static func capture(_ event: String, _ properties: [String: Any]) {
        guard state.isSendingEnabled, let sink = state.sink else { return }
        var merged = properties
        for (key, value) in state.commonProperties { merged[key] = value }
        guard let clean = sanitized(event: event, properties: merged) else { return }
        sink(event, clean)
    }

    // MARK: - Allowlist

    /// Returns nil for an unknown event. Otherwise keeps only allowlisted keys
    /// whose value is a number, a Bool or a short closed token.
    static func sanitized(
        event: String,
        properties: [String: Any],
        keepingSDKContext: Bool = false
    ) -> [String: Any]? {
        guard eventNames.contains(event) else { return nil }
        var clean: [String: Any] = [:]
        if keepingSDKContext {
            for key in sdkContextKeys {
                if let text = properties[key] as? String, text.utf8.count <= 64, !text.contains("/") {
                    clean[key] = text
                }
            }
        }
        for (key, value) in properties where allowedPropertyKeys.contains(key) {
            switch value {
            case let flag as Bool:
                clean[key] = flag
            case let number as Int:
                clean[key] = number
            case let number as Double where number.isFinite:
                clean[key] = number
            case let text as String where isClosedToken(text):
                clean[key] = text
            default:
                continue
            }
        }
        return clean
    }

    /// Letters, digits, `_`, `-` and `.` only, at most 64 characters: no space,
    /// slash or colon, so a sentence, a path or a URL cannot pass.
    static func isClosedToken(_ text: String) -> Bool {
        guard !text.isEmpty, text.utf8.count <= 64 else { return false }
        return text.unicodeScalars.allSatisfy { scalar in
            switch scalar {
            case "a"..."z", "A"..."Z", "0"..."9", "_", "-", ".":
                return true
            default:
                return false
            }
        }
    }

    // MARK: - Buckets

    /// A count as a range, so the exact number of clips, lines or files stays on the device.
    static func countBucket(_ count: Int) -> String {
        switch count {
        case ..<1: return "0"
        case 1: return "1"
        case 2...5: return "2-5"
        case 6...20: return "6-20"
        case 21...100: return "21-100"
        case 101...500: return "101-500"
        default: return "500_plus"
        }
    }

    static func durationBucket(seconds: Double) -> String {
        switch seconds {
        case ..<60: return "under_1m"
        case ..<300: return "1-5m"
        case ..<900: return "5-15m"
        case ..<3600: return "15-60m"
        default: return "60m_plus"
        }
    }

    static func sizeBucket(bytes: Int64) -> String {
        let megabytes = Double(bytes) / 1_048_576
        switch megabytes {
        case ..<10: return "under_10mb"
        case ..<100: return "10-100mb"
        case ..<500: return "100-500mb"
        case ..<2048: return "500mb-2gb"
        default: return "2gb_plus"
        }
    }

    // MARK: - Install identity and common properties

    /// A random per-install ID. Never the vendor or advertising identifier.
    static func installID(defaults: UserDefaults = .standard) -> (id: String, isNew: Bool) {
        if let existing = defaults.string(forKey: installIDDefaultsKey), !existing.isEmpty {
            return (existing, false)
        }
        let created = UUID().uuidString
        defaults.set(created, forKey: installIDDefaultsKey)
        return (created, true)
    }

    static func commonProperties(
        info: [String: Any]?,
        buildChannel: String,
        localeIdentifier: String
    ) -> [String: Any] {
        [
            "app": appName,
            "schema": schemaVersion,
            "app_version": (info?["CFBundleShortVersionString"] as? String) ?? "unknown",
            "build": (info?["CFBundleVersion"] as? String) ?? "unknown",
            "build_channel": buildChannel,
            "locale": localeIdentifier,
            "$process_person_profile": false,
            "$geoip_disable": true
        ]
    }

    // MARK: - Usage statistics switch

    static func isUsageSharingEnabled(defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: usageOptOutDefaultsKey)
    }

    /// Persists the choice and applies it at once: off stops every usage event
    /// here and tells the SDK to opt out; on resumes both. User-sent problem
    /// reports do not pass through this type and are not affected.
    static func setUsageSharingEnabled(_ isEnabled: Bool, defaults: UserDefaults = .standard) {
        defaults.set(!isEnabled, forKey: usageOptOutDefaultsKey)
        state.setSendingEnabled(isEnabled)?(isEnabled)
    }

    // MARK: - Sink

    /// True only while events can leave: a sink is installed and the user has
    /// not turned usage statistics off. Call sites use it to skip work.
    static var hasSink: Bool { state.isSendingEnabled && state.sink != nil }

    /// `isSendingEnabled` is the stored switch at launch. `onSendingEnabledChange`
    /// lets the SDK follow later changes of the switch.
    static func install(
        sink: @escaping Sink,
        commonProperties: [String: Any],
        isSendingEnabled: Bool = true,
        onSendingEnabledChange: (@Sendable (Bool) -> Void)? = nil
    ) {
        state.install(
            sink: sink,
            commonProperties: commonProperties,
            isSendingEnabled: isSendingEnabled,
            onSendingEnabledChange: onSendingEnabledChange
        )
    }

    /// Tests only: removes the sink and forgets the screen and app-open state.
    static func resetForTesting() {
        state.reset()
    }

    private static let state = State()

    private final class State: @unchecked Sendable {
        private let lock = NSLock()
        private var storedSink: Sink?
        private var storedCommon: [String: Any] = [:]
        private var appOpened = false
        private var currentScreen: Screen?
        private var enteredAt: Date?

        private var sendingEnabled = true
        private var sendingEnabledChange: (@Sendable (Bool) -> Void)?

        var isSendingEnabled: Bool { lock.withLock { sendingEnabled } }

        /// Returns the SDK hook to call outside the lock.
        func setSendingEnabled(_ isEnabled: Bool) -> (@Sendable (Bool) -> Void)? {
            lock.withLock {
                sendingEnabled = isEnabled
                return sendingEnabledChange
            }
        }

        var sink: Sink? { lock.withLock { storedSink } }
        var commonProperties: [String: Any] { lock.withLock { storedCommon } }

        func install(
            sink: @escaping Sink,
            commonProperties: [String: Any],
            isSendingEnabled: Bool,
            onSendingEnabledChange: (@Sendable (Bool) -> Void)?
        ) {
            lock.withLock {
                storedSink = sink
                storedCommon = commonProperties
                sendingEnabled = isSendingEnabled
                sendingEnabledChange = onSendingEnabledChange
            }
        }

        func markAppOpened() -> Bool {
            lock.withLock {
                guard !appOpened else { return false }
                appOpened = true
                return true
            }
        }

        func enter(_ screen: Screen) -> (screen: Screen?, stayMilliseconds: Int?) {
            lock.withLock {
                let previous = currentScreen
                let now = Date()
                let stay = enteredAt.map { max(0, Int(now.timeIntervalSince($0) * 1000)) }
                if previous != screen {
                    currentScreen = screen
                    enteredAt = now
                }
                return (previous, previous == nil ? nil : stay)
            }
        }

        func reset() {
            lock.withLock {
                storedSink = nil
                storedCommon = [:]
                sendingEnabled = true
                sendingEnabledChange = nil
                appOpened = false
                currentScreen = nil
                enteredAt = nil
            }
        }
    }
}
