import Foundation

enum TimelineTrackHostInputRouting {
    @MainActor
    static func bind(
        renderClock: TimelineRenderClock,
        to view: TimelineTrackHostUIView
    ) {
        renderClock.setConsumer(owner: view) { [weak view] snapshot, frameInput in
            view?.applyFrame(snapshot: snapshot, frameInput: frameInput)
        }
        renderClock.requestSettlingTick()
        view.onDismantle = { [renderClock, weak view] in
            guard let view else { return }
            renderClock.removeConsumer(owner: view)
        }
    }

    @MainActor
    static func unbind(_ view: TimelineTrackHostUIView) {
        view.onDismantle?()
    }
}
