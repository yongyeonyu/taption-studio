import BOKKIBYOA
import SwiftUI

/// Supplied only by the product's authenticated account layer. No editable host or ticket.
nonisolated struct EditorHubIdentity: Sendable {
    let account: UUID
    let allowedTools: Set<String>
    // Only the authenticated product connector can deliver a scoped grant.
    // The recipient is selected locally. No grant is copied or displayed.
    typealias Delivery = @Sendable (UUID, EditorHubRecipient, String, BYOAHub.BridgeGrant) async throws -> Void
    let deliver: Delivery?
    // The account provider owns the pinned product origin and its authenticated
    // transport. No URL, owner, device or tool list comes from the agent.
    let postTicket: @Sendable () async throws -> Data

    private struct TicketReply: Decodable {
        let account: UUID
        let product, ticket: String
        let tools: [String]
    }

    func connect(_ connection: AgentConnection) async throws -> BYOAHub {
        let account = self.account
        if let saved = try await Task.detached(operation: {
            try HubKeychain.load(connection, account: account)
        }).value { return saved }
        let data = try await postTicket()
        guard data.count <= 18000 else { throw BYOAHub.Failure.invalidResponse }
        let reply = try JSONDecoder().decode(TicketReply.self, from: data)
        guard Set(reply.tools) == allowedTools, !allowedTools.isEmpty, reply.account == account, reply.product == "finalier",
              !reply.ticket.isEmpty, reply.ticket.utf8.count <= 16384 else {
            throw BYOAHub.Failure.invalidResponse
        }
        let ticket = reply.ticket
        try Task.checkCancellation()
        let hub = try await BYOAHub.connect(to: connection, ticket: ticket)
        do {
            try await Task.detached { try HubKeychain.save(hub, account: account) }.value
        } catch {
            try? await hub.revoke()
            throw error
        }
        return hub
    }

    func forget(_ connection: AgentConnection) async throws {
        let account = self.account
        try await Task.detached { try HubKeychain.forget(connection, account: account) }.value
    }
}

nonisolated enum EditorHubRecipient: String, Sendable {
    case pickle, keyring
}

extension EnvironmentValues {
    @Entry var editorHubIdentity: EditorHubIdentity? = nil
}

/// The hub gets only opaque proposal identifiers. Local project identifiers never leave the editor.
struct EditorHubPanel: View {
    let identity: EditorHubIdentity
    let connection: AgentConnection
    let dispatch: (String, String?) -> Bool
    @Environment(\.agentClipBridge) private var bridge
    @Environment(\.appUILocalization) private var loc
    @Environment(\.scenePhase) private var scene
    @State private var hub: BYOAHub?
    @State private var candidate: AgentClipPreview?
    @State private var offers = EditorHubOffers()
    @State private var page = 0
    @State private var recipient: EditorHubRecipient = .pickle
    @State private var scopedTool = EditorAgentActions.trim
    @State private var scopedBridge: UUID?
    @State private var deadline = Date.distantPast
    @State private var inputTool = EditorAgentTool.searchSubtitle.rawValue
    @State private var draft = ""
    @State private var publishedInput = ""
    @State private var publication = UUID()
    @State private var job: AgentStatus?
    @State private var busy = false
    @State private var failed = false
    @State private var visible = false
    @State private var setup = false
    @State private var generation = UUID()

    private var inputChoices: [String] {
        EditorHubOffers.inputChoices(EditorAgentActions.ids, allowed: identity.allowedTools)
    }

    var body: some View {
        EditorAgentSettingsForm(hub: hub) { controls.disabled(busy) }
        .onAppear { visible = true }
        .onDisappear {
            visible = false
            if let hub {
                let id = scopedBridge
                scopedBridge = nil
                page = 0
                job = nil
                resetInput()
                Task {
                    if let id { try? await hub.revokeBridge(id) }
                    try? await hub.publish([])
                }
            }
        }
        .task(id: generation) {
            guard let hub else { return }
            await observe(hub)
        }
    }

    private var controls: some View {
        VStack {
            if let hub {
                Button(loc.text(AppUIStrings.settingsAIAgentConnectionTabTitle)) { setup = true }
                    .sheet(isPresented: $setup) { BYOAConnectView(hub: hub) }
                if identity.deliver != nil {
                    if let scopedBridge {
                        Text(loc.text(recipient == .pickle ? AppUIStrings.agentPickleName : AppUIStrings.agentKeyringName))
                        Text(EditorAgentActions.title(scopedTool, loc) ?? scopedTool)
                        Button(loc.text(AppUIStrings.agentDisconnect)) { endBridge(hub, scopedBridge) }
                            .disabled(job != nil)
                    } else if job == nil {
                        Picker(loc.text(AppUIStrings.settingsAIAgentConnectionTabTitle), selection: $recipient) {
                            Text(loc.text(AppUIStrings.agentPickleName)).tag(EditorHubRecipient.pickle)
                            Text(loc.text(AppUIStrings.agentKeyringName)).tag(EditorHubRecipient.keyring)
                        }.pickerStyle(.segmented)
                        Picker(loc.text(AppUIStrings.settingsAIAgentConnectionTabTitle), selection: $scopedTool) {
                            ForEach(EditorAgentActions.ids.filter { identity.allowedTools.contains($0) }, id: \.self) { name in
                                Text(EditorAgentActions.title(name, loc) ?? name).tag(name)
                            }
                        }
                        .onAppear {
                            if !identity.allowedTools.contains(scopedTool),
                               let first = EditorAgentActions.ids.first(where: identity.allowedTools.contains) {
                                scopedTool = first
                            }
                        }
                        Button(loc.text(AppUIStrings.agentConnect)) { startBridge(hub) }
                            .disabled(!identity.allowedTools.contains(scopedTool))
                    }
                }
                if job == nil {
                    if identity.deliver == nil && !identity.allowedTools.isSubset(of: Set(EditorAgentActions.minimalHubTools)) {
                        Picker(loc.text(AppUIStrings.settingsAIAgentConnectionTabTitle), selection: $page) {
                            Text(verbatim: "1–50").tag(0)
                            Text(verbatim: "51–84").tag(1)
                            if !inputChoices.isEmpty { Text(verbatim: "85–100").tag(2) }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: page) { _, _ in resetInput() }
                    }
                    if page == 2, !inputChoices.isEmpty {
                        Picker(loc.text(AppUIStrings.settingsAIAgentConnectionTabTitle), selection: $inputTool) {
                            ForEach(inputChoices, id: \.self) { name in
                                Text(EditorAgentActions.title(name, loc) ?? name).tag(name)
                            }
                        }
                        .disabled(scopedBridge != nil)
                        .onAppear {
                            if !inputChoices.contains(inputTool), let first = inputChoices.first {
                                inputTool = first
                            }
                        }
                        .onChange(of: inputTool) { _, _ in resetInput() }
                        TextField(EditorAgentActions.title(inputTool, loc) ?? inputTool, text: $draft)
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: draft) { _, _ in
                                if !publishedInput.isEmpty { offers = EditorHubOffers(); publishedInput = ""; publication = UUID() }
                            }
                        Button(loc.text(AppUIStrings.commonApplyTitle)) {
                            offers = EditorHubOffers()
                            publishedInput = draft
                            publication = UUID()
                        }
                        .disabled(!EditorAgentTool.accepts(inputTool, value: draft))
                    }
                }
                if let job, let candidate, let item = offers.matching(job.proposal) {
                    Text(EditorAgentActions.title(job.proposal.tool, loc) ?? job.proposal.tool)
                    if let value = item.value {
                        ScrollView { Text(verbatim: value).fixedSize(horizontal: false, vertical: true) }
                            .frame(maxHeight: 100)
                    }
                    if ["font_size","toggle_bold","restore_style"].contains(job.proposal.tool) {
                        Text(loc.text(AppUIStrings.agentToolSaveProject))
                    }
                    if job.proposal.tool == EditorAgentActions.trim {
                        Text(verbatim: "\(candidate.start)…\(candidate.end) → \(candidate.start)…\(candidate.end - candidate.delta)")
                            .monospacedDigit()
                    }
                    HStack {
                        Button(loc.text(AppUIStrings.agentApprove)) { decide(hub, job, candidate, approve: true) }
                        Button(loc.text(AppUIStrings.agentReject)) { decide(hub, job, candidate, approve: false) }
                    }
                    .disabled(job.phase != .pending)
                    .task(id: job.proposal.command) {
                        guard job.phase == .accepted, candidate == bridge?.preview() else { return }
                        do {
                            let pending = try await hub.report(job, .previewReady)
                            try Task.checkCancellation()
                            if self.job == job, candidate == bridge?.preview() { self.job = pending }
                        } catch {
                            if !Task.isCancelled { failed = true; self.job = nil }
                        }
                    }
                }
                if scopedBridge == nil {
                    Button(loc.text(AppUIStrings.agentDisconnect)) { disconnect(hub) }
                }
            } else {
                Button(loc.text(AppUIStrings.agentConnect)) {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            let connected = try await identity.connect(connection)
                            guard visible else { return }
                            hub = connected
                            failed = false
                            generation = UUID()
                        } catch { failed = true }
                    }
                }
            }
            if failed { Text(loc.text(AppUIStrings.agentFailed)) }
        }
    }

    private func startBridge(_ hub: BYOAHub) {
        guard let deliver = identity.deliver, !busy, job == nil, scopedBridge == nil,
              identity.allowedTools.contains(scopedTool) else { return }
        busy = true
        resetInput()
        let target = recipient
        let tool = scopedTool
        Task {
            defer { busy = false }
            do {
                try await hub.publish([])
                let grant = try await hub.issueBridge(.rest, tools: [tool], ttl: 300)
                do {
                    guard visible, scene == .active else { throw CancellationError() }
                    try await deliver(identity.account, target, "https://" + connection.host, grant)
                    guard visible, scene == .active else { throw CancellationError() }
                } catch {
                    try? await hub.revokeBridge(grant.id)
                    throw error
                }
                scopedBridge = grant.id
                deadline = Date(timeIntervalSince1970: TimeInterval(grant.expires))
                inputTool = tool
                page = EditorHubOffers.requiresInput(tool) ? 2 : 0
                resetInput()
                failed = false
            } catch { failed = true }
        }
    }

    private func endBridge(_ hub: BYOAHub, _ id: UUID) {
        guard !busy, scopedBridge == id else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                if Date() < deadline { try await hub.revokeBridge(id) }
                scopedBridge = nil
                job = nil
                resetInput()
                page = 0
                failed = false
            } catch { failed = true }
        }
    }

    private func resetInput() {
        draft = ""
        publishedInput = ""
        offers = EditorHubOffers()
        publication = UUID()
    }

    private func observe(_ hub: BYOAHub) async {
        var sent: UUID?
        var renew = Date.distantPast
        while !Task.isCancelled {
            do {
                if scene == .active, !busy, let current = bridge?.preview() {
                    if identity.deliver != nil, scopedBridge == nil {
                        try await Task.sleep(for: .seconds(1))
                        continue
                    }
                    if let id = scopedBridge, Date() >= deadline {
                        endBridge(hub, id)
                        try await Task.sleep(for: .seconds(1))
                        continue
                    }
                    if candidate != current || sent != publication || Date() >= renew {
                        let version = publication
                        if candidate != current {
                            job = nil
                            if candidate != nil { publishedInput = ""; draft = "" }
                        }
                        if candidate != current || offers.items.isEmpty {
                            candidate = current
                            let minimal = identity.deliver == nil
                                && identity.allowedTools.isSubset(of: Set(EditorAgentActions.minimalHubTools))
                            let tools = minimal ? EditorAgentActions.minimalHubTools : EditorAgentActions.ids
                            offers.replace(tools: scopedBridge == nil ? tools : [scopedTool], page: minimal ? 0 : page, revision: current.revision,
                                           canTrim: current.issue == nil && current.clip != nil,
                                           inputTool: inputTool, value: publishedInput,
                                           canPreview: current.canShowSelectedVideo)
                        }
                        let choices = offers.items.map(\.proposal).filter { identity.allowedTools.contains($0.tool) }
                        if let id = scopedBridge { try await hub.publish(choices, for: id) }
                        else { try await hub.publish(choices) }
                        try Task.checkCancellation()
                        sent = version
                        renew = Date().addingTimeInterval(220)
                    }
                    if job == nil, sent == publication {
                        let jobs = try await hub.inbox()
                        try Task.checkCancellation()
                        guard !busy, sent == publication, bridge?.preview() == candidate else { continue }
                        for obsolete in jobs where (obsolete.phase == .accepted || obsolete.phase == .pending)
                            && offers.matching(obsolete.proposal) == nil {
                            try Task.checkCancellation()
                            guard sent == publication else { break }
                            _ = try? await hub.report(obsolete, .fail)
                        }
                        guard sent == publication, !busy else { continue }
                        job = jobs.first {
                            ($0.phase == .accepted || $0.phase == .pending) && offers.matching($0.proposal) != nil
                        }
                    }
                }
                try await Task.sleep(for: .seconds(2))
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
                if let reason = error as? BYOAHub.Failure, reason == .server(401) || reason == .expired {
                    self.hub = nil
                    scopedBridge = nil
                    resetInput()
                    job = nil
                    try? await identity.forget(connection)
                    return
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private func decide(_ hub: BYOAHub, _ job: AgentStatus, _ clip: AgentClipPreview, approve: Bool) {
        guard !busy, self.job == job, scene == .active, visible, job.phase == .pending,
              identity.deliver == nil || (scopedBridge != nil && Date() < deadline && scopedTool == job.proposal.tool),
              identity.allowedTools.contains(job.proposal.tool), let item = offers.matching(job.proposal) else { return }
        busy = true
        Task {
            defer {
                self.job = nil
                if page == 2 { resetInput() }
                else {
                    offers.renew(job.proposal)
                    publication = UUID()
                }
                busy = false
            }
            do {
                if !approve { _ = try await hub.report(job, .reject); return }
                guard let bridge, bridge.preview() == clip else {
                    _ = try await hub.report(job, .fail)
                    return
                }
                let running = try await hub.begin(job) { proposal in
                    await MainActor.run {
                        proposal == job.proposal && visible && scene == .active && bridge.preview() == clip
                            && offers.matching(proposal) != nil
                    }
                }
                guard visible, scene == .active, bridge.preview() == clip,
                      offers.consume(running.proposal) != nil else {
                    _ = try await hub.report(running, .fail)
                    return
                }
                let tool = running.proposal.tool
                if EditorExportReceipt.tracks(tool) {
                    let receipt = EditorExportReceipt { success in
                        let result = UUID()
                        for delay in [0, 2, 5, 10, 30] {
                            if delay > 0 {
                                try? await Task.sleep(for: .seconds(delay))
                                if let remote = try? await hub.recover(running.proposal), remote.phase != .running { return }
                            }
                            do {
                                _ = try await hub.report(running, success ? .complete(result) : .fail)
                                return
                            } catch BYOAHub.Failure.server(401) { return }
                            catch { continue }
                        }
                    }
                    let started = EditorExportReceipt.$current.withValue(receipt) { dispatch(tool, item.value) }
                    if !started { receipt.finish(false) }
                    failed = !started
                    return
                }
                let ok = dispatch(tool, item.value) && (tool != EditorAgentActions.trim || bridge.apply(clip))
                // Receipt acknowledges the editor operation, never the eventual render or file write.
                _ = try await hub.report(running, ok ? .complete(UUID()) : .fail)
                failed = !ok
            } catch { failed = true }
        }
    }

    private func disconnect(_ hub: BYOAHub) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await hub.revoke()
                scopedBridge = nil
                self.hub = nil
                generation = UUID()
                job = nil
                candidate = nil
                resetInput()
                try await identity.forget(connection)
                failed = false
            } catch { failed = true }
        }
    }
}

extension EditorHubIdentity {
    /// Called by a signed-in account provider. Product origin is build configuration,
    /// never a URL from an agent, an invitation, or an editable settings field.
    static func authenticated(account: UUID, tools: Set<String>, deliver: Delivery? = nil,
                              accessToken: @escaping @Sendable () async throws -> String) -> Self? {
        guard !tools.isEmpty,
              let host = Bundle.main.object(forInfoDictionaryKey: "FINALIER_ACCOUNT_HOST") as? String,
              host.range(of: #"^[a-z0-9-]+(\.[a-z0-9-]+)+$"#, options: .regularExpression) != nil,
              let url = URL(string: "https://\(host)/v1/finalier/agent-ticket") else { return nil }
        return Self(account: account, allowedTools: tools, deliver: deliver) {
            let token = try await accessToken()
            guard token.utf8.count <= 8192,
                  token.range(of: #"^[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+$"#,
                              options: .regularExpression) != nil else { throw URLError(.userAuthenticationRequired) }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            request.httpMethod = "POST"
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            let config = URLSessionConfiguration.ephemeral
            config.httpShouldSetCookies = false
            config.urlCache = nil
            let client = URLSession(configuration: config, delegate: EditorAgentRedirectGuard(), delegateQueue: nil)
            defer { client.invalidateAndCancel() }
            let (body, response) = try await client.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.url == url, http.mimeType == "application/json" else { throw URLError(.badServerResponse) }
            return body
        }
    }
}
