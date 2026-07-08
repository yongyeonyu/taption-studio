import Foundation

enum NLEReactiveBodyInstrumentationPolicy {
    private static let traceEnabled = boolEnvironmentValue("AISS_NLE_REACTIVE_BODY_TRACE")
    private static let resolvedFlagState = flagState(
        environment: ProcessInfo.processInfo.environment
    )

    static var isEnabled: Bool {
        traceEnabled
    }

    static var flagState: String {
        resolvedFlagState
    }

    static func logReactiveBodyEval(surface: String, isPlaying: Bool) {
        log(
            "nle_reactive_body_eval",
            fields: [
                "surface": .string(surface),
                "is_playing": .bool(isPlaying)
            ]
        )
    }

    static func logCacheBuild(cache: String, hit: Bool) {
        log(
            "nle_cache_build",
            fields: [
                "cache": .string(cache),
                "hit": .bool(hit)
            ]
        )
    }

    static func logPlaybackTick(source: String) {
        log("nle_playback_tick", fields: ["source": .string(source)])
    }

    static func logPlaybackTickMainHop(source: String, allocated: Bool) {
        log(
            "nle_playback_tick_mainhop",
            fields: [
                "source": .string(source),
                "allocated": .bool(allocated)
            ]
        )
    }

    static func flagState(environment: [String: String]) -> String {
        if let explicit = environment["AISS_NLE_REACTIVE_BODY_FLAG_STATE"]?.lowercased() {
            switch explicit {
            case "on", "1", "true", "yes":
                return "on"
            case "off", "0", "false", "no":
                return "off"
            default:
                break
            }
        }
        return boolEnvironmentValue("AISS_NLE_PERF_OVERHAUL", environment: environment) ? "on" : "off"
    }

    private static func log(_ event: String, fields: [String: AutomationLogValue]) {
        guard isEnabled else { return }
        var resolvedFields = fields
        resolvedFields["flag_state"] = .string(flagState)
        AutomationLogger.shared.log(event, fields: resolvedFields)
    }

    private static func boolEnvironmentValue(
        _ name: String,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        guard let rawValue = environment[name]?.lowercased() else { return false }
        switch rawValue {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }
}
