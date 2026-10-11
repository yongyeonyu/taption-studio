import Foundation
import XCTest
@testable import Taption

@MainActor final class ClipAnalysisSettingsStoreTests: XCTestCase {
    func testRepresentativeStepsVisitSpeedBalanceAndDetailInBothDirections() {
        let steps = [-10, -5, -1, 0, 1, 5, 6, 10]
        XCTAssertEqual(ClipAnalysisSettingsStore.selectablePrecisionSteps, steps)
        for (previous, next) in zip(steps, steps.dropFirst()) {
            XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: previous, increasing: true), next)
            XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: next, increasing: false), previous)
        }
        XCTAssertNil(ClipAnalysisSettingsStore.nextPrecisionStep(from: -10, increasing: false))
        XCTAssertNil(ClipAnalysisSettingsStore.nextPrecisionStep(from: 10, increasing: true))
    }

    func testLegacyIntermediateStepsArePreservedUntilExplicitSelection() {
        for value in -10...10 {
            XCTAssertEqual(ClipAnalysisSettingsStore.clampedPrecisionStep(value), value)
        }
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: -8, increasing: false), -10)
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: -8, increasing: true), -5)
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: 3, increasing: false), 1)
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: 3, increasing: true), 5)
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: 9, increasing: false), 6)
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: 9, increasing: true), 10)
    }

    func testLegacyPreferenceReadDoesNotQuantizeOrRewriteSavedValue() {
        let defaults = UserDefaults.standard
        let key = "taption.clipAnalysis.precisionStep"
        let original = defaults.object(forKey: key)
        defer {
            if let original { defaults.set(original, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        for value in [-9, -8, -4, 2, 3, 4, 7, 8, 9] {
            defaults.set(value, forKey: key)
            XCTAssertEqual(ClipAnalysisSettingsStore.loadPrecisionStep(), value)
            XCTAssertEqual(defaults.integer(forKey: key), value)
        }
    }

    func testOutOfRangeInputsClampWithoutWrappingOrAddingSteps() {
        XCTAssertEqual(ClipAnalysisSettingsStore.clampedPrecisionStep(Int.min), -10)
        XCTAssertEqual(ClipAnalysisSettingsStore.clampedPrecisionStep(Int.max), 10)
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: Int.min, increasing: true), -5)
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: Int.max, increasing: false), 6)
    }
}
