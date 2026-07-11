import QuartzCore

/// Drives edge auto-scroll ticks off a single CADisplayLink while a
/// boundary/segment drag is active, mirroring `TimelineDragPreviewClock`'s
/// begin/end-scoped lifecycle. The tick closure is reconfigured by the
/// caller on every relevant layout change; the clock itself only owns the
/// display link and per-tick delta-time bookkeeping.
@MainActor
final class TimelineDragEdgeAutoScrollClock {
    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var onTick: ((TimeInterval) -> Void)?
    private let maximumTickInterval: TimeInterval = 0.25

    deinit {
        displayLink?.invalidate()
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
        guard displayLink == nil else { return }
        let link = CADisplayLink(
            target: TimelineDragEdgeAutoScrollClockTargetProxy(target: self),
            selector: #selector(TimelineDragEdgeAutoScrollClockTargetProxy.displayLinkDidTick(_:))
        )
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTimestamp = 0
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = 0
    }

    fileprivate func handleTick(_ timestamp: CFTimeInterval) {
        defer { lastTimestamp = timestamp }
        guard lastTimestamp > 0 else { return }
        let dt = timestamp - lastTimestamp
        guard dt.isFinite, dt > 0 else { return }
        onTick?(min(dt, maximumTickInterval))
    }
}

private final class TimelineDragEdgeAutoScrollClockTargetProxy: NSObject {
    weak var target: TimelineDragEdgeAutoScrollClock?

    init(target: TimelineDragEdgeAutoScrollClock) {
        self.target = target
    }

    @objc func displayLinkDidTick(_ link: CADisplayLink) {
        target?.handleTick(link.timestamp)
    }
}
