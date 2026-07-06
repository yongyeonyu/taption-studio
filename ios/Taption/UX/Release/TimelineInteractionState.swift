import Combine
import SwiftUI

/// Slice-6 NLE interaction-state owner.
///
/// The editor root used to own `TimelineZoomState`/`TimelineViewportState`
/// as value-type `@State`, so every pan/pinch gesture tick invalidated the
/// entire editor body. Following the NLE owner-separation direction in
/// `docs/nle_engine/optimize.md` (media session / playback clock / render
/// surface / touch preview / document commit / text focus / diagnostics as
/// separate owners), this reference-type store owns the timeline
/// interaction-preview state: gesture ticks publish through the store and
/// re-evaluate only the timeline surfaces that observe it (via
/// `TimelineInteractionReader`), while the editor root reads fresh values
/// non-reactively at event time.
@MainActor
final class TimelineInteractionStateStore: ObservableObject {
    @Published var zoomState = TimelineZoomState()
    @Published var viewportState = TimelineViewportState()

    private var pendingZoomScalePropagation: Task<Void, Never>?

    /// Binding facade so protected consumers (`TimelineViewportCanvas`,
    /// timeline contexts) keep their `Binding<...>` signatures unchanged.
    var zoomStateBinding: Binding<TimelineZoomState> {
        Binding(
            get: { self.zoomState },
            set: { self.zoomState = $0 }
        )
    }

    var viewportStateBinding: Binding<TimelineViewportState> {
        Binding(
            get: { self.viewportState },
            set: { self.viewportState = $0 }
        )
    }

    func zoomToScale(_ scale: Double) {
        zoomState.zoomToScale(scale)
    }

    /// Preformed distinct publisher so `onReceive` call sites stay trivially
    /// type-checkable inside large SwiftUI bodies.
    var zoomStateDistinctPublisher: AnyPublisher<TimelineZoomState, Never> {
        $zoomState.removeDuplicates().eraseToAnyPublisher()
    }

    /// Debounced zoom publish into the observable view model (moved here from
    /// editor-root `@State` so scheduling ticks never invalidate the root).
    /// The view-model copy only feeds persistence/autosave, so it coalesces
    /// to one publish 200ms after the gesture settles.
    func scheduleZoomScalePropagation(
        scale: Double,
        publishedScale: Double,
        onSettled: @escaping @MainActor (Double) -> Void
    ) {
        guard publishedScale != scale else { return }
        pendingZoomScalePropagation?.cancel()
        pendingZoomScalePropagation = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            onSettled(scale)
        }
    }

    /// Flushes any pending debounced publish immediately (e.g. when the
    /// editor closes) so the final pinch scale is never lost to autosave.
    func flushZoomScalePropagation(
        publishedScale: Double,
        onSettled: @MainActor (Double) -> Void
    ) {
        guard pendingZoomScalePropagation != nil else { return }
        pendingZoomScalePropagation.map { $0.cancel() }
        pendingZoomScalePropagation = nil
        if publishedScale != zoomState.scale {
            onSettled(zoomState.scale)
        }
    }
}

/// Invalidation fence for timeline interaction surfaces: only this reader's
/// content re-evaluates when the interaction store publishes, keeping
/// per-gesture-tick invalidation out of the editor root body.
struct TimelineInteractionReader<Content: View>: View {
    @ObservedObject var store: TimelineInteractionStateStore
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
    }
}
