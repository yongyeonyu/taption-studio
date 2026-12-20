import BOKKIBYOA
import Foundation

// The host harness supplies only the snapshot fields used by the offer filter.
struct AgentClipPreview {
    let clip: String?
    let fps: Double
    let issue: String?
}

@main
enum SelectedClipContractTest {
    @MainActor static func main() {
        let missing = AgentClipPreview(clip: nil, fps: 30, issue: "no_selection")
        let unsupported = AgentClipPreview(clip: "synthetic", fps: 30, issue: "unsupported_clip")
        let short = AgentClipPreview(clip: "synthetic", fps: 30, issue: "too_short")
        precondition(!missing.canShowSelectedVideo && !unsupported.canShowSelectedVideo)
        precondition(short.canShowSelectedVideo)
        var offers = EditorHubOffers()
        func publish(_ canPreview: Bool) {
            offers.replace(tools: ["help_tour", "preview_selected_clip"], page: 0, revision: 1,
                           canTrim: false, inputTool: "", value: "", canPreview: canPreview)
        }
        publish(false)
        precondition(offers.items.map(\.proposal.tool) == ["help_tour"])
        publish(true)
        let preview = offers.items.first { $0.proposal.tool == "preview_selected_clip" }!.proposal
        precondition(offers.consume(preview) != nil && offers.consume(preview) == nil)
        publish(false)
        precondition(offers.matching(preview) == nil)
        print("Selected clip eligibility, single consumption and stale offer rejection passed")
    }
}
