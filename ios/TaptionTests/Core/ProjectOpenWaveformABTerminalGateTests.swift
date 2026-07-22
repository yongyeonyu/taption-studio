import XCTest
@testable import Taption

/// Reproduction of the warm-run terminal-ordering contract (PR19 rev15).
///
/// The observed warm project-open reaches two earlier UI milestones long before the
/// real production waveform terminal:
///   * cached preview      ~2s  — a resident/disk-cache preview; nothing production,
///   * waveform-visible    ~22s — the UI milestone (waveformLoadState == .loaded);
///                                this is the completion CANDIDATE rev14 wrongly
///                                completed at,
///   * production terminal ~36s — the real `waveform_loaded` terminal PLUS its paired
///                                decode-boundary counts for THIS media-load
///                                generation.
///
/// `ProjectOpenWaveformABTerminalGate.productionTerminalReached` is the plan's
/// completion predicate. These tests prove the plan waits for the ~36s production
/// terminal — never completing at the ~2s preview or the ~22s visible candidate —
/// and fails closed if the bounded wait expires first or the terminal belongs to a
/// different generation.
final class ProjectOpenWaveformABTerminalGateTests: XCTestCase {

    /// Virtual milestone timeline mirroring the observed warm run.
    private struct Timeline {
        let generation: Int
        let cachedPreviewMs: Double = 2_000
        let waveformVisibleMs: Double = 22_000
        let productionTerminalMs: Double = 36_000

        /// Mirror state as a pure function of virtual elapsed time: the production
        /// terminal and its decode counts appear together only at ~36s.
        func terminalGenerations(atMs ms: Double) -> [Int] {
            ms >= productionTerminalMs ? [generation] : []
        }
        func decodeCountsGeneration(atMs ms: Double) -> Int? {
            ms >= productionTerminalMs ? generation : nil
        }
        func decodeCountsPresent(atMs ms: Double) -> Bool {
            ms >= productionTerminalMs
        }
        func reached(atMs ms: Double) -> Bool {
            ProjectOpenWaveformABTerminalGate.productionTerminalReached(
                requiredGeneration: generation,
                terminalGenerations: terminalGenerations(atMs: ms),
                decodeCountsGeneration: decodeCountsGeneration(atMs: ms),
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
            terminalGenerations: [],
            decodeCountsGeneration: 5,
            decodeCountsPresent: true
        ))
    }

    func testTerminalPresentButDecodeCountsMissingIsNotReached() {
        XCTAssertFalse(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 5,
            terminalGenerations: [5],
            decodeCountsGeneration: nil,
            decodeCountsPresent: false
        ))
    }

    func testStaleOtherGenerationTerminalDoesNotSatisfyCurrentGeneration() {
        // A terminal + decode counts from a PRIOR load generation must not satisfy
        // the current generation's gate.
        XCTAssertFalse(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 9,
            terminalGenerations: [8],
            decodeCountsGeneration: 8,
            decodeCountsPresent: true
        ))
        // Only when THIS generation's terminal + counts land does it pass.
        XCTAssertTrue(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 9,
            terminalGenerations: [8, 9],
            decodeCountsGeneration: 9,
            decodeCountsPresent: true
        ))
    }

    func testDecodeCountsGenerationMismatchIsNotReached() {
        // Terminal for the current gen present, but decode counts still stamped to
        // the prior generation (not yet updated) — not reached.
        XCTAssertFalse(ProjectOpenWaveformABTerminalGate.productionTerminalReached(
            requiredGeneration: 9,
            terminalGenerations: [9],
            decodeCountsGeneration: 8,
            decodeCountsPresent: true
        ))
    }
}
