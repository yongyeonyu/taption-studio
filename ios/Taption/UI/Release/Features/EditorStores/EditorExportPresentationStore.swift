import Combine
import Foundation

/// Export popup/sheet presentation flags leaf store (`PERF20X1226-W2`).
/// Keeps export picker/option toggles off `ContentViewModel.objectWillChange`.
@MainActor
final class EditorExportPresentationStore: ObservableObject {
    // Freeze both files together while the user chooses a destination.
    struct SRTOutput {
        let content: String
        let metadata: SubtitleMetadataSidecar?
    }
    var pendingSRTOutput: SRTOutput?
    @Published var isSRTExportPresented = false
    @Published var isWebVTTExportPresented = false
    @Published var isTextReportExportPresented = false
    @Published var isSubtitleVideoExportPickerPresented = false
    @Published var isFCPXMLExportPickerPresented = false
    @Published var isLumaExportPickerPresented = false
    @Published var isTaptionProjectExportPickerPresented = false
    @Published var isProjectExportPopupPresented = false
    @Published var fcpExportExcludeVideo = true
    @Published var fcpExportTargetIsMacbook = false

    init() {}

    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm`.
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \EditorExportPresentationStore.isSRTExportPresented,
            \EditorExportPresentationStore._isSRTExportPresented,
            \EditorExportPresentationStore.isWebVTTExportPresented,
            \EditorExportPresentationStore._isWebVTTExportPresented,
            \EditorExportPresentationStore.isTextReportExportPresented,
            \EditorExportPresentationStore._isTextReportExportPresented,
            \EditorExportPresentationStore.isSubtitleVideoExportPickerPresented,
            \EditorExportPresentationStore._isSubtitleVideoExportPickerPresented,
            \EditorExportPresentationStore.isFCPXMLExportPickerPresented,
            \EditorExportPresentationStore._isFCPXMLExportPickerPresented,
            \EditorExportPresentationStore.isLumaExportPickerPresented,
            \EditorExportPresentationStore._isLumaExportPickerPresented,
            \EditorExportPresentationStore.isTaptionProjectExportPickerPresented,
            \EditorExportPresentationStore._isTaptionProjectExportPickerPresented,
            \EditorExportPresentationStore.isProjectExportPopupPresented,
            \EditorExportPresentationStore._isProjectExportPopupPresented,
            \EditorExportPresentationStore.fcpExportExcludeVideo,
            \EditorExportPresentationStore._fcpExportExcludeVideo,
            \EditorExportPresentationStore.fcpExportTargetIsMacbook,
            \EditorExportPresentationStore._fcpExportTargetIsMacbook
        ]
    }
}
