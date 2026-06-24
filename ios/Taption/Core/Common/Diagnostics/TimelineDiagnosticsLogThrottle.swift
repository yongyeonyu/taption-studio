import Foundation

struct TimelineDiagnosticsLogThrottle {
    private struct Record {
        let identitySignature: String
        let geometrySignature: String
        let loggedAt: TimeInterval
    }

    let minimumInterval: TimeInterval
    private var records: [String: Record] = [:]

    init(minimumInterval: TimeInterval) {
        self.minimumInterval = minimumInterval
    }

    mutating func shouldLog(
        role: String,
        identitySignature: String,
        geometrySignature: String,
        now: TimeInterval
    ) -> Bool {
        guard let last = records[role] else {
            records[role] = Record(
                identitySignature: identitySignature,
                geometrySignature: geometrySignature,
                loggedAt: now
            )
            return true
        }

        if identitySignature != last.identitySignature {
            records[role] = Record(
                identitySignature: identitySignature,
                geometrySignature: geometrySignature,
                loggedAt: now
            )
            return true
        }

        guard geometrySignature != last.geometrySignature,
              now - last.loggedAt >= minimumInterval else {
            return false
        }

        records[role] = Record(
            identitySignature: identitySignature,
            geometrySignature: geometrySignature,
            loggedAt: now
        )
        return true
    }
}
