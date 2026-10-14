import Foundation

/// Transient correlation only. Never persisted into projects or queue snapshots.
/// All fields pass through the existing diagnostics privacy policy and writer.
nonisolated struct ProjectOperationTrace: Sendable {
    let id: UUID
    let operation: String
    private let startedAt: TimeInterval
    private var context: [String: AutomationLogValue]
    private let logger: AutomationLogger

    init(_ operation: String, fields: [String: AutomationLogValue] = [:],
         logger: AutomationLogger = .shared) {
        id = UUID()
        self.operation = operation
        startedAt = ProcessInfo.processInfo.systemUptime
        context = fields
        self.logger = logger
    }

    func adding(_ fields: [String: AutomationLogValue]) -> Self {
        var copy = self
        copy.context.merge(fields) { _, value in value }
        return copy
    }

    func log(_ stage: String, _ status: String = "started",
             fields: [String: AutomationLogValue] = [:], error: Error? = nil) {
        var values = context.merging(fields) { _, value in value }
        values["operation_id"] = .string(id.uuidString)
        values["operation"] = .string(operation)
        values["stage"] = .string(stage)
        values["status"] = .string(status)
        values["elapsed_ms"] = .double(max(0, ProcessInfo.processInfo.systemUptime - startedAt) * 1_000)
        if let error {
            var current: NSError? = error as NSError
            var seen = Set<ObjectIdentifier>()
            for depth in 0..<4 {
                guard let failure = current, seen.insert(ObjectIdentifier(failure)).inserted else { break }
                let prefix = depth == 0 ? "error" : "underlying_\(depth)_error"
                values[prefix + "_domain"] = .string(failure.domain)
                values[prefix + "_code"] = .int(failure.code)
                values[prefix + "_reason"] = .string(failure.localizedDescription)
                if let path = failure.userInfo[NSFilePathErrorKey] as? String {
                    values[prefix + "_path"] = .string(path)
                }
                current = failure.userInfo[NSUnderlyingErrorKey] as? NSError
            }
        }
        logger.log("project_operation", fields: values)
    }
}
