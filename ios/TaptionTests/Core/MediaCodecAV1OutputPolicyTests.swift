import Testing
@testable import Taption

struct MediaCodecAV1OutputPolicyTests {
    private let request = MediaCodecAV1OutputRequest(
        preset: .balanced,
        profile: .main10Bit420PQ,
        rateControl: .constantRateFactor(28),
        requestsAlpha: false
    )

    @Test func publicEncoderWinsWhenItsExactProfileAndMuxerAreAvailable() {
        let plan = MediaCodecAV1OutputPolicy.plan(
            request: request,
            availability: MediaCodecAV1OutputAvailability(
                publicVideoToolboxProfiles: [.main10Bit420PQ],
                approvedLibaomProfiles: [.main10Bit420PQ],
                supportsApprovedWebMMuxer: true
            )
        )

        #expect(plan.isSupported)
        #expect(plan.container == .webm)
        #expect(plan.request == request)
        #expect(plan.backend == .publicVideoToolbox)
        #expect(plan.failure == nil)
        #expect(plan.explicitAlternative == nil)
    }

    @Test func admittedLibaomIsUsedOnlyWhenPublicEncoderMissesTheProfile() {
        let plan = MediaCodecAV1OutputPolicy.plan(
            request: request,
            availability: MediaCodecAV1OutputAvailability(
                publicVideoToolboxProfiles: [.main8Bit420SDR],
                approvedLibaomProfiles: [.main10Bit420PQ],
                supportsApprovedWebMMuxer: true
            )
        )

        #expect(plan.isSupported)
        #expect(plan.backend == .approvedLibaom)
    }

    @Test func missingMuxerFailsClosedBeforeAnEncoderCanBeSelected() {
        let plan = MediaCodecAV1OutputPolicy.plan(
            request: request,
            availability: MediaCodecAV1OutputAvailability(
                publicVideoToolboxProfiles: [.main10Bit420PQ],
                approvedLibaomProfiles: [.main10Bit420PQ],
                supportsApprovedWebMMuxer: false
            )
        )

        #expect(!plan.isSupported)
        #expect(plan.backend == nil)
        #expect(plan.failure == .webMMuxerUnavailable)
        #expect(plan.explicitAlternative == .hevc)
    }

    @Test func unavailableAndUnsupportedProfilesRemainDistinct() {
        let unavailable = MediaCodecAV1OutputPolicy.plan(
            request: request,
            availability: MediaCodecAV1OutputAvailability(
                publicVideoToolboxProfiles: [],
                approvedLibaomProfiles: [],
                supportsApprovedWebMMuxer: true
            )
        )
        let unsupported = MediaCodecAV1OutputPolicy.plan(
            request: request,
            availability: MediaCodecAV1OutputAvailability(
                publicVideoToolboxProfiles: [.main8Bit420SDR],
                approvedLibaomProfiles: [],
                supportsApprovedWebMMuxer: true
            )
        )

        #expect(unavailable.failure == .encoderUnavailable)
        #expect(unsupported.failure == .profileUnsupported)
        #expect(unavailable.backend == nil)
        #expect(unsupported.backend == nil)
    }

    @Test func alphaNeverMasqueradesAsAV1Alpha() {
        let alphaRequest = MediaCodecAV1OutputRequest(
            preset: .highQuality,
            profile: .professional12Bit420,
            rateControl: .bitrate(bitsPerSecond: 40_000_000),
            requestsAlpha: true
        )
        let plan = MediaCodecAV1OutputPolicy.plan(
            request: alphaRequest,
            availability: MediaCodecAV1OutputAvailability(
                publicVideoToolboxProfiles: [.professional12Bit420],
                approvedLibaomProfiles: [.professional12Bit420],
                supportsApprovedWebMMuxer: true
            )
        )

        #expect(!plan.isSupported)
        #expect(plan.request == alphaRequest)
        #expect(plan.failure == .alphaUnsupported)
        #expect(plan.explicitAlternative == .hevcWithAlpha)
    }

    @Test func invalidBitrateAndCRFPublishNoBackend() {
        for rateControl in [
            MediaCodecAV1RateControl.bitrate(bitsPerSecond: 0),
            .constantRateFactor(-1),
            .constantRateFactor(64)
        ] {
            let invalidRequest = MediaCodecAV1OutputRequest(
                preset: .fast,
                profile: .main8Bit420SDR,
                rateControl: rateControl,
                requestsAlpha: false
            )
            let plan = MediaCodecAV1OutputPolicy.plan(
                request: invalidRequest,
                availability: MediaCodecAV1OutputAvailability(
                    publicVideoToolboxProfiles: [.main8Bit420SDR],
                    approvedLibaomProfiles: [.main8Bit420SDR],
                    supportsApprovedWebMMuxer: true
                )
            )

            #expect(plan.backend == nil)
            #expect(plan.failure == .invalidRateControl)
        }
    }

    @Test func everyPresetProfileAndRateControlSurvivesPlanning() {
        #expect(MediaCodecAV1OutputPreset.allCases.count == 3)
        #expect(MediaCodecAV1OutputProfile.allCases == [
            .main8Bit420SDR,
            .main10Bit420SDR,
            .main10Bit420HLG,
            .main10Bit420PQ,
            .professional12Bit420
        ])
        for preset in MediaCodecAV1OutputPreset.allCases {
            for profile in MediaCodecAV1OutputProfile.allCases {
                for rateControl in [
                    MediaCodecAV1RateControl.bitrate(bitsPerSecond: 8_000_000),
                    .constantRateFactor(28)
                ] {
                    let exactRequest = MediaCodecAV1OutputRequest(
                        preset: preset,
                        profile: profile,
                        rateControl: rateControl,
                        requestsAlpha: false
                    )
                    let plan = MediaCodecAV1OutputPolicy.plan(
                        request: exactRequest,
                        availability: MediaCodecAV1OutputAvailability(
                            publicVideoToolboxProfiles: Set(MediaCodecAV1OutputProfile.allCases),
                            approvedLibaomProfiles: [],
                            supportsApprovedWebMMuxer: true
                        )
                    )

                    #expect(plan.request == exactRequest)
                }
            }
        }
    }
}
