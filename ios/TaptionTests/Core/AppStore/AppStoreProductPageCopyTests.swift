import Testing
@testable import Taption

@MainActor
struct AppStoreProductPageCopyTests {
    @Test func submissionMetadataMatchesCurrentReleaseDecisions() async throws {
        #expect(AppStoreSubmissionMetadata.displayName == "FINALiER")
        #expect(AppStoreSubmissionMetadata.displayName == AppStoreProductPageCopy.appName)
        #expect(AppStoreSubmissionMetadata.bundleIdentifier == "com.taption.studio")
        #expect(AppStoreSubmissionMetadata.sku == "taption-ios-001")
        #expect(AppStoreSubmissionMetadata.publicReleaseDeviceFamily == "iPad")
        #expect(AppStoreSubmissionMetadata.publicReleaseOrientation == "Landscape and portrait integrated edit mode")
        #expect(AppStoreSubmissionMetadata.primaryCategory == "Photo & Video")
        #expect(AppStoreSubmissionMetadata.ageRating == "4+")
        #expect(AppStoreSubmissionMetadata.priceTier == "Paid upfront")
        #expect(AppStoreSubmissionMetadata.inAppPurchase == "None for first public release")
        #expect(AppStoreSubmissionMetadata.privacyLabel == "Data Not Collected")
        #expect(AppStoreSubmissionMetadata.marketingURL == "https://bokkiyaw.com/finalier/")
        #expect(AppStoreSubmissionMetadata.supportURL == "https://bokkiyaw.com/finalier/")
        #expect(AppStoreSubmissionMetadata.privacyPolicyURL == "https://bokkiyaw.com/finalier/privacy/")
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
        #expect(!description.contains("iPhone"))
        #expect(description.contains("subtitles burned in"))
        #expect(description.contains("integrated edit mode"))
        #expect(description.contains("Apple Pencil"))
        #expect(description.contains("frame"))
        #expect(description.contains("Split a subtitle from the playhead"))
        #expect(description.contains("on-device Auto Caption"))
        #expect(description.contains("paid upfront app"))
        #expect(!description.contains("free"))
        #expect(description.contains("no ads"))
        #expect(description.contains("no advertising"))
        #expect(description.contains("on device"))
    }

    @Test func reviewNotesExplainExportAndPrivacyBoundaries() async throws {
        let notes = AppStoreProductPageCopy.reviewNotes.joined(separator: " ")

        #expect(notes.contains("SRT"))
        #expect(notes.contains("for iPad."))
        #expect(!notes.contains("iPhone"))
        #expect(notes.contains("subtitles burned in"))
        #expect(notes.contains("paid upfront"))
        #expect(!notes.contains("free"))
        #expect(notes.contains("no in-app purchases"))
        #expect(notes.contains("On-device Auto Caption is included"))
        #expect(notes.contains("local ML resource files"))
        #expect(notes.contains("not executable code"))
        #expect(notes.contains("removable in Settings"))
        #expect(notes.contains("must not interrupt playback"))
        #expect(notes.contains("does not upload user media"))
        // Problem reports go to the diagnostics service (BGXPOS1126); the
        // email route and the iCloud log upload are gone from Release.
        #expect(!notes.contains("email"))
        #expect(!notes.contains("iCloud"))
        #expect(notes.contains("random report ID that is not linked to the user"))
    }

    @Test func screenshotCaptionsLeadWithOutcomesInCaptureOrder() async throws {
        let captions = AppStoreProductPageCopy.screenshotCaptions
        let korean = AppStoreProductPageCopy.screenshotCaptionsKorean

        // One caption per captured screen (app-store-01 ... 06).
        #expect(captions.count == 6)
        #expect(korean.count == captions.count)
        // The first three frames show results: captions, style, export.
        #expect(captions[0].contains("captions"))
        #expect(captions[1].contains("Style captions"))
        #expect(captions[2].contains("burned in"))
        #expect(captions[2].contains("SRT"))
        #expect(korean[0].contains("자막"))
        #expect(korean[2].contains("SRT"))
        // Editing tools follow the outcomes.
        #expect(captions[3].contains("frame by frame"))
        // Short enough to read on a screenshot.
        for caption in captions { #expect(caption.count <= 56) }
        for caption in korean { #expect(caption.count <= 24) }
    }
}
