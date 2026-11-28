import UIKit

/// REVFIX1128 #19: the background-task assertion that keeps the app running
/// while the save made on leaving the foreground finishes.
///
/// It begins synchronously inside the scene-phase handler, has an expiration
/// handler, and ends exactly once: when the save chain is idle or when iOS
/// expires it, whichever comes first.
@MainActor
final class BackgroundAutosaveAssertion {
    typealias Begin = @MainActor (_ name: String, _ expiration: @escaping @MainActor () -> Void) -> UIBackgroundTaskIdentifier
    typealias End = @MainActor (UIBackgroundTaskIdentifier) -> Void

    #if DEBUG
    /// Test seam: replaces the UIApplication calls.
    static var testBegin: Begin?
    static var testEnd: End?
    #endif

    private var identifier: UIBackgroundTaskIdentifier = .invalid
    private let end: End

    private init(end: @escaping End) {
        self.end = end
    }

    static func begin(name: String) -> BackgroundAutosaveAssertion {
        var begin: Begin = { name, expiration in
            UIApplication.shared.beginBackgroundTask(withName: name) {
                MainActor.assumeIsolated { expiration() }
            }
        }
        var end: End = { UIApplication.shared.endBackgroundTask($0) }
        #if DEBUG
        if let testBegin { begin = testBegin }
        if let testEnd { end = testEnd }
        #endif
        let assertion = BackgroundAutosaveAssertion(end: end)
        assertion.identifier = begin(name) { [weak assertion] in
            assertion?.finish()
        }
        return assertion
    }

    var isActive: Bool { identifier != .invalid }

    func finish() {
        guard identifier != .invalid else { return }
        let ending = identifier
        identifier = .invalid
        end(ending)
    }
}

/// REVFIX1128 #19: lets a caller wait until no instant durable autosave is in
/// flight, including the re-run of a coalesced request.
@MainActor
final class InstantAutosaveIdleSignal {
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait(whileInFlight isInFlight: Bool) async {
        guard isInFlight else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func signalIdle() {
        let resumed = waiters
        waiters.removeAll()
        for waiter in resumed { waiter.resume() }
    }
}
