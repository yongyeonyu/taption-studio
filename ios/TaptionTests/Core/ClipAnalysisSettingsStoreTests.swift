import Foundation
import XCTest
@testable import Taption

@MainActor final class ClipAnalysisSettingsStoreTests: XCTestCase {
    func testSixProductStepsVisitFastToSensitiveInBothDirections() {
        let steps = [-1, 0, 1, 2, 3, 4]
        XCTAssertEqual(ClipAnalysisSettingsStore.selectablePrecisionSteps, steps)
        for (previous, next) in zip(steps, steps.dropFirst()) {
            XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: previous, increasing: true), next)
            XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: next, increasing: false), previous)
        }
        XCTAssertNil(ClipAnalysisSettingsStore.nextPrecisionStep(from: -1, increasing: false))
        XCTAssertNil(ClipAnalysisSettingsStore.nextPrecisionStep(from: 4, increasing: true))
    }

    /// CUT015E Pareto ladder: display -1...+4 run engine -8, -3, +5, +6, +8, +9.
    func testDisplayStepsMapToParetoEngineLevelsAndLegacyValuesSnapToTheirStep() {
        let raw = [-8, -3, 5, 6, 8, 9]
        for (display, level) in zip(-1...4, raw) {
            XCTAssertEqual(ClipAnalysisSettingsStore.rawPrecision(forDisplayStep: display), level)
            XCTAssertEqual(ClipAnalysisSettingsStore.displayStep(forRawPrecision: level), display)
            XCTAssertEqual(ClipAnalysisSettingsStore.productPrecisionStep(forRawPrecision: level), level)
        }
        for value in -10...10 {
            XCTAssertEqual(ClipAnalysisSettingsStore.clampedPrecisionStep(value), value)
            XCTAssertTrue(raw.contains(ClipAnalysisSettingsStore.productPrecisionStep(forRawPrecision: value)))
        }
        // The former default raw 0 runs -3, which matched every boundary
        // raw 0 found; +10 folds into the most sensitive retained step.
        XCTAssertEqual(ClipAnalysisSettingsStore.productPrecisionStep(forRawPrecision: 0), -3)
        XCTAssertEqual(ClipAnalysisSettingsStore.displayStep(forRawPrecision: 0), 0)
        XCTAssertEqual(ClipAnalysisSettingsStore.productPrecisionStep(forRawPrecision: -10), -8)
        XCTAssertEqual(ClipAnalysisSettingsStore.productPrecisionStep(forRawPrecision: 10), 9)
        XCTAssertEqual(ClipAnalysisSettingsStore.productPrecisionStep(forRawPrecision: 4), 5)
        XCTAssertEqual(ClipAnalysisSettingsStore.productPrecisionStep(forRawPrecision: 7), 6)
    }

    func testLegacyPreferenceReadDoesNotQuantizeOrRewriteSavedValue() throws {
        let suiteName = "ClipAnalysisSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "taption.clipAnalysis.precisionStep"
        let original = defaults.object(forKey: key)
        defer {
            if let original { defaults.set(original, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        for value in [-9, -8, -4, 2, 3, 4, 7, 8, 9] {
            defaults.set(value, forKey: key)
            XCTAssertEqual(ClipAnalysisSettingsStore.loadPrecisionStep(defaults: defaults), value)
            XCTAssertEqual(defaults.integer(forKey: key), value)
        }
    }

    func testOutOfRangeInputsClampWithoutWrappingOrAddingSteps() {
        XCTAssertEqual(ClipAnalysisSettingsStore.clampedPrecisionStep(Int.min), -10)
        XCTAssertEqual(ClipAnalysisSettingsStore.clampedPrecisionStep(Int.max), 10)
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: Int.min, increasing: true), 0)
        XCTAssertEqual(ClipAnalysisSettingsStore.nextPrecisionStep(from: Int.max, increasing: false), 3)
        XCTAssertEqual(ClipAnalysisSettingsStore.rawPrecision(forDisplayStep: Int.min), -8)
        XCTAssertEqual(ClipAnalysisSettingsStore.rawPrecision(forDisplayStep: Int.max), 9)
    }

    func testSilenceAutoDeleteRequiresSplitAndTurningSplitOffClearsDelete() throws {
        let suiteName = "ClipAnalysisSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let splitKey = "taption.clipAnalysis.silenceCutSplit"
        let deleteKey = "taption.clipAnalysis.silenceCutAutoDelete"
        let oldSplit = defaults.object(forKey: splitKey)
        let oldDelete = defaults.object(forKey: deleteKey)
        defer {
            if let oldSplit { defaults.set(oldSplit, forKey: splitKey) }
            else { defaults.removeObject(forKey: splitKey) }
            if let oldDelete { defaults.set(oldDelete, forKey: deleteKey) }
            else { defaults.removeObject(forKey: deleteKey) }
        }

        ClipAnalysisSettingsStore.saveSilenceCutSplitEnabled(false, defaults: defaults)
        XCTAssertFalse(ClipAnalysisSettingsStore.loadSilenceCutSplitEnabled(defaults: defaults))
        ClipAnalysisSettingsStore.saveSilenceCutAutoDeleteEnabled(true, defaults: defaults)
        XCTAssertTrue(ClipAnalysisSettingsStore.loadSilenceCutSplitEnabled(defaults: defaults))
        XCTAssertTrue(ClipAnalysisSettingsStore.loadSilenceCutAutoDeleteEnabled(defaults: defaults))
        ClipAnalysisSettingsStore.saveSilenceCutSplitEnabled(false, defaults: defaults)
        XCTAssertFalse(ClipAnalysisSettingsStore.loadSilenceCutAutoDeleteEnabled(defaults: defaults))
    }

    func testSilenceTimingDefaultsAndSavedValuesStayWithinSliderSteps() throws {
        let suiteName = "ClipAnalysisSettingsStoreTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let minimumKey = "taption.clipAnalysis.silenceCutMinimumSeconds"
        let marginKey = "taption.clipAnalysis.silenceCutSpeechGuardSeconds"
        let previousMinimum = defaults.object(forKey: minimumKey)
        let previousMargin = defaults.object(forKey: marginKey)
        defer {
            if let previousMinimum { defaults.set(previousMinimum, forKey: minimumKey) }
            else { defaults.removeObject(forKey: minimumKey) }
            if let previousMargin { defaults.set(previousMargin, forKey: marginKey) }
            else { defaults.removeObject(forKey: marginKey) }
        }
        defaults.removeObject(forKey: minimumKey)
        defaults.removeObject(forKey: marginKey)
        XCTAssertEqual(ClipAnalysisSettingsStore.loadSilenceCutMinimumSeconds(defaults: defaults), 0.5)
        XCTAssertEqual(ClipAnalysisSettingsStore.loadSilenceCutSpeechGuardSeconds(defaults: defaults), 0.2)
        ClipAnalysisSettingsStore.saveSilenceCutMinimumSeconds(2.84, defaults: defaults)
        ClipAnalysisSettingsStore.saveSilenceCutSpeechGuardSeconds(1.2, defaults: defaults)
        XCTAssertEqual(ClipAnalysisSettingsStore.loadSilenceCutMinimumSeconds(defaults: defaults), 2.8)
        XCTAssertEqual(ClipAnalysisSettingsStore.loadSilenceCutSpeechGuardSeconds(defaults: defaults), 1.0)
    }

    func testProjectSettingsKeepSilenceDependencyAndDecodeOlderDocuments() throws {
        let data = try JSONEncoder().encode(TaptionProjectUserSettingsAsset.default)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "silence_cut_split_enabled")
        object.removeValue(forKey: "silence_cut_auto_delete_enabled")
        object.removeValue(forKey: "silence_cut_minimum_seconds")
        object.removeValue(forKey: "silence_cut_speech_guard_seconds")
        let legacy = try JSONDecoder().decode(
            TaptionProjectUserSettingsAsset.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        XCTAssertFalse(legacy.silenceCutSplitEnabled)
        XCTAssertFalse(legacy.silenceCutAutoDeleteEnabled)
        XCTAssertEqual(legacy.silenceCutMinimumSeconds, 0.5)
        XCTAssertEqual(legacy.silenceCutSpeechGuardSeconds, 0.2)

        object["silence_cut_auto_delete_enabled"] = true
        let restored = try JSONDecoder().decode(
            TaptionProjectUserSettingsAsset.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        XCTAssertTrue(restored.silenceCutSplitEnabled)
        XCTAssertTrue(restored.silenceCutAutoDeleteEnabled)
        object["silence_cut_minimum_seconds"] = 2.2
        object["silence_cut_speech_guard_seconds"] = 0.6
        let configured = try JSONDecoder().decode(
            TaptionProjectUserSettingsAsset.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        XCTAssertEqual(configured.silenceCutMinimumSeconds, 2.2)
        XCTAssertEqual(configured.silenceCutSpeechGuardSeconds, 0.6)
    }
}
