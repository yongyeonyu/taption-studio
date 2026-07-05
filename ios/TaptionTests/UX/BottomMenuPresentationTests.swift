import Testing
@testable import Taption

struct BottomMenuPresentationTests {
    @Test func selectedEnabledMenuUsesFluorescentPink() {
        #expect(BottomMenuItemPresentation.selectedTextHex == "#FF0AA8")
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: true,
                isSelected: true
            ) == BottomMenuItemPresentation.selectedTextHex
        )
    }

    @Test func pressedEnabledMenuUsesSameSelectedFeedback() {
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: true,
                isSelected: false,
                isPressed: true
            ) == BottomMenuItemPresentation.selectedTextHex
        )
    }

    @Test func disabledMenuStaysDimInsteadOfSelected() {
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: false,
                isSelected: true
            ) == BottomMenuItemPresentation.normalTextHex
        )
        #expect(BottomMenuItemPresentation.foregroundOpacity(isEnabled: false) == 0.30)
    }

    @Test func bottomMenuTextIsLoweredSlightly() {
        #expect(BottomMenuItemPresentation.loweredTextOffsetY == 2)
    }

    @Test func vadMenuFollowsAutoCaption() throws {
        let allItems = BottomMenuItemID.allCases
        let sttIndex = try #require(allItems.firstIndex(of: .stt))
        let vadIndex = try #require(allItems.firstIndex(of: .vad))

        #expect(vadIndex == sttIndex + 1)
        #expect(BottomMenuItemID.vad.rawValue == "vad")
    }

    @Test func progressBarKeepsSmallRecognitionProgressVisible() {
        #expect(BottomMenuProgressPresentation.barHeight == 4)
        #expect(BottomMenuProgressPresentation.progressUsesLayoutNeutralOverlay)
        #expect(BottomMenuProgressPresentation.progressLayerZIndex > 0)
        #expect(BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: false))
        #expect(!BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: true))
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.12) == 0.22)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.62) == 0.62)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(1.7) == 1)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(.nan) == 0.22)
    }

    @Test func exitMenuUsesTextOnlyChromeInsteadOfDestructiveRole() {
        #expect(BottomMenuItemPresentation.exitChromePolicy == "textOnly")
        #expect(BottomMenuItemPresentation.exitButtonRole == nil)
    }

    @Test func installedMediumCanStartEvenWhenRuntimeDownloadIsBlocked() throws {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            installedModelIDs: [.mediumMultilingual],
            detailText: "Medium Multilingual ready"
        )
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)
        )

        #expect(!WhisperRecognitionMenuPresentation.canDownloadModel(.mediumMultilingual))
        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(state))
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: state,
                descriptor: descriptor
            ) == "Medium Multilingual · downloaded"
        )
        #expect(
            WhisperRecognitionMenuPresentation.modelTitle(
                for: descriptor,
                state: state
            ) == "Medium Multilingual · downloaded"
        )
    }

    @Test func uninstalledMediumStillShowsUnavailableUntilManifestProof() throws {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            detailText: "Whisper ready"
        )
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)
        )

        #expect(!WhisperRecognitionMenuPresentation.canStartRecognition(state))
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: state,
                descriptor: descriptor
            ) == "Medium Multilingual · unavailable"
        )
        #expect(
            WhisperRecognitionMenuPresentation.modelTitle(
                for: descriptor,
                state: state
            ) == "Medium Multilingual · unavailable"
        )
    }

    @Test func downloadableSmallCanStartFromCompactMenuBeforeInstall() throws {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            detailText: "Whisper ready"
        )
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .smallMultilingual)
        )

        #expect(WhisperRecognitionMenuPresentation.canDownloadModel(.smallMultilingual))
        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(state))
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: state,
                descriptor: descriptor
            ) == "Small Multilingual · not downloaded"
        )
        #expect(
            WhisperRecognitionMenuPresentation.modelTitle(
                for: descriptor,
                state: state
            ) == "Small Multilingual"
        )
    }
}
