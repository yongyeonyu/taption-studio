import Foundation
import BOKKIBYOA

/// Local approval authority. UUIDs never leave this process as credentials.
actor EditorApproval {
    private let workflow: AgentWorkflow
    private let scope: AgentScope
    private let session: UUID
    private let handle: UUID
    private var proposals: [String: AgentProposal] = [:]

    init(scope: AgentScope, tools: Set<String>, write: Bool, expiry: Date) async throws {
        let workflow = AgentWorkflow(owner: scope.owner)
        let permissions: Set<AgentPermission> = write ? [.read, .preview, .execute, .result] : [.read, .result]
        let handle = try await workflow.issue(by: scope.owner, scope: scope, permissions: permissions,
                                               tools: tools, exchangeBy: expiry, expires: expiry)
        self.scope = scope
        self.workflow = workflow
        self.handle = handle
        self.session = try await workflow.exchange(handle, scope: scope)
    }

    func prepare(id: String, action: String, revision: Int) async throws -> Bool {
        let proposal = proposals[id] ?? AgentProposal(conversation: scope.room, command: UUID(),
            target: UUID(), options: UUID(), revision: revision, tool: action)
        guard proposal.tool == action, proposal.revision == revision else { throw AgentFailure.conflict }
        proposals[id] = proposal
        let current = try await workflow.submit(proposal, session: session, scope: scope)
        if current.phase == .pending { return true }
        guard current.phase == .accepted else { return false }
        _ = try await workflow.update(proposal, session: session, scope: scope, action: .previewReady)
        return true
    }

    func decide(id: String, approve: Bool) async throws {
        guard let proposal = proposals[id] else { throw AgentFailure.conflict }
        _ = try await workflow.update(proposal, session: session, scope: scope,
            action: approve ? .approve(scope.owner) : .reject(scope.owner))
    }

    private var claimed: Set<UUID> = []
    private var committed: [UUID: (proposal: AgentProposal, receipt: UUID)] = [:]

    func claim(id: String) async throws {
        guard let proposal = proposals[id] else { throw AgentFailure.conflict }
        let command = try await workflow.applyOnce(proposal, session: session, scope: scope) { $0.command }
        claimed.insert(command)
    }

    /// Called only after the editor verifies the resulting clip or a successful
    /// file write. Dispatch by itself never creates a receipt.
    func recordApplied(id: String) throws {
        guard let proposal = proposals[id], claimed.remove(proposal.command) != nil,
              committed[proposal.command] == nil else { throw AgentFailure.conflict }
        committed[proposal.command] = (proposal, UUID())
    }

    func finish(id: String, success: Bool) async throws -> AgentStatus {
        guard let proposal = proposals[id] else { throw AgentFailure.conflict }
        if !success {
            guard committed[proposal.command] == nil else { throw AgentFailure.conflict }
            claimed.remove(proposal.command)
            return try await workflow.update(proposal, session: session, scope: scope, action: .fail)
        }
        guard let saved = committed[proposal.command], saved.proposal == proposal else {
            throw AgentFailure.conflict
        }
        try await workflow.confirmSaved(proposal, receipt: saved.receipt, session: session, scope: scope) {
            candidate in candidate == saved.proposal ? saved.receipt : nil
        }
        return try await workflow.update(proposal, session: session, scope: scope, action: .complete(saved.receipt))
    }

    func revoke() async { try? await workflow.revoke(handle, by: scope.owner) }
}
