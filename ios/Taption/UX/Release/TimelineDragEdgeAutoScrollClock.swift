import QuartzCore

/// Drives edge auto-scroll ticks off the scene-shared display refresh while a
/// boundary/segment drag is active, mirroring `TimelineDragPreviewClock`'s
/// begin/end-scoped lifecycle. The tick closure is reconfigured by the
/// caller on every relevant layout change; the clock owns only a scene-shared
/// refresh lease and per-tick delta-time bookkeeping.
@MainActor
final class TimelineDragEdgeAutoScrollClock: SceneDisplayRefreshClient {
    private var refreshCoordinator: SceneDisplayRefreshCoordinator?
    private var hasRefreshLease = false
    private var lastTimestamp: CFTimeInterval = 0
    private var onTick: ((TimeInterval) -> Void)?
    private let maximumTickInterval: TimeInterval = 0.25

    init(refreshCoordinator: SceneDisplayRefreshCoordinator? = nil) {
        self.refreshCoordinator = refreshCoordinator
    }

    func configure(onTick: @escaping (TimeInterval) -> Void) {
        self.onTick = onTick
    }

    func start(immediateTickInterval: TimeInterval? = nil) {
        if let immediateTickInterval,
           immediateTickInterval.isFinite,
           immediateTickInterval > 0 {
            onTick?(min(immediateTickInterval, maximumTickInterval))
        }
        guard !hasRefreshLease else { return }
        let coordinator = refreshCoordinator
            ?? SceneDisplayRefreshCoordinatorRegistry.shared.coordinator(
                for: .current
            )
        refreshCoordinator = coordinator
        coordinator.acquireContinuousLease(
            reason: .timelineDragEdgeAutoScroll,
            client: self
        )
        hasRefreshLease = true
        lastTimestamp = 0
    }

    func stop() {
        if hasRefreshLease {
            refreshCoordinator?.releaseLease(self)
            hasRefreshLease = false
        }
        lastTimestamp = 0
    }

    func handleTick(_ timestamp: CFTimeInterval) {
        defer { lastTimestamp = timestamp }
        guard lastTimestamp > 0 else { return }
        let dt = timestamp - lastTimestamp
        guard dt.isFinite, dt > 0 else { return }
        onTick?(min(dt, maximumTickInterval))
    }

    func sceneDisplayRefreshDidTick(_ tick: SceneDisplayRefreshTick) {
        handleTick(tick.timestamp)
    }
}
