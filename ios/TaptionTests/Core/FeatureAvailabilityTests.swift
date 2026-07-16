import Foundation
import Testing
@testable import Taption

struct FeatureAvailabilityTests {
    @Test func publicReleaseGatesEveryNewLargeFeatureOff() {
        // Owner-confirmed D2 (2026-07-16): the first public release exposes no
        // gated feature — Subtitle Learning is UI-hidden, Batch Studio / TTS are
        // pre-declared off.
        #expect(!FeatureAvailability.isEnabled(.subtitleLearning, on: .publicRelease))
        #expect(!FeatureAvailability.isEnabled(.batchStudio, on: .publicRelease))
        #expect(!FeatureAvailability.isEnabled(.textToSpeech, on: .publicRelease))
        #expect(FeatureAvailability.enabledFeatures(on: .publicRelease).isEmpty)
    }

    @Test func internalPreviewExposesEveryGatedFeatureIncludingSubtitleLearning() {
        for feature in FeatureAvailability.Feature.allCases {
            #expect(FeatureAvailability.isEnabled(feature, on: .internalPreview))
        }
        // Subtitle Learning stays available to QA even while hidden publicly.
        #expect(FeatureAvailability.isEnabled(.subtitleLearning, on: .internalPreview))
    }

    @Test func resolvedChannelMapsInternalBuildToInternalPreview() {
        #expect(FeatureAvailability.resolvedChannel(isInternalBuild: true) == .internalPreview)
        #expect(FeatureAvailability.resolvedChannel(isInternalBuild: false) == .publicRelease)
    }

    @Test func publicReleaseSetIsSubsetOfInternalPreviewSet() {
        let publicSet = FeatureAvailability.enabledFeatures(on: .publicRelease)
        let internalSet = FeatureAvailability.enabledFeatures(on: .internalPreview)
        #expect(publicSet.isSubset(of: internalSet))
        #expect(internalSet.count == FeatureAvailability.Feature.allCases.count)
    }

    @Test func gatedFeatureRawValuesArePinnedForPersistence() {
        // Raw values double as stable telemetry / persistence keys — pin them
        // so a rename can't silently break stored flags.
        #expect(FeatureAvailability.Feature.subtitleLearning.rawValue == "subtitleLearning")
        #expect(FeatureAvailability.Feature.batchStudio.rawValue == "batchStudio")
        #expect(FeatureAvailability.Feature.textToSpeech.rawValue == "textToSpeech")
    }
}
