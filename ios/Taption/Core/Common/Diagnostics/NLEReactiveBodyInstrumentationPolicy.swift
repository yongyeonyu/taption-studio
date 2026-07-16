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

    // Parameter named for the raw playback clock it reports; the old
    // `isPlaying:` label collided with a source pin forbidding views from
    // receiving `isPlaying: model.isPlaying` directly.
    static func logReactiveBodyEval(surface: String, playbackClockIsPlaying: Bool) {
        #if DEBUG
        EditingLatencyInstrumentation.shared.recordReactiveBodyEval(surface: surface)
        #endif
        log(
            PerfSignpost.HotPath.reactiveBodyEval.logEventName,
            fields: [
                "surface": .string(surface),
                "is_playing": .bool(playbackClockIsPlaying)
            ]
        )
    }

    static func logCacheBuild(cache: String, hit: Bool) {
        log(
            PerfSignpost.HotPath.cacheBuild.logEventName,
            fields: [
                PerfSignpost.Field.cache.rawValue: .string(cache),
                PerfSignpost.Field.hit.rawValue: .bool(hit)
            ]
        )
    }

    static func logPlaybackTick(source: String) {
        log(PerfSignpost.HotPath.playbackTick.logEventName, fields: ["source": .string(source)])
    }

    static func logPlaybackTickMainHop(source: String, allocated: Bool) {
        #if DEBUG
        EditingLatencyInstrumentation.shared.recordMainHop(allocated: allocated)
        #endif
        log(
            PerfSignpost.HotPath.playbackTickMainHop.logEventName,
            fields: [
                "source": .string(source),
                PerfSignpost.Field.allocated.rawValue: .bool(allocated)
            ]
        )
    }

    static func flagState(environment: [String: String]) -> String {
        if let explicit = environment["AISS_NLE_REACTIVE_BODY_FLAG_STATE"]?.lowercased() {
            switch explicit {
            case "on", "1", "true", "yes":
                return PerfSignpost.FlagState.on.rawValue
            case "off", "0", "false", "no":
                return PerfSignpost.FlagState.off.rawValue
            default:
                break
            }
        }
        return boolEnvironmentValue("AISS_NLE_PERF_OVERHAUL", environment: environment)
            ? PerfSignpost.FlagState.on.rawValue
            : PerfSignpost.FlagState.off.rawValue
    }

    /// `fields` is an `@autoclosure` so the payload dictionary is built lazily —
    /// only when tracing is enabled. These call sites run per SwiftUI body
    /// re-eval, per cache lookup, and per playback tick, so with tracing off
    /// (the shipping default) the guard returns before any dictionary or
    /// `AutomationLogValue` is allocated. Emitted fields are unchanged when the
    /// trace is on.
    private static func log(_ event: String, fields: @autoclosure () -> [String: AutomationLogValue]) {
        guard isEnabled else { return }
        var resolvedFields = fields()
        resolvedFields[PerfSignpost.Field.flagState.rawValue] = .string(flagState)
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
