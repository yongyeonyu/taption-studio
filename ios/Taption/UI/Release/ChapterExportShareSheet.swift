import SwiftUI
import UIKit

/// Identifiable wrapper so the YouTube-chapters text can drive a `.sheet(item:)`
/// presentation. Distinct per export so re-exporting re-presents the sheet.
struct ChapterExportShareItem: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

/// Shares the generated chapter block as plain text (mirrors
/// `DiagnosticsLogShareSheet`, which shares a file URL).
struct ChapterExportShareSheet: UIViewControllerRepresentable {
    let text: String

    func makeUIViewController(context _: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }

    func updateUIViewController(_: UIActivityViewController, context _: Context) {}
}

private struct ChapterExportSharePresentationModifier: ViewModifier {
    @Binding var shareItem: ChapterExportShareItem?

    func body(content: Content) -> some View {
        content.sheet(item: $shareItem) { item in
            ChapterExportShareSheet(text: item.text)
        }
    }
}

extension View {
    func chapterExportSharePresentation(
        shareItem: Binding<ChapterExportShareItem?>
    ) -> some View {
        modifier(ChapterExportSharePresentationModifier(shareItem: shareItem))
    }
}
