import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Owner ("UI들이 시작할 때 제대로 show되는지 체크"): one shared bounded event that
/// answers, for editor startup and for every mode transition, whether a surface
/// was actually on screen.
struct UISurfaceVisibilityCheckTests {
    private typealias Policy = UISurfaceVisibilityCheckPolicy

    @Test func phaseIsStartupBeforeTheFirstTransitionAndModeTransitionAfter() {
        #expect(Policy.phaseName(epoch: 0) == "startup")
        #expect(Policy.phaseName(epoch: 1) == "mode_transition")
        #expect(Policy.phaseName(epoch: 97) == "mode_transition")
    }

    @Test func visibilityRequiresMountedReadyContentInARealFrame() {
        #expect(
            Policy.visibleExpected(
                mounted: true,
                contentReady: true,
                frameWidth: 1_366,
                frameHeight: 44
            )
        )
        #expect(
            !Policy.visibleExpected(
                mounted: false,
                contentReady: true,
                frameWidth: 1_366,
                frameHeight: 44
            )
        )
        #expect(
            !Policy.visibleExpected(
                mounted: true,
                contentReady: false,
                frameWidth: 1_366,
                frameHeight: 44
            )
        )
        // A zero-height or NaN frame is the "mounted but invisible" case the
        // owner report is about, not a pass.
        #expect(
            !Policy.visibleExpected(
                mounted: true,
                contentReady: true,
                frameWidth: 1_366,
                frameHeight: 0
            )
        )
        #expect(
            !Policy.visibleExpected(
                mounted: true,
                contentReady: true,
                frameWidth: .nan,
                frameHeight: 44
            )
        )
    }

    @Test func fieldsCarryTheWholeContractInOneRow() {
        let fields = Policy.fields(
            surface: "timeline_ruler",
            epoch: 2,
            mounted: true,
            frameWidth: 13_660,
            frameHeight: 44,
            contentReady: true
        )
        #expect(fields["surface"] == .string("timeline_ruler"))
        #expect(fields["at"] == .string("mode_transition"))
        #expect(fields["mounted"] == .bool(true))
        #expect(fields["frame_w"] == .double(13_660))
        #expect(fields["frame_h"] == .double(44))
        #expect(fields["content_ready"] == .bool(true))
        #expect(fields["visible_expected"] == .bool(true))
        #expect(fields.count == 7)
    }

    /// One row per surface per transition, no matter how often a SwiftUI body
    /// re-evaluates. Without this a 120 Hz body would flood the log.
    @Test func eachSurfaceReportsExactlyOncePerEpoch() {
        let ledger = UISurfaceVisibilityCheckLedger()
        #expect(ledger.currentEpoch == 0)
        for _ in 0..<50 {
            ledger.record(
                surface: "timeline_ruler",
                mounted: true,
                frameWidth: 1_366,
                frameHeight: 44,
                contentReady: true
            )
        }
        #expect(ledger.loggedRecordCount == 1)

        ledger.record(
            surface: "timeline_waveform",
            mounted: true,
            frameWidth: 1_366,
            frameHeight: 120,
            contentReady: true
        )
        #expect(ledger.loggedRecordCount == 2)

        ledger.beginModeTransition()
        #expect(ledger.currentEpoch == 1)
        for _ in 0..<50 {
            ledger.record(
                surface: "timeline_ruler",
                mounted: true,
                frameWidth: 1_366,
                frameHeight: 44,
                contentReady: true
            )
        }
        #expect(ledger.loggedRecordCount == 3)
    }

    /// Review finding: `EditorCanvasView.onChange(of: editorMode.isEditing)`
    /// advanced the epoch a SECOND time for the same crossing that
    /// `EditorMode.publish` had already advanced, so one real normal↔editing
    /// transition produced two epochs — a surface that re-evaluated on both
    /// sides emitted two rows for one crossing, and `at` counted every crossing
    /// twice. `EditorMode.publish` is the single writer.
    @Test func exactlyOneWriterAdvancesTheTransitionEpoch() throws {
        let mode = try sourceText("Taption/UI/Release/Mode/EditorMode.swift")
        let canvas = try sourceText("Taption/UI/Release/EditorCanvasView.swift")

        #expect(
            mode.components(
                separatedBy: "UISurfaceVisibilityCheckLedger.shared.beginModeTransition()"
            ).count == 2,
            "EditorMode.publish must be the one writer"
        )
        #expect(
            !canvas.contains("beginModeTransition"),
            "the editor canvas must not advance the epoch a second time"
        )
        // The canvas still forwards the crossing to its own mode handler.
        #expect(canvas.contains("onEditingModeChanged(isEditing)"))
    }

    /// The single writer's shape: one crossing, one epoch, one row per surface.
    @Test func oneCrossingProducesExactlyOneRowPerSurface() {
        let ledger = UISurfaceVisibilityCheckLedger()
        let surfaces = ["timeline_ruler", "timeline_waveform", "timeline_clips"]

        func recordEverySurfaceRepeatedly() {
            for _ in 0..<12 {
                for surface in surfaces {
                    ledger.record(
                        surface: surface,
                        mounted: true,
                        frameWidth: 1_366,
                        frameHeight: 44,
                        contentReady: true
                    )
                }
            }
        }

        recordEverySurfaceRepeatedly()
        #expect(ledger.loggedRecordCount == surfaces.count)

        // One real crossing.
        ledger.beginModeTransition()
        recordEverySurfaceRepeatedly()
        #expect(ledger.currentEpoch == 1)
        #expect(ledger.loggedRecordCount == surfaces.count * 2)

        // A second real crossing, again through the single writer.
        ledger.beginModeTransition()
        recordEverySurfaceRepeatedly()
        #expect(ledger.currentEpoch == 2)
        #expect(ledger.loggedRecordCount == surfaces.count * 3)
    }

    @Test func recordsAreCappedPerSession() {
        let ledger = UISurfaceVisibilityCheckLedger()
        for index in 0..<(Policy.sessionRecordCap + 25) {
            ledger.beginModeTransition()
            ledger.record(
                surface: "timeline_ruler",
                mounted: true,
                frameWidth: 1_366,
                frameHeight: 44,
                contentReady: index.isMultiple(of: 2)
            )
        }
        #expect(ledger.loggedRecordCount == Policy.sessionRecordCap)
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
