import Testing
@testable import Taption

struct ContinuedAnalysisTaskCoordinatorTests {
    @Test func componentTitlesUseRequestedProductNames() {
        #expect(ContinuedAnalysisComponent.vad.displayTitle == "VAD")
        #expect(ContinuedAnalysisComponent.videoCutAnalysis.displayTitle == "Clip Analysis")
        #expect(ContinuedAnalysisComponent.autoCaption.displayTitle == "Auto Caption")
    }

    @Test func activeComponentTitlesJoinInStablePlusOrder() {
        let cases: [(Set<ContinuedAnalysisComponent>, String)] = [
            ([.vad], "VAD"),
            ([.videoCutAnalysis], "Clip Analysis"),
            ([.autoCaption], "Auto Caption"),
            ([.vad, .videoCutAnalysis], "VAD + Clip Analysis"),
            ([.vad, .autoCaption], "VAD + Auto Caption"),
            ([.videoCutAnalysis, .autoCaption], "Clip Analysis + Auto Caption"),
            ([.vad, .videoCutAnalysis, .autoCaption], "VAD + Clip Analysis + Auto Caption")
        ]

        for (components, expected) in cases {
            #expect(ContinuedAnalysisComponent.joinedDisplayTitle(for: components) == expected)
        }
    }

    @Test func expirationPreservesForegroundWorkAndCancelsOnlyInBackground() {
        #expect(
            ContinuedAnalysisExpirationDisposition.resolve(applicationIsBackgrounded: false)
                == .preserveForegroundRuntime
        )
        #expect(
            ContinuedAnalysisExpirationDisposition.resolve(applicationIsBackgrounded: true)
                == .cancelBackgroundRuntime
        )
    }
}
