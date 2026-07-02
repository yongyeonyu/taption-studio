import Testing
@testable import Taption

@MainActor
struct AppStoreProductPageCopyTests {
    @Test func submissionMetadataMatchesCurrentReleaseDecisions() async throws {
        #expect(AppStoreSubmissionMetadata.displayName == "taption editor")
        #expect(AppStoreSubmissionMetadata.displayName == AppStoreProductPageCopy.appName)
        #expect(AppStoreSubmissionMetadata.bundleIdentifier == "com.taption.app")
        #expect(AppStoreSubmissionMetadata.sku == "taption-ios-001")
        #expect(AppStoreSubmissionMetadata.publicReleaseDeviceFamily == "iPad")
        #expect(AppStoreSubmissionMetadata.publicReleaseOrientation == "Landscape and portrait integrated edit mode")
        #expect(AppStoreSubmissionMetadata.primaryCategory == "Photo & Video")
        #expect(AppStoreSubmissionMetadata.ageRating == "4+")
        #expect(AppStoreSubmissionMetadata.priceTier == "Paid upfront")
        #expect(AppStoreSubmissionMetadata.inAppPurchase == "None for first public release")
        #expect(AppStoreSubmissionMetadata.privacyLabel == "Data Not Collected")
        #expect(AppStoreSubmissionMetadata.marketingURL == "https://amenable-pizza-5d4.notion.site/Taption-Help-Manual-37b046cfee7f800abe35c8be94cb3181")
        #expect(AppStoreSubmissionMetadata.supportURL == "https://amenable-pizza-5d4.notion.site/Taption-Help-Manual-37b046cfee7f800abe35c8be94cb3181")
        #expect(AppStoreSubmissionMetadata.privacyPolicyURL == "https://amenable-pizza-5d4.notion.site/Privacy-Policy-37b046cfee7f8115bc65c4121bb11aaf")
    }

    @Test func productPageCopyStaysInsideMetadataBudgets() async throws {
        #expect(AppStoreProductPageCopy.appName.count <= AppStoreMetadataLimits.appName)
        #expect(AppStoreProductPageCopy.subtitle.count <= AppStoreMetadataLimits.subtitle)
        #expect(AppStoreProductPageCopy.promotionalText.count <= AppStoreMetadataLimits.promotionalText)
        #expect(AppStoreProductPageCopy.keywords.count <= AppStoreMetadataLimits.keywords)
        #expect(AppStoreProductPageCopy.description.count <= AppStoreMetadataLimits.description)
    }

    @Test func productPageCopyDescribesCurrentTouchFirstEditor() async throws {
        let description = AppStoreProductPageCopy.description

        #expect(description.contains("SRT"))
        #expect(description.contains("iPad"))
        #expect(description.contains("iPad landscape"))
        #expect(description.contains("portrait integrated edit mode"))
        #expect(!description.contains("iPhone"))
        #expect(description.contains("Apple Pencil"))
        #expect(description.contains("frame"))
        #expect(description.contains("Split a subtitle from the playhead"))
        #expect(description.contains("on-device Auto Caption"))
        #expect(description.contains("paid upfront app"))
        #expect(description.contains("does not show banner"))
        #expect(description.contains("on device"))
    }

    @Test func reviewNotesExplainExportAdsAndPrivacyBoundaries() async throws {
        let notes = AppStoreProductPageCopy.reviewNotes.joined(separator: " ")

        #expect(notes.contains("SRT"))
        #expect(notes.contains("iPad only"))
        #expect(notes.contains("portrait integrated edit mode"))
        #expect(notes.contains("paid upfront"))
        #expect(notes.contains("no separate in-app ad-removal product"))
        #expect(notes.contains("suppresses banner"))
        #expect(notes.contains("On-device Auto Caption is included"))
        #expect(notes.contains("local ML resource files"))
        #expect(notes.contains("not executable code"))
        #expect(notes.contains("removable from the Auto Caption menu"))
        #expect(notes.contains("must not interrupt playback"))
        #expect(notes.contains("does not upload user media"))
    }

    @Test func screenshotCaptionsCoverEditorAndFilePairing() async throws {
        let captions = AppStoreProductPageCopy.screenshotCaptions.joined(separator: " ")

        #expect(captions.contains("frame-based timeline"))
        #expect(captions.contains("arrows"))
        #expect(captions.contains("diamonds"))
        #expect(captions.contains("Pull the playhead down"))
        #expect(captions.contains("matching subtitle and video files"))
    }
}
