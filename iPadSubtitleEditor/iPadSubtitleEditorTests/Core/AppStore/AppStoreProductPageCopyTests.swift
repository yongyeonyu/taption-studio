import Testing
@testable import iPadSubtitleEditor

struct AppStoreProductPageCopyTests {
    @Test func submissionMetadataMatchesCurrentReleaseDecisions() async throws {
        #expect(AppStoreSubmissionMetadata.displayName == "Taption")
        #expect(AppStoreSubmissionMetadata.displayName == AppStoreProductPageCopy.appName)
        #expect(AppStoreSubmissionMetadata.bundleIdentifier == "com.soseolgayumossi.iPadSubtitleEditor")
        #expect(AppStoreSubmissionMetadata.sku == "taption-ios-001")
        #expect(AppStoreSubmissionMetadata.primaryCategory == "Photo & Video")
        #expect(AppStoreSubmissionMetadata.ageRating == "4+")
        #expect(AppStoreSubmissionMetadata.priceTier == "Free")
        #expect(AppStoreSubmissionMetadata.inAppPurchase == "Remove Ads (non-consumable)")
        #expect(AppStoreSubmissionMetadata.privacyLabel == "Data Not Collected")
        #expect(AppStoreSubmissionMetadata.marketingURL == "https://www.taption.app/easy-caption")
        #expect(AppStoreSubmissionMetadata.supportURL == "https://www.taption.app/easy-caption/support")
        #expect(AppStoreSubmissionMetadata.privacyPolicyURL == "https://www.taption.app/easy-caption/privacy")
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
        #expect(description.contains("iPad and iPhone"))
        #expect(description.contains("Apple Pencil"))
        #expect(description.contains("frame"))
        #expect(description.contains("Split a subtitle from the playhead"))
        #expect(description.contains("Remove Ads"))
        #expect(description.contains("hides banner ads"))
        #expect(description.contains("on device"))
    }

    @Test func reviewNotesExplainExportAdsAndPrivacyBoundaries() async throws {
        let notes = AppStoreProductPageCopy.reviewNotes.joined(separator: " ")

        #expect(notes.contains("SRT"))
        #expect(notes.contains("short export ad gate"))
        #expect(notes.contains("Remove Ads skips the gate"))
        #expect(notes.contains("30-second rewarded ads"))
        #expect(notes.contains("separate future Pro feature"))
        #expect(notes.contains("not part of Remove Ads"))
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
