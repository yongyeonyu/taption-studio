import Foundation

// Several cache tests need a `store` call to sit still in the middle of its
// staging copy so the test can exercise `clear()` or a concurrent lookup while
// the write is still open. They park it by blocking inside the `stagingCopy`
// hook, which means whatever thread runs the store is held for as long as the
// test decides.
//
// That thread must not come from a shared pool.
//
// `DispatchQueue.global()` is non-overcommit: it hands out a bounded number of
// worker threads and will not spawn replacements for ones that are blocked. When
// Swift Testing runs suites in parallel, enough workers stay parked that later
// work items never start at all and the tests fail with
// `copyStarted.wait(...) -> .timedOut` after burning their whole timeout, even
// though nothing is broken. Running the same two suites with
// `-parallel-testing-enabled NO` turns 8 failures into 40 passes in about a
// second, which is the signature of starvation rather than of a product bug.
//
// `Task.detached` has the same problem on the Swift concurrency side: a parked
// detached task occupies one of the `nproc` cooperative threads until it is
// released.
//
// A dedicated `Thread` is drawn from neither pool, so a parked store cannot
// starve any other work item.

private final class ParkedThreadRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var threads: [Thread] = []

    func add(_ thread: Thread) {
        lock.withLock { threads.append(thread) }
    }

    func remove(_ thread: Thread) {
        lock.withLock { threads.removeAll { $0 === thread } }
    }
}

private let parkedThreadRegistry = ParkedThreadRegistry()

/// Runs `body` on a thread created just for it and released when it returns.
///
/// Use this instead of `DispatchQueue.global().async` or `Task.detached` for
/// work that is expected to block until another part of the test releases it.
func runOnParkedThread(_ body: @escaping @Sendable () -> Void) {
    let thread = Thread {
        defer { parkedThreadRegistry.remove(Thread.current) }
        autoreleasepool { body() }
    }
    thread.name = "taption-test-parked-store"
    thread.stackSize = 1 << 20
    parkedThreadRegistry.add(thread)
    thread.start()
}
