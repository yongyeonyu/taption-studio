import Foundation
import Testing
@testable import Taption

@MainActor
struct SpeakerDiarizationPreferencesTests {
    @Test func autoApplyDefaultsFalseAndRoundTrips() {
        let defaults = UserDefaults.standard
        let originalAuto = defaults.object(forKey: SpeakerDiarizationPreferences.autoApplyKey)
        defer {
            if let originalAuto {
                defaults.set(originalAuto, forKey: SpeakerDiarizationPreferences.autoApplyKey)
            } else {
                defaults.removeObject(forKey: SpeakerDiarizationPreferences.autoApplyKey)
            }
        }

        defaults.removeObject(forKey: SpeakerDiarizationPreferences.autoApplyKey)
        #expect(SpeakerDiarizationPreferences.autoApplyAfterRecognition == false)

        SpeakerDiarizationPreferences.autoApplyAfterRecognition = true
        #expect(SpeakerDiarizationPreferences.autoApplyAfterRecognition == true)
    }

    @Test func selectedModelDefaultsToFluidAudioAndRoundTrips() {
        let defaults = UserDefaults.standard
        let originalModel = defaults.object(forKey: SpeakerDiarizationPreferences.selectedModelKey)
        defer {
            if let originalModel {
                defaults.set(originalModel, forKey: SpeakerDiarizationPreferences.selectedModelKey)
            } else {
                defaults.removeObject(forKey: SpeakerDiarizationPreferences.selectedModelKey)
            }
        }

        defaults.removeObject(forKey: SpeakerDiarizationPreferences.selectedModelKey)
        #expect(SpeakerDiarizationPreferences.selectedModelID == .fluidAudioCommunity1)

        SpeakerDiarizationPreferences.selectedModelID = .fluidAudioCommunity1
        #expect(SpeakerDiarizationPreferences.selectedModelID == .fluidAudioCommunity1)
    }
}
