import XCTest
@testable import Taption

/// Source-contract pin for the 660 attribution work.
///
/// `input_touch_trackpad_drag_summary` reported `main_thread_busy_max_ms=459.67`
/// with `main_thread_busy_unattributed_ms=440.63` — the worst main-run-loop pass
/// of the first project-open drag had no name at all. These pins keep the
/// waveform apply/publish/promote path and the project-open first-input window
/// wired to their probes, so a later refactor cannot silently return the device
/// log to `unattributed`.
final class WaveformApplyAttributionContractTests: XCTestCase {

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func sourceFile(_ relativePath: String) throws -> String {
        try String(
            contentsOf: iosRootURL.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    func testWaveformApplyPathCarriesNamedMainActorScopes() throws {
        let apply = try Self.sourceFile(
            "Taption/UI/Release/ContentViewModel+WaveformResultApplication.swift"
        )
        XCTAssertTrue(
            apply.contains("MainActorStallProbe.shared.beginScope(\"waveform_load_apply\")"),
            "The waveform apply must open a named main-actor scope"
        )
        XCTAssertTrue(
            apply.contains("MainActorStallProbe.shared.endScope(\"waveform_load_apply\")"),
            "The waveform apply scope must close on every exit path"
        )
        XCTAssertTrue(
            apply.contains("MainActorStallProbe.measure(\"waveform_presentation_publish\")"),
            "The SwiftUI publish must be attributable separately from state assembly"
        )
        XCTAssertTrue(
            apply.contains("MainActorStallProbe.measure(\"waveform_source_peak_promote\")"),
            "Producer-domain promotion must be attributable"
        )

        let speechRegion = try Self.sourceFile(
            "Taption/UI/Release/ContentViewModel+WaveformSpeechRegionResultApplication.swift"
        )
        XCTAssertTrue(
            speechRegion.contains(
                "MainActorStallProbe.shared.beginScope(\"waveform_speech_region_apply\")"
            ),
            "The adjacent speech-region apply writes a root @Published and must be named too"
        )

        let derived = try Self.sourceFile(
            "Taption/UI/Release/ContentViewModel+NLEWaveformSourcePeaks.swift"
        )
        XCTAssertTrue(
            derived.contains("MainActorStallProbe.measure(\"waveform_derived_assembly\")"),
            "The trim-time derived assembly must be attributable"
        )

        let recovery = try Self.sourceFile(
            "Taption/UI/Release/ContentViewModel+NLEWaveformFullSourceRecovery.swift"
        )
        XCTAssertTrue(
            recovery.contains(
                "MainActorStallProbe.measure(\n                    \"waveform_source_asset_restore_promote\"\n                )"
            )
                || recovery.contains("\"waveform_source_asset_restore_promote\""),
            "Project-open source-asset hydration must be attributable"
        )
    }

    func testProjectOpenFirstPanCallbackWindowStaysWired() throws {
        let timing = try Self.sourceFile(
            "Taption/UI/Release/ContentViewModel+ProjectOpenTiming.swift"
        )
        XCTAssertTrue(
            timing.contains("ProjectOpenFirstInputLatencyProbe.shared.markProjectOpenComplete()"),
            "project_open_complete must arm the first-input window"
        )

        let surface = try Self.sourceFile(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        XCTAssertTrue(
            surface.contains("ProjectOpenFirstInputLatencyProbe.shared.recordTouchDown("),
            "Touch-down must record into the first-input window"
        )
        XCTAssertTrue(
            surface.contains("ProjectOpenFirstInputLatencyProbe.shared.recordFirstPanCallback()"),
            "The first pan callback must close the first-input window"
        )
        XCTAssertTrue(
            surface.contains("ProjectOpenFirstInputLatencyProbe.shared.summaryFields()"),
            "input_touch_trackpad_drag_summary must carry the first-input window fields"
        )
    }

    /// The whole point of the leaf store is that a large peak snapshot cannot
    /// invalidate the editor root. Keep `waveformPeaks`/`waveformCache`/
    /// `waveformLoadState` proxying into the leaf store instead of becoming
    /// root `@Published` properties again.
    func testWaveformPresentationStaysOffTheEditorRoot() throws {
        let model = try Self.sourceFile("Taption/UI/Release/ContentViewModel.swift")
        let support = try Self.sourceFile(
            "Taption/UI/Release/ContentViewModelSupport.swift"
        )
        XCTAssertFalse(
            model.contains("@Published var waveformPeaks"),
            "waveformPeaks must never become a root @Published property"
        )
        XCTAssertFalse(
            model.contains("@Published var waveformCache"),
            "waveformCache must never become a root @Published property"
        )
        XCTAssertFalse(
            model.contains("@Published var waveformLoadState"),
            "waveformLoadState must never become a root @Published property"
        )
        XCTAssertTrue(
            support.contains("WaveformPresentationRepublishPolicy.isProvablyIdentical("),
            "The leaf store must keep the fail-closed republish guard"
        )
    }
}
