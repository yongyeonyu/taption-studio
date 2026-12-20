import Foundation
import BOKKIBYOA

@main
enum LocalExecutionTests {
    static func rejects(_ operation: () async throws -> Void) async throws {
        do { try await operation() }
        catch AgentFailure.conflict { return }
        throw TestFailure.illegalTransition
    }
    enum TestFailure: Error { case illegalTransition }
    static func main() async throws {
        let scope = AgentScope(owner: UUID(), product: UUID(), room: UUID(), agent: UUID())
        let approval = try await EditorApproval(scope: scope, tools: ["save_project"],
                                                write: true, expiry: Date().addingTimeInterval(120))
        for id in ["approval", "failure", "saved"] {
            let ready = try await approval.prepare(id: id, action: "save_project", revision: 1)
            precondition(ready)
            try await approval.decide(id: id, approve: true)
        }
        try await rejects { _ = try await approval.finish(id: "approval", success: true) }
        try await rejects { try await approval.recordApplied(id: "approval") }
        try await approval.claim(id: "failure")
        let failure = try await approval.finish(id: "failure", success: false)
        precondition(failure.phase == .failed)
        try await rejects { try await approval.recordApplied(id: "failure") }
        try await rejects { _ = try await approval.finish(id: "failure", success: true) }
        try await approval.claim(id: "saved")
        try await rejects { try await approval.claim(id: "saved") }
        try await rejects { _ = try await approval.finish(id: "saved", success: true) }
        try await approval.recordApplied(id: "saved")
        try await rejects { _ = try await approval.finish(id: "approval", success: true) }
        let result = try await approval.finish(id: "saved", success: true)
        precondition(result.phase == .completed && result.result != nil)
        print("Approval alone, duplicate claim, failure and foreign receipt denied. Confirmed result completed.")
    }
}
