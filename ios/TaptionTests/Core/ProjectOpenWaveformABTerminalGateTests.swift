import XCTest
@testable import Taption

/// Reproduction of the warm-run terminal-ordering + exact-request-identity contract
/// (PR19 rev16).
///
/// The observed warm project-open reaches two earlier UI milestones long before the
/// real production waveform terminal:
///   * cached preview      ~2s  — a resident/disk-cache preview; nothing production,
///   * waveform-visible    ~22s — the UI milestone (waveformLoadState == .loaded);
///                                this is the completion CANDIDATE rev14 wrongly
///                                completed at,
///   * production terminal ~36s — the real `waveform_loaded` terminal PLUS its paired
///                                decode-boundary counts for THIS media-load
///                                generation AND the SAME waveform request id.
///
/// `ProjectOpenWaveformABTerminalGate.productionTerminalReached` is the plan's
/// completion predicate. These tests prove the plan waits for the ~36s production
/// terminal — never completing at the ~2s preview or the ~22s visible candidate —
/// and fails closed if the bounded wait expires first, the terminal belongs to a
/// different generation, or the terminal and its decode counts describe DIFFERENT
/// requests within the same generation (rev16: correlation is by the exact
/// (generation, requestID) pair, never generation alone).
final class ProjectOpenWaveformABTerminalGateTests: XCTestCase {

    private static func identity(_ generation: Int, _ requestID: UUID)
        -> ProjectOpenWaveformABTerminalGate.TerminalIdentity {
        ProjectOpenWaveformABTerminalGate.TerminalIdentity(generation: generation, requestID: requestID)
    }

    /// Virtual milestone timeline mirroring the observed warm run.
    private struct Timeline {
        let generation: Int
        let requestID = UUID()
        let cachedPreviewMs: Double = 2_000
        let waveformVisibleMs: Double = 22_000
        let productionTerminalMs: Double = 36_000

        /// Mirror state as a pure function of virtual elapsed time: the production
        /// terminal and its decode counts appear together only at ~36s, sharing one
        /// exact (generation, requestID) pair.
        func terminals(atMs ms: Double) -> [ProjectOpenWaveformABTerminalGate.TerminalIdentity] {
            ms >= productionTerminalMs ? [identity(generation, requestID)] : []
        }
        func decodeCountsGeneration(atMs ms: Double) -> Int? {
            ms >= productionTerminalMs ? generation : nil
        }
        func decodeCountsRequestID(atMs ms: Double) -> UUID? {
            ms >= productionTerminalMs ? requestID : nil
        }
        func decodeCountsPresent(atMs ms: Double) -> Bool {
            ms >= productionTerminalMs
        }
        func reached(atMs ms: Double) -> Bool {
            ProjectOpenWaveformABTerminalGate.productionTerminalReached(
                requiredGeneration: generation,
                terminals: terminals(atMs: ms),
                decodeCountsGeneration: decodeCountsGeneration(atMs: ms),
                decodeCountsRequestID: decodeCountsRequestID(atMs: ms),
                decodeCountsPresent: decodeCountsPresent(atMs: ms)
            )
        }
    }

    /// Simulates the plan's bounded poll loop and returns the first virtual time the
    /// gate is satisfied, or nil if the deadline expires first (fail-closed).
    private func firstReachedMs(_ tl: Timeline, deadlineMs: Double, stepMs: Double = 150) -> Double? {
        var ms = 0.0
        while ms <= deadlineMs {
            if tl.reached(atMs: ms) { return ms }
            ms += stepMs
        }
        return nil
    }

    func testPlanWaitsForProductionTerminalNotCachedPreviewOrVisible() {
        let tl = Timeline(generation: 7)
        // At the cached preview (2s), the visible candidate (22s), and right up to
        // the instant before the terminal, the gate is NOT satisfied.
        for ms in [tl.cachedPreviewMs, tl.waveformVisibleMs, tl.productionTerminalMs - 1] {
            XCTAssertFalse(
                tl.reached(atMs: ms),
                "gate must not be satisfied at \(ms)ms (before the production terminal)"
            )
        }
        // Completion happens only at the production terminal (~36s), strictly after
        // the 22s visible candidate.
        let reached = firstReachedMs(tl, deadlineMs: 120_000)
        XCTAssertNotNil(reached, "gate must eventually be reached at the production terminal")
        XCTAssertGreaterThanOrEqual(reached ?? -1, tl.productionTerminalMs)
        XCTAssertGreaterThan(
            reached ?? -1, tl.waveformVisibleMs,
            "the plan must not complete at the ~22s waveform-visible candidate"
        )
    }

    func testFailClosedWhenDeadlineExpiresBeforeTerminal() {
        let tl = Timeline(generation: 3)
        // A bounded wait that expires before the ~36s production terminal must never
        // report reached — it fails closed.
        XCTAssertNil(firstReachedMs(tl, deadlineMs: 30_000))
    }

    func testDecodeCountsPresentButTerminalMissingIsNotReached() {
        // Decode counts landed for the generation but the waveform_loaded terminal
        // has not — not the production terminal.
        XCTAssertFalse(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 5,
            terminals: [],
            decodeCountsGeneration: 5,
            decodeCountsRequestID: UUID(),
            decodeCountsPresent: true
        ))
    }

    func testTerminalPresentButDecodeCountsMissingIsNotReached() {
        XCTAssertFalse(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 5,
            terminals: [Self.identity(5, UUID())],
            decodeCountsGeneration: nil,
            decodeCountsRequestID: nil,
            decodeCountsPresent: false
        ))
    }

    func testStaleOtherGenerationTerminalDoesNotSatisfyCurrentGeneration() {
        let prior = UUID()
        let current = UUID()
        // A terminal + decode counts from a PRIOR load generation must not satisfy
        // the current generation's gate.
        XCTAssertFalse(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 9,
            terminals: [Self.identity(8, prior)],
            decodeCountsGeneration: 8,
            decodeCountsRequestID: prior,
            decodeCountsPresent: true
        ))
        // Only when THIS generation's terminal + counts land (same request id) does
        // it pass.
        XCTAssertTrue(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 9,
            terminals: [Self.identity(8, prior), Self.identity(9, current)],
            decodeCountsGeneration: 9,
            decodeCountsRequestID: current,
            decodeCountsPresent: true
        ))
    }

    func testDecodeCountsGenerationMismatchIsNotReached() {
        let rid = UUID()
        // Terminal for the current gen present, but decode counts still stamped to
        // the prior generation (not yet updated) — not reached.
        XCTAssertFalse(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 9,
            terminals: [Self.identity(9, rid)],
            decodeCountsGeneration: 8,
            decodeCountsRequestID: rid,
            decodeCountsPresent: true
        ))
    }

    func testSameGenerationDifferentRequestIsNotReached() {
        // rev16: within one generation, an earlier terminal (request A) and later
        // decode counts (request B) must NOT be cross-assembled. Only the exact
        // (generation, requestID) pair satisfies the gate.
        let requestA = UUID()
        let requestB = UUID()
        XCTAssertFalse(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 4,
            terminals: [Self.identity(4, requestA)],
            decodeCountsGeneration: 4,
            decodeCountsRequestID: requestB,
            decodeCountsPresent: true
        ))
        // The correct pair (same request) passes.
        XCTAssertTrue(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 4,
            terminals: [Self.identity(4, requestA), Self.identity(4, requestB)],
            decodeCountsGeneration: 4,
            decodeCountsRequestID: requestB,
            decodeCountsPresent: true
        ))
    }

    func testDecodeCountsPresentButNoRequestIDIsNotReached() {
        // Decode counts flagged present for the generation but carrying no request id
        // cannot correlate to any terminal — fail closed.
        XCTAssertFalse(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 6,
            terminals: [Self.identity(6, UUID())],
            decodeCountsGeneration: 6,
            decodeCountsRequestID: nil,
            decodeCountsPresent: true
        ))
    }
}
