import BOKKIBYOA
import Foundation

extension AgentClipPreview {
    var canShowSelectedVideo: Bool {
        clip != nil && fps > 0 && issue != "unsupported_clip"
    }
}

/// A single hub publication replaces all previous offers. Values stay on this device.
nonisolated struct EditorHubOffers: Sendable {
    struct Item: Sendable {
        let proposal: AgentProposal
        let value: String?
    }

    private(set) var items: [Item] = []
    private let conversation = UUID()

    static func requiresInput(_ tool: String) -> Bool {
        !EditorAgentTool.accepts(tool, value: nil)
    }

    static func inputChoices(_ tools: [String], allowed: Set<String>) -> [String] {
        tools.filter { allowed.contains($0) && requiresInput($0) }
    }

    mutating func replace(tools: [String], page: Int, revision: Int, canTrim: Bool,
                          inputTool: String, value: String, canPreview: Bool = false) {
        let target = UUID()
        let eligible = tools.filter { !Self.requiresInput($0) }
        var choices = Array(eligible.dropFirst(page * 50).prefix(50)).filter {
            (canTrim || $0 != "shorten_selected_clip_2s")
                && (canPreview || $0 != "preview_selected_clip")
        }
        if page == 2 {
            choices = tools.contains(inputTool) && Self.requiresInput(inputTool)
                && EditorAgentTool.accepts(inputTool, value: value) ? [inputTool] : []
        }
        items = choices.map {
            Item(proposal: AgentProposal(conversation: conversation, command: UUID(),
                target: target, options: UUID(), revision: revision, tool: $0),
                 value: Self.requiresInput($0) ? value : nil)
        }
    }

    func matching(_ proposal: AgentProposal) -> Item? {
        items.first { $0.proposal == proposal }
    }

    mutating func renew(_ proposal: AgentProposal) {
        guard proposal.conversation == conversation else { return }
        items.removeAll { $0.proposal == proposal }
        let next = AgentProposal(conversation: conversation, command: UUID(), target: proposal.target,
            options: proposal.options, revision: proposal.revision, tool: proposal.tool)
        items.append(Item(proposal: next, value: nil))
    }

    mutating func consume(_ proposal: AgentProposal) -> Item? {
        guard let index = items.firstIndex(where: { $0.proposal == proposal }) else { return nil }
        return items.remove(at: index)
    }
}

/// Task-local while dispatching. A picker or background job retains the receipt
/// across the UI boundary, without retaining the editor or any output URL.
nonisolated final class EditorExportReceipt: Sendable {
    @TaskLocal static var current: EditorExportReceipt?
    private let stream: AsyncStream<Bool>.Continuation
    init(_ deliver: @escaping @Sendable (Bool) async -> Void) {
        let pair = AsyncStream<Bool>.makeStream()
        stream = pair.continuation
        Task.detached {
            for await success in pair.stream {
                await deliver(success)
                return
            }
            await deliver(false)
        }
    }
    func finish(_ success: Bool) {
        stream.yield(success)
        stream.finish()
    }
    deinit { stream.finish() }

    static func tracks(_ name: String) -> Bool {
        switch EditorAgentTool(rawValue: name) {
        case .saveProject, .exportVideo, .exportMov, .exportCut, .exportSrt, .exportVtt,
             .exportText, .exportMarkdown, .exportQcCsv, .exportQcText: return true
        default: return false
        }
    }

    @MainActor private static let owners = NSMapTable<AnyObject, NSMutableDictionary>.weakToStrongObjects()
    @MainActor static func bind(_ owner: AnyObject, _ slot: String) {
        let table = owners.object(forKey: owner) ?? NSMutableDictionary()
        (table[slot] as? EditorExportReceipt)?.finish(false)
        table[slot] = current
        owners.setObject(table, forKey: owner)
    }
    @MainActor static func resolve(_ owner: AnyObject, _ slot: String, _ success: Bool) {
        let table = owners.object(forKey: owner)
        (table?[slot] as? EditorExportReceipt)?.finish(success)
        table?.removeObject(forKey: slot)
    }
    @MainActor static func resolve(_ owner: AnyObject, _ slot: String, _ result: Result<URL, Error>) {
        if case .success = result { resolve(owner, slot, true) }
        else { resolve(owner, slot, false) }
    }
}
