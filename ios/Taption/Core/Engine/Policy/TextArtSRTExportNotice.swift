import Foundation

/// `ARTSRT1208`: every export that writes an SRT tells the user, in its
/// completion notice, that text art can lose its shape there. The main SRT
/// save does this in `completeSRTSaveSuccess`; these are the other exports.
/// The notice is only changed when the exported captions hold text art.
nonisolated enum TextArtSRTExportNotice {
    static func containsTextArt<Texts: Sequence>(_ texts: Texts) -> Bool where Texts.Element == String {
        texts.contains { FeaturePhoneArtPolicy.isArt($0) }
    }

    /// The notice after the Final Cut Pro export is saved. Only the bundle
    /// carries an SRT sidecar the user did not ask for by name; a transition
    /// substitution notice keeps its own wording.
    static func finalCutExportCompleted<Texts: Sequence>(
        filename: String,
        substitutedTransitionCount: Int,
        isBundle: Bool,
        texts: @autoclosure () -> Texts
    ) -> String where Texts.Element == String {
        if substitutedTransitionCount > 0 {
            return AppUIStrings.fcpxmlExportCompletedWithTransitionSubstitutesMessage(
                filename, substitutedTransitionCount
            )
        }
        if isBundle, containsTextArt(texts()) {
            return AppUIStrings.fcpxmlExportCompletedTextArtWarningMessage(filename)
        }
        return AppUIStrings.fcpxmlExportCompletedMessage(filename)
    }

    /// The translation SRT export shows no notice on success; with text art
    /// it shows the warning alone.
    static func translationExportCompleted<Texts: Sequence>(
        texts: Texts
    ) -> String? where Texts.Element == String {
        containsTextArt(texts) ? AppUIStrings.srtTextArtShapeWarningMessage : nil
    }

    /// The queue's notice after a batch output run.
    static func queueOutputCompleted(
        skippedWithoutSubtitles: Bool,
        wroteSRTWithTextArt: Bool
    ) -> String {
        if skippedWithoutSubtitles { return BatchCaptionQueueStrings.subtitleVideoSkippedNoSpeech }
        return wroteSRTWithTextArt
            ? BatchCaptionQueueStrings.completedTextArtSRTWarning
            : BatchCaptionQueueStrings.completed
    }
}
