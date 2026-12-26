import Foundation

/// The first iPad editor render reads many `@Published` properties far down
/// the SwiftUI update stack. Each first read builds key-path type metadata in
/// place (~50 runtime frames), which took the Release main stack past the
/// 896 KB stack gate on iPad (00.03.63, crashes in `nleTimelinePrimaryFPS` and
/// `BatchCaptionQueueCoordinator.isPanelDismissed` getters). Building every
/// such key path once at launch, on a shallow stack, moves that one-time cost
/// out of the render path. The per-class lists are generated next to each
/// class because `@Published` storage (`_name`) is file-private (REL1116ALL).
@MainActor
enum PublishedKeyPathPrewarm {
    /// Held so an optimised Release build cannot drop the unused literals.
    private(set) static var keyPaths: [AnyKeyPath] = []

    static func run() {
        var all: [AnyKeyPath] = []
        all += AITranslationProviderCoordinator.publishedKeyPathsForPrewarm()
        all += AnalysisResumeCoordinator.publishedKeyPathsForPrewarm()
        all += AudioEnhancementFeatureCoordinator.publishedKeyPathsForPrewarm()
        all += AutoCaptionTranslationCoordinator.publishedKeyPathsForPrewarm()
        all += BackgroundBurnedExportCoordinator.publishedKeyPathsForPrewarm()
        all += AvatarPackManagerCoordinator.publishedKeyPathsForPrewarm()
        all += BatchCaptionQueueCoordinator.publishedKeyPathsForPrewarm()
        all += BatchCaptionQueueRunCoordinator.publishedKeyPathsForPrewarm()
        all += ClipReorderModeCoordinator.publishedKeyPathsForPrewarm()
        all += CollectionCutExportCoordinator.publishedKeyPathsForPrewarm()
        all += CollectionQueueOutputCoordinator.publishedKeyPathsForPrewarm()
        all += ContentViewModel.publishedKeyPathsForPrewarm()
        all += DecorCoordinator.publishedKeyPathsForPrewarm()
        all += DecorLibraryStore.publishedKeyPathsForPrewarm()
        all += EditorExportPresentationStore.publishedKeyPathsForPrewarm()
        all += EditorModeTransitionStore.publishedKeyPathsForPrewarm()
        all += EditorStatusMessageStore.publishedKeyPathsForPrewarm()
        all += EditorSubtitleLintStore.publishedKeyPathsForPrewarm()
        all += EditorTextInputNavigationController.publishedKeyPathsForPrewarm()
        all += EditorTextSynchronizationStore.publishedKeyPathsForPrewarm()
        all += EditorWidgetRepositionController.publishedKeyPathsForPrewarm()
        all += FinalierMediaManagerCoordinator.publishedKeyPathsForPrewarm()
        all += NLEClipCutBoundaryDeleteArmingStore.publishedKeyPathsForPrewarm()
        all += NLEClipTrimLivePreviewStore.publishedKeyPathsForPrewarm()
        all += PhoneEditorToolsExpansionStore.publishedKeyPathsForPrewarm()
        all += PhoneSubtitleRowsStore.publishedKeyPathsForPrewarm()
        all += PhoneToolDockStore.publishedKeyPathsForPrewarm()
        all += PlaybackRateStore.publishedKeyPathsForPrewarm()
        all += ReviewPackageCoordinator.publishedKeyPathsForPrewarm()
        all += SRTDocumentPreviewCoordinator.publishedKeyPathsForPrewarm()
        all += StylePresetLibraryCoordinator.publishedKeyPathsForPrewarm()
        all += SubtitleEditorPlaybackFollowLeaf.publishedKeyPathsForPrewarm()
        all += SubtitleFrameTrackGestureManager.publishedKeyPathsForPrewarm()
        all += SubtitleLearningDatasetPickerCoordinator.publishedKeyPathsForPrewarm()
        all += SubtitleLearningProposalCoordinator.publishedKeyPathsForPrewarm()
        all += SubtitleLearningViewModel.publishedKeyPathsForPrewarm()
        all += SubtitleMoveModeCoordinator.publishedKeyPathsForPrewarm()
        all += SubtitleProofreadingCoordinator.publishedKeyPathsForPrewarm()
        all += SubtitleProofreadingScanCoordinator.publishedKeyPathsForPrewarm()
        all += SubtitleVideoCaptionChoiceCoordinator.publishedKeyPathsForPrewarm()
        all += TimelineContentTranslationDriver.publishedKeyPathsForPrewarm()
        all += TimelineInteractionStateStore.publishedKeyPathsForPrewarm()
        all += TimelinePlayheadKnobModeStore.publishedKeyPathsForPrewarm()
        all += TimelineRetainedPageResolutionOwner.publishedKeyPathsForPrewarm()
        all += VideoInfoSourceMetadataStore.publishedKeyPathsForPrewarm()
        all += WaveformPresentationStore.publishedKeyPathsForPrewarm()
        all += WordCorrectionNoteEditorViewModel.publishedKeyPathsForPrewarm()
        keyPaths = all
    }
}
