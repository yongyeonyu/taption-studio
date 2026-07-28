import Foundation

/// Decides whether a waveform presentation write is a real change or a
/// provably identical restatement of what the leaf store already publishes.
///
/// Background (660 project-open drag investigation): the timeline waveform is a
/// retained GPU surface, but its configuration still reaches the scene through
/// one SwiftUI body pass of `WaveformPanelView`. Every `replace` therefore
/// rebuilds the whole timeline panel subtree — clip strip blocks, GPU scene
/// configuration, retained page and the accessibility sentinel — even when the
/// three published values did not move. Peaks arrays are large enough (162,268
/// floats on the owner's 28-minute project) that an element-wise `==` would
/// itself be the cost we are trying to avoid, so this policy proves identity
/// the only way that is O(1):
///
/// - `loadState` and the cache descriptor compare by value (small).
/// - Peak arrays compare by *storage identity*: two arrays that share one
///   copy-on-write buffer are byte-identical by construction.
///
/// Fail-closed by design. Anything not provably identical — different buffer,
/// different count, different level shape, any doubt at all — reports `false`
/// and the publish happens exactly as before. This can never hide a real
/// waveform change; it can only drop a restatement.
nonisolated enum WaveformPresentationRepublishPolicy {

    /// `true` only when the next state is provably the same presentation the
    /// store already holds.
    static func isProvablyIdentical(
        currentPeaks: [Float],
        currentCache: WaveformLowResolutionCache,
        currentLoadState: WaveformLoadState,
        nextPeaks: [Float],
        nextCache: WaveformLowResolutionCache,
        nextLoadState: WaveformLoadState
    ) -> Bool {
        guard currentLoadState == nextLoadState else { return false }
        guard currentCache.descriptor == nextCache.descriptor else { return false }
        guard currentCache.levels.count == nextCache.levels.count else { return false }
        for index in currentCache.levels.indices {
            let current = currentCache.levels[index]
            let next = nextCache.levels[index]
            guard current.decimation == next.decimation,
                  sharesStorage(current.peaks, next.peaks) else {
                return false
            }
        }
        return sharesStorage(currentPeaks, nextPeaks)
    }

    /// Storage-identity comparison for two peak arrays.
    ///
    /// Two live arrays can only report the same base address when they share
    /// one buffer, which means identical counts and identical elements. Empty
    /// arrays are identical by definition. Everything else is "unproven".
    static func sharesStorage(_ lhs: [Float], _ rhs: [Float]) -> Bool {
        if lhs.isEmpty || rhs.isEmpty {
            return lhs.isEmpty && rhs.isEmpty
        }
        guard lhs.count == rhs.count else { return false }
        return lhs.withUnsafeBufferPointer { lhsBuffer in
            rhs.withUnsafeBufferPointer { rhsBuffer in
                guard let lhsBase = lhsBuffer.baseAddress,
                      let rhsBase = rhsBuffer.baseAddress else {
                    return false
                }
                return lhsBase == rhsBase
            }
        }
    }
}

/// Publish accounting for the waveform presentation leaf store. Kept as a plain
/// value so a focused test can pin "one real change publishes once, a
/// restatement publishes zero times" without a SwiftUI host.
nonisolated struct WaveformPresentationPublishLedger: Equatable, Sendable {
    private(set) var publishCount = 0
    private(set) var suppressedRepublishCount = 0

    mutating func recordPublish() {
        publishCount &+= 1
    }

    mutating func recordSuppressedRepublish() {
        suppressedRepublishCount &+= 1
    }

    mutating func reset() {
        publishCount = 0
        suppressedRepublishCount = 0
    }
}
