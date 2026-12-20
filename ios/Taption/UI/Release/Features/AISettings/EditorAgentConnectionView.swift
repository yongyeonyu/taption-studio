import SwiftUI
import BOKKIBYOA
import UIKit
import TaptionBottomMenuKit

struct AgentClipBridge: Sendable {
    let manage: @MainActor @Sendable (EditorAgentTool) -> Bool
    let preview: @MainActor @Sendable () -> AgentClipPreview
    let apply: @MainActor @Sendable (AgentClipPreview) -> Bool
}

extension EnvironmentValues {
    @Entry var agentClipBridge: AgentClipBridge? = nil
}

/// Only explicitly routed tools are exposed. Opening a panel never confirms its final action.
enum EditorAgentActions {
    static let panels: [PhoneToolID] = [
        .search, .chapters, .autoCaption, .voiceActivity, .cutAnalysis, .speakers,
        .translation, .subtitleStyle, .avatarPacks, .mediaManager, .reviewPackage, .help
    ]
    static let top: [PhoneTopBarActionID] = [.undo, .redo, .export]
    static let trim = "shorten_selected_clip_2s"
    /// Local playhead navigation only. No media or project data is published.
    static let preview = "preview_selected_clip"
    static let minimalHubTools = [EditorAgentTool.helpTour.rawValue, preview]
    static let ids: [String] = EditorAgentTool.allCases.map(\.rawValue) + [trim] + KeyboardShortcutCatalog.remappableActions.map(\.id)
        + panels.map { "open_" + $0.rawValue }
        + top.map { $0 == .export ? "open_export" : $0.rawValue }

    static func title(_ action: String, _ loc: AppUILocalization) -> String? {
        if action == preview { return loc.text(key: "previewSelectedClip", source: "Preview selected clip") }
        if let tool = EditorAgentTool(rawValue: action) { return loc.text(tool.approvalTitle) }
        if action == trim { return loc.text(AppUIStrings.agentTrim) }
        if let item = KeyboardShortcutCatalog.remappableActions.first(where: { $0.id == action }) {
            return loc.text(key: item.titleKey, source: item.titleFallback)
        }
        if let tool = panels.first(where: { "open_" + $0.rawValue == action }) {
            return loc.text(PhoneToolDockPresentation.label(for: tool))
        }
        if let item = top.first(where: { ($0 == .export ? "open_export" : $0.rawValue) == action }) {
            return loc.text(PhoneToolDockPresentation.label(for: item))
        }
        return nil
    }
}

/// No account, project content or cloud STT credentials enter the relay.
nonisolated final class EditorAgentRedirectGuard: NSObject, URLSessionTaskDelegate {
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

nonisolated struct EditorAgentSession: Sendable {
    struct Keys: Decodable {
        let owner, token: String
        let ownerID, productID, roomID, agentID: UUID
    }
    struct Command: Decodable, Identifiable {
        let id, action: String
        let value: String?
    }
    private static let client = URLSession(configuration: .ephemeral,
        delegate: EditorAgentRedirectGuard(), delegateQueue: nil)
    let base: URL
    let invitation: URL
    let connection: AgentConnection
    let canWrite: Bool
    fileprivate let approval: EditorApproval
    let keys: Keys
    let sessionID = UUID()
    let expiry: Date
    let preview: AgentClipPreview?

    static var hubConnection: AgentConnection? {
        guard let host = Bundle.main.object(forInfoDictionaryKey: "FINALIER_BYOA_HUB_HOST") as? String
        else { return nil }
        return AgentConnection(host: host)
    }

    static var configured: AgentConnection? {
        guard hubConnection == nil else { return nil }
        guard let host = Bundle.main.object(forInfoDictionaryKey: "FINALIER_BYOA_HOST") as? String
        else { return nil }
        return AgentConnection(host: host)
    }

    static func request(_ base: URL, _ path: String, _ method: String,
                        owner: String? = nil, body: Data? = nil) async throws -> Data {
        var req = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 10)
        req.httpMethod = method
        req.httpBody = body
        req.httpShouldHandleCookies = false
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let owner { req.setValue("Bearer " + owner, forHTTPHeaderField: "Authorization") }
        return try await fetch(req).0
    }

    static func fetch(_ req: URLRequest) async throws -> (Data, String?) {
        let (bytes, response) = try await client.bytes(for: req)
        if req.httpMethod == "GET", (response as? HTTPURLResponse)?.statusCode == 304 { return (Data(), nil) }
        if (response as? HTTPURLResponse)?.statusCode == 409 { throw URLError(.resourceUnavailable) }
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode)
        else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 16384 else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return (data, http.value(forHTTPHeaderField: "ETag"))
    }

    @MainActor static func connect(connection: AgentConnection, agent: String, canWrite: Bool, preview: AgentClipPreview?) async throws -> Self {
        guard let base = URL(string: "https://\(connection.host)") else { throw URLError(.badURL) }
        let payload: [String: Any] = ["agent": agent, "scope": canWrite ? "write" : "read",
            "actions": EditorAgentActions.ids, "selection": preview?.publicState ?? ["selected": 0]]
        let data = try await request(base, "session", "POST", body: JSONSerialization.data(withJSONObject: payload))
        let keys = try JSONDecoder().decode(Keys.self, from: data)
        guard keys.owner != keys.token,
              connection.changeRequest(token: keys.owner, after: 0) != nil,
              connection.changeRequest(token: keys.token, after: 0) != nil else {
            throw URLError(.cannotParseResponse)
        }
        do {
            let scope = AgentScope(owner: keys.ownerID, product: keys.productID,
                                   room: keys.roomID, agent: keys.agentID)
            let deadline = Int(Date().timeIntervalSince1970) + 590
            let invitation = try await connection.issueInvitation(
                scope: scope, permissions: canWrite ? [.read, .preview, .execute, .result] : [.read, .result],
                tools: Set(EditorAgentActions.ids), exchangeBy: deadline, expires: deadline
            ) { request in
                var authenticated = request
                authenticated.httpShouldHandleCookies = false
                authenticated.setValue("Bearer " + keys.owner, forHTTPHeaderField: "Authorization")
                let (bytes, response) = try await Self.client.bytes(for: authenticated)
                guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                var reply = Data()
                for try await byte in bytes {
                    guard reply.count < 4096 else { throw URLError(.dataLengthExceedsMaximum) }
                    reply.append(byte)
                }
                return (reply, http)
            }
            let expiry = Date(timeIntervalSince1970: TimeInterval(invitation.exchangeBy))
            let approval = try await EditorApproval(scope: scope, tools: Set(EditorAgentActions.ids),
                                                     write: canWrite, expiry: expiry)
            return Self(base: base, invitation: invitation.link, connection: connection, canWrite: canWrite,
                        approval: approval, keys: keys, expiry: expiry, preview: preview)
        } catch {
            _ = try? await request(base, "session", "DELETE", owner: keys.owner)
            throw error
        }
    }

    func close() async {
        await approval.revoke()
        _ = try? await Self.request(base, "session", "DELETE", owner: keys.owner)
    }
}

struct EditorAgentSettingsForm<Content: View>: View {
    let hub: BYOAHub?
    @ViewBuilder let content: () -> Content

    var body: some View {
        Form {
            BYOAAppSettings(product: "finalier", hub: hub) {
                content().buttonStyle(.borderless)
            }
        }
        .scrollContentBackground(.hidden)
        .frame(minHeight: 360)
    }
}

struct EditorAgentConnectionView: View {
    @Environment(\.editorHubIdentity) private var hubIdentity
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.agentClipBridge) private var clipBridge
    @State private var pendingSelection: AgentClipPreview?
    let dispatch: (String, String?) -> Bool
    @Environment(\.appUILocalization) private var loc
    @State private var showingSetup = false
    @State private var agent = "pickle"
    @State private var session: EditorAgentSession?
    @State private var command: EditorAgentSession.Command?
    @State private var handled = Set<String>()
    @State private var sending = false
    @State private var failed = false
    @State private var connecting = false
    @State private var generation = UUID()
    @State private var canWrite = false
    @State private var copied = false

    var body: some View {
        if let hubIdentity, let connection = EditorAgentSession.hubConnection {
            EditorHubPanel(identity: hubIdentity, connection: connection,
                           dispatch: dispatch)
                .id(hubIdentity.account)
        } else if let connection = EditorAgentSession.hubConnection {
            EditorDeviceHubView(connection: connection, dispatch: dispatch)
        } else {
            EditorAgentSettingsForm(hub: nil) {
                if let connection = EditorAgentSession.hubConnection,
                   let issuer = URL(string: "https://" + connection.host) {
                    Text(loc.text(AppUIStrings.agentHubNeedsLogin))
                    Button(loc.text(AppUIStrings.settingsAIAgentConnectionTabTitle)) { showingSetup = true }
                        .sheet(isPresented: $showingSetup) {
                            BYOAConnectView(connection: connection, issuer: issuer)
                        }
                } else {
                    invitationControls()
                }
            }
        }
    }

    private func invitationControls() -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Picker(loc.text(AppUIStrings.settingsAIAgentConnectionTabTitle), selection: $agent) {
                Text(loc.text(AppUIStrings.agentPickleName)).tag("pickle")
                Text(loc.text(AppUIStrings.agentKeyringName)).tag("keyring")
            }
            .pickerStyle(.segmented)
            .disabled(connecting || session != nil)
            Text(loc.text(AppUIStrings.agentSessionDetail))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            Toggle(loc.text(AppUIStrings.agentAllowRequests), isOn: $canWrite)
                .disabled(connecting || session != nil)
            if let connection = EditorAgentSession.configured,
               let raw = Bundle.main.object(forInfoDictionaryKey: "FINALIER_BYOA_ISSUER") as? String,
               let issuer = URL(string: raw), issuer.scheme == "https", issuer.host != nil,
               issuer.user == nil, issuer.password == nil, issuer.query == nil, issuer.fragment == nil {
                Button(loc.text(AppUIStrings.settingsAIAgentConnectionTabTitle)) { showingSetup = true }
                    .disabled(connecting || session != nil)
                    .sheet(isPresented: $showingSetup) {
                        BYOAConnectView(connection: connection, issuer: issuer) {
                            agent = "pickle"
                            showingSetup = false
                        }
                    }
            }
            if EditorAgentSession.configured == nil {
                Text(loc.text(AppUIStrings.agentRelayAddress))
            }
            if let session {
                HStack {
                    Button(loc.text(copied ? AppUIStrings.agentCopied : AppUIStrings.agentCopy)) {
                        let text = session.invitation.absoluteString
                        UIPasteboard.general.setItems([["public.utf8-plain-text": text]],
                            options: [.localOnly: true, .expirationDate: min(session.expiry, Date().addingTimeInterval(120))])
                        copied = true
                    }
                    Button(loc.text(AppUIStrings.agentDisconnect)) { disconnect() }
                }
                if let command, let label = EditorAgentActions.title(command.action, loc) {
                    Text(label)
                    if ["font_size", "toggle_bold", "restore_style"].contains(command.action) {
                        Text(loc.text(AppUIStrings.agentToolSaveProject))
                    }
                    if let value = command.value {
                        ScrollView { Text(verbatim: value).fixedSize(horizontal: false, vertical: true) }
                            .frame(maxHeight: 100)
                    }
                    if command.action == EditorAgentActions.trim, let preview = session.preview {
                        Text(verbatim: "\(preview.start)…\(preview.end) → \(preview.start)…\(preview.end - preview.delta)")
                            .monospacedDigit()
                    }
                    HStack {
                        Button(loc.text(AppUIStrings.agentApprove)) { resolve(command, approve: true) }
                        Button(loc.text(AppUIStrings.agentReject)) { resolve(command, approve: false) }
                    }
                }
            } else {
                Button(loc.text(AppUIStrings.agentConnect)) { connect() }
                    .disabled(connecting || EditorAgentSession.configured == nil)
            }
            if failed { Text(loc.text(AppUIStrings.agentFailed)) }
        }
        .buttonStyle(.bordered)
        .onDisappear { disconnect() }
        .task(id: session?.sessionID) {
            guard let session else { return }
            await poll(session)
        })
    }

    private func connect() {
        guard let connection = EditorAgentSession.configured, !connecting else { return }
        let current = generation
        connecting = true
        failed = false
        Task {
            defer { connecting = false }
            do {
                let next = try await EditorAgentSession.connect(connection: connection, agent: agent, canWrite: canWrite, preview: clipBridge?.preview())
                guard generation == current else { await next.close(); return }
                session = next
            } catch { failed = true }
        }
    }

    private func disconnect() {
        generation = UUID()
        if let session, !sending { Task { await session.close() } }
        session = nil
        command = nil
        handled = []
        copied = false
    }

    private func poll(_ active: EditorAgentSession) async {
        var checkpoint = AgentCheckpoint()
        var failures = 0
        while !Task.isCancelled && session?.keys.owner == active.keys.owner {
            guard Date() < active.expiry else { disconnect(); return }
            do {
                if command == nil && !sending {
                    guard let request = active.connection.changeRequest(
                        token: active.keys.token, after: checkpoint.cursor, etag: checkpoint.etag
                    ) else { throw URLError(.badURL) }
                    let (data, tag) = try await EditorAgentSession.fetch(request)
                    if !data.isEmpty {
                        var hasCommand = false
                        let nextCheckpoint = try checkpoint.applying(status: 200, data: data, etag: tag) { events, _ in
                            hasCommand = events.contains { $0.entity == "command" }
                        }
                        if hasCommand {
                            let bytes = try await EditorAgentSession.request(active.base, "command", "GET",
                                                                             owner: active.keys.owner)
                            guard session?.keys.owner == active.keys.owner else { return }
                            if !bytes.isEmpty {
                                let next = try JSONDecoder().decode(EditorAgentSession.Command.self, from: bytes)
                                guard active.canWrite, EditorAgentTool.accepts(next.action, value: next.value),
                                      !next.id.isEmpty, next.id.utf8.count <= 64,
                                      EditorAgentActions.ids.contains(next.action)
                                else { throw URLError(.cannotParseResponse) }
                                if !handled.contains(next.id),
                                   try await active.approval.prepare(id: next.id, action: next.action,
                                                                     revision: active.preview?.revision ?? 0) {
                                    guard session?.sessionID == active.sessionID else { return }
                                    pendingSelection = clipBridge?.preview()
                                    command = next
                                    if next.action == EditorAgentActions.trim, let issue = active.preview?.issue {
                                        resolve(next, approve: false, reason: issue)
                                    }
                                }
                            }
                        }
                        checkpoint = nextCheckpoint
                    }
                }
                failures = 0
                try await Task.sleep(for: .seconds(2))
            } catch {
                guard !Task.isCancelled, session?.keys.owner == active.keys.owner else { return }
                if (error as? URLError)?.code == .resourceUnavailable || error is AgentFailure {
                    checkpoint = AgentCheckpoint()
                }
                failures += 1
                guard failures < 4 else { disconnect(); failed = true; return }
                try? await Task.sleep(for: .seconds(AgentConnection.retryDelay(attempt: failures)))
            }
        }
    }

    private func resolve(_ pending: EditorAgentSession.Command, approve: Bool, reason: String? = nil) {
        guard let session, session.canWrite, command?.id == pending.id, Date() < session.expiry,
              handled.insert(pending.id).inserted else { return }
        let selection = pendingSelection
        command = nil
        sending = true
        Task {
            do {
                try await session.approval.decide(id: pending.id, approve: approve)
                if approve { try await session.approval.claim(id: pending.id) }
                guard self.session?.sessionID == session.sessionID, Date() < session.expiry else {
                    await session.close()
                    sending = false
                    return
                }
                let status: String
                if let reason { status = reason }
                else if !approve { status = "declined" }
                else if scenePhase != .active || selection == nil || clipBridge?.preview() != selection {
                    status = "stale"
                }
                else if pending.action == EditorAgentActions.trim {
                    if let preview = session.preview, let clipBridge, clipBridge.preview() == preview,
                       dispatch(EditorAgentActions.trim, nil) {
                        let changed = clipBridge.apply(preview)
                        let actual = clipBridge.preview()
                        status = changed && actual.sameDocument(as: preview) && actual.clip == preview.clip
                            && actual.end == preview.end - preview.delta ? "applied" : "blocked"
                    } else { status = "stale" }
                } else if session.preview.map({ initial in selection?.sameDocument(as: initial) == true }) != true {
                    status = "stale"
                } else {
                    if EditorExportReceipt.tracks(pending.action) {
                        let saved: Bool = await withCheckedContinuation { continuation in
                            let receipt = EditorExportReceipt { continuation.resume(returning: $0) }
                            let started = EditorExportReceipt.$current.withValue(receipt) {
                                dispatch(pending.action, pending.value)
                            }
                            if !started { receipt.finish(false) }
                        }
                        status = saved ? "applied" : "blocked"
                    } else {
                        status = dispatch(pending.action, pending.value) ? "dispatched" : "blocked"
                    }
                }
                if approve && status != "dispatched" {
                    if status == "applied" { try await session.approval.recordApplied(id: pending.id) }
                    _ = try await session.approval.finish(id: pending.id, success: status == "applied")
                }
                let body = try JSONEncoder().encode(["id":pending.id, "status":status])
                _ = try await EditorAgentSession.request(session.base, "result", "POST", owner: session.keys.owner, body: body)
            } catch {
                if self.session?.keys.owner == session.keys.owner { disconnect(); failed = true }
            }
            sending = false
            if self.session?.keys.owner != session.keys.owner { await session.close() }
        }
    }
}


extension EditorAgentTool {
    @MainActor var approvalTitle: String {
        switch self {
        case .searchSubtitle: AppUIStrings.agentToolSearchSubtitle
        case .editSubtitle: AppUIStrings.agentToolEditSubtitle
        case .seekFrame: AppUIStrings.agentToolSeekFrame
        case .addChapter: AppUIStrings.agentToolAddChapter
        case .jumpChapter: AppUIStrings.agentToolJumpChapter
        case .copyChapters: AppUIStrings.agentToolCopyChapters
        case .startCaptions: AppUIStrings.agentToolStartCaptions
        case .stopCaptions: AppUIStrings.agentToolStopCaptions
        case .detectSpeech: AppUIStrings.agentToolDetectSpeech
        case .analyzeCuts: AppUIStrings.agentToolAnalyzeCuts
        case .identifySpeakers: AppUIStrings.agentToolIdentifySpeakers
        case .startTranslation: AppUIStrings.agentToolStartTranslation
        case .cancelTranslation: AppUIStrings.agentToolCancelTranslation
        case .translationTarget: AppUIStrings.agentToolTranslationTarget
        case .exportTranslation: AppUIStrings.agentToolExportTranslation
        case .fontSize: AppUIStrings.agentToolFontSize
        case .toggleBold: AppUIStrings.agentToolToggleBold
        case .restoreStyle: AppUIStrings.agentToolRestoreStyle
        case .avatarImport: AppUIStrings.agentToolAvatarImport
        case .mediaCopy: AppUIStrings.agentToolMediaCopy
        case .reviewImport: AppUIStrings.agentToolReviewImport
        case .reviewCaptions: AppUIStrings.agentToolReviewCaptions
        case .helpTour: AppUIStrings.agentToolHelpTour
        case .exportVideo: AppUIStrings.agentToolExportVideo
        case .exportMov: AppUIStrings.agentToolExportMov
        case .exportCut: AppUIStrings.agentToolExportCut
        case .exportSrt: AppUIStrings.agentToolExportSrt
        case .exportVtt: AppUIStrings.agentToolExportVtt
        case .exportText: AppUIStrings.agentToolExportText
        case .exportMarkdown: AppUIStrings.agentToolExportMarkdown
        case .exportQcCsv: AppUIStrings.agentToolExportQcCsv
        case .exportQcText: AppUIStrings.agentToolExportQcText
        case .saveProject: AppUIStrings.agentToolSaveProject
        case .openFiles: AppUIStrings.agentToolOpenFiles
        case .openVideo: AppUIStrings.agentToolOpenVideo
        case .openProject: AppUIStrings.agentToolOpenProject
        case .exportProject: AppUIStrings.agentToolExportProject
        case .fcpxmlIpad: AppUIStrings.agentToolFcpxmlIpad
        case .fcpxmlMac: AppUIStrings.agentToolFcpxmlMac
        case .fcpxmlNoVideo: AppUIStrings.agentToolFcpxmlNoVideo
        case .exportLuma: AppUIStrings.agentToolExportLuma
        case .voiceInput: AppUIStrings.agentToolVoiceInput
        case .pencilMode: AppUIStrings.agentToolPencilMode
        case .tabTiming: AppUIStrings.agentToolTabTiming
        case .eraseTarget: AppUIStrings.agentToolEraseTarget
        case .sliceTarget: AppUIStrings.agentToolSliceTarget
        case .canvasRatio: AppUIStrings.agentToolCanvasRatio
        case .canvasResolution: AppUIStrings.agentToolCanvasResolution
        case .canvasAll: AppUIStrings.agentToolCanvasAll
        case .canvasRestore: AppUIStrings.agentToolCanvasRestore
        case .decorText: AppUIStrings.agentToolDecorText
        case .decorBubble: AppUIStrings.agentToolDecorBubble
        case .decorShape: AppUIStrings.agentToolDecorShape
        case .decorMove: AppUIStrings.agentToolDecorMove
        case .decorScale: AppUIStrings.agentToolDecorScale
        case .decorRotate: AppUIStrings.agentToolDecorRotate
        case .decorDuplicate: AppUIStrings.agentToolDecorDuplicate
        case .decorDelete: AppUIStrings.agentToolDecorDelete
        case .decorCaption: AppUIStrings.agentToolDecorCaption
        case .handwriting: AppUIStrings.agentToolHandwriting
        case .handwritingSpeed: AppUIStrings.agentToolHandwritingSpeed
        case .subtitleTyping: AppUIStrings.agentToolSubtitleTyping
        case .checkSubtitles: AppUIStrings.agentToolCheckSubtitles
        }
    }
}
