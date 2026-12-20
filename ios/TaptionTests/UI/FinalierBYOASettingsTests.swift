import BOKKIBYOA
import CoreGraphics
import Foundation
import Testing
@testable import Taption

@MainActor
struct FinalierBYOASettingsTests {
    @Test func settingsLinkAcceptsOnlyTheExactPresentationRoute() {
        #expect(FinalierBYOASettingsRoute.accepts(URL(string: "bokki-byoa-finalier://connect")!))
        for value in [
            "bokki-byoa-finalier://connect/",
            "bokki-byoa-finalier://connect?command=help_tour",
            "bokki-byoa-finalier://connect#token",
            "bokki-byoa-finalier://other",
            "https://connect"
        ] {
            #expect(!FinalierBYOASettingsRoute.accepts(URL(string: value)!))
        }
    }

    @Test func selectedClipPreviewOffersOnlyCurrentVideoAndSeeksAfterApproval() async throws {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        var offers = EditorHubOffers()
        func publish() {
            let clip = model.agentClipPreview()
            offers.replace(tools: EditorAgentActions.minimalHubTools, page: 0, revision: clip.revision,
                           canTrim: false, inputTool: "", value: "", canPreview: clip.canShowSelectedVideo)
        }
        publish()
        #expect(!offers.items.contains { $0.proposal.tool == EditorAgentActions.preview })
        appendNLEMetadataClip(to: model, sourceName: "Preview.mov", duration: 3, fps: 30,
                              resolution: CGSize(width: 1920, height: 1080))
        let clip = try #require(model.nleTimelineClips.first)
        #expect(model.focusNLEClip(clip.id))
        let snapshot = model.agentClipPreview()
        publish()
        let proposal = try #require(offers.items.first { $0.proposal.tool == EditorAgentActions.preview }?.proposal)
        let scope = AgentScope(owner: UUID(), product: UUID(), room: UUID(), agent: UUID())
        let flow = AgentWorkflow(owner: scope.owner)
        let expiry = Date().addingTimeInterval(120)
        let grant = try await flow.issue(by: scope.owner, scope: scope,
            permissions: [.read, .preview, .execute, .result], tools: [EditorAgentActions.preview],
            exchangeBy: expiry, expires: expiry)
        let session = try await flow.exchange(grant, scope: scope)
        _ = try await flow.submit(proposal, session: session, scope: scope)
        _ = try await flow.update(proposal, session: session, scope: scope, action: .previewReady)
        do {
            _ = try await flow.applyOnce(proposal, session: session, scope: scope) { $0.command }
            Issue.record("Unapproved preview was claimed")
        } catch AgentFailure.conflict {}
        _ = try await flow.update(proposal, session: session, scope: scope, action: .approve(scope.owner))
        _ = try await flow.applyOnce(proposal, session: session, scope: scope) { $0.command }
        #expect(model.agentClipPreview() == snapshot)
        model.jumpToFrame(snapshot.start)
        #expect(model.videoState.currentFrame == snapshot.start)
        #expect(model.nleTimelineClips.first?.timelineEndFrame == clip.timelineEndFrame)
    }

    @Test func selectedClipProposalRequiresApprovalAndCurrentSelection() async throws {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(to: model, sourceName: "Synthetic.mov", duration: 3, fps: 30,
                              resolution: CGSize(width: 1920, height: 1080))
        let clip = try #require(model.nleTimelineClips.first)
        #expect(model.focusNLEClip(clip.id))
        let preview = model.agentClipPreview()
        #expect(preview.issue == nil && preview.delta == 60)
        #expect(model.nleTimelineClips.first?.timelineEndFrame == clip.timelineEndFrame)

        let scope = AgentScope(owner: UUID(), product: UUID(), room: UUID(), agent: UUID())
        let flow = AgentWorkflow(owner: scope.owner)
        let expiry = Date().addingTimeInterval(120)
        let tool = EditorAgentActions.trim
        let grant = try await flow.issue(by: scope.owner, scope: scope,
            permissions: [.read, .preview, .execute, .result], tools: [tool],
            exchangeBy: expiry, expires: expiry)
        let session = try await flow.exchange(grant, scope: scope)
        let proposal = AgentProposal(conversation: scope.room, command: UUID(), target: UUID(),
                                     options: UUID(), revision: preview.revision, tool: tool)
        _ = try await flow.submit(proposal, session: session, scope: scope)
        _ = try await flow.update(proposal, session: session, scope: scope, action: .previewReady)
        do {
            _ = try await flow.applyOnce(proposal, session: session, scope: scope) { $0.command }
            Issue.record("Unapproved proposal was claimed")
        } catch AgentFailure.conflict {}
        #expect(model.nleTimelineClips.first?.timelineEndFrame == clip.timelineEndFrame)
        _ = try await flow.update(proposal, session: session, scope: scope, action: .approve(scope.owner))
        let command = try await flow.applyOnce(proposal, session: session, scope: scope) { $0.command }
        #expect(command == proposal.command)
        #expect(model.applyAgentClipPreview(preview))
        #expect(!model.applyAgentClipPreview(preview))
        #expect(model.nleTimelineClips.first?.timelineEndFrame == clip.timelineEndFrame - 60)
        let receipt = UUID()
        try await flow.confirmSaved(proposal, receipt: receipt, session: session, scope: scope) {
            $0 == proposal ? receipt : nil
        }
        let result = try await flow.update(proposal, session: session, scope: scope, action: .complete(receipt))
        #expect(result.phase == .completed)
    }
}
