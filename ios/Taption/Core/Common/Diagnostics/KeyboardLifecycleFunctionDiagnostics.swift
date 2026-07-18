import Foundation

/// Lightweight call-site tracing for the software-keyboard lifecycle audit.
///
/// Existing semantic keyboard events remain the source of truth for decisions.
/// This channel fills the gaps between them so a device log can show every
/// participating function that ran immediately before a show, hide, responder
/// transfer, or view replacement.
nonisolated final class KeyboardLifecycleFunctionDiagnostics: @unchecked Sendable {
    static let shared = KeyboardLifecycleFunctionDiagnostics()

    private let lock = NSLock()
    private var lastEmissionUptimeByCallsite: [String: TimeInterval] = [:]

    private init() {}

    func trace(
        phase: String,
        function: String,
        file: String,
        line: Int,
        fields additionalFields: [String: AutomationLogValue],
        flush: Bool,
        minimumInterval: TimeInterval
    ) {
        let uptime = ProcessInfo.processInfo.systemUptime
        let key = "\(file):\(function):\(phase)"
        if minimumInterval > 0 {
            lock.lock()
            let previous = lastEmissionUptimeByCallsite[key] ?? -.infinity
            let shouldEmit = uptime - previous >= minimumInterval
            if shouldEmit {
                lastEmissionUptimeByCallsite[key] = uptime
            }
            lock.unlock()
            guard shouldEmit else { return }
        }

        var fields: [String: AutomationLogValue] = [
            "trace_schema_version": .int(1),
            "input_kind": .string("keyboard_lifecycle_function"),
            "screen": .string("editor"),
            "phase": .string(phase),
            "function": .string(function),
            "file": .string(file),
            "line": .int(line),
            "is_main_thread": .bool(Thread.isMainThread)
        ]
        fields.merge(additionalFields, uniquingKeysWith: { _, new in new })
        let resolvedFields = fields
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                InteractionDiagnosticsLogger.shared.log(
                    "input_keyboard_lifecycle_function",
                    fields: resolvedFields,
                    flush: flush
                )
            }
        } else {
            Task { @MainActor in
                InteractionDiagnosticsLogger.shared.log(
                    "input_keyboard_lifecycle_function",
                    fields: resolvedFields,
                    flush: flush
                )
            }
        }
    }
}

@inline(__always)
nonisolated func logKeyboardLifecycleFunction(
    _ phase: String = "entered",
    function: String = #function,
    file: String = #fileID,
    line: Int = #line,
    fields: [String: AutomationLogValue] = [:],
    flush: Bool = false,
    minimumInterval: TimeInterval = 0.05
) {
    KeyboardLifecycleFunctionDiagnostics.shared.trace(
        phase: phase,
        function: function,
        file: file,
        line: line,
        fields: fields,
        flush: flush,
        minimumInterval: minimumInterval
    )
}
