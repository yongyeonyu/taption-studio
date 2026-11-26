import SwiftUI
import UIKit

struct DiagnosticsLogPackageShareItem: Identifiable, Equatable {
    let id = UUID()
    let fileURL: URL
    var removesFileAfterSharing = false
}

struct DiagnosticsLogShareSheet: UIViewControllerRepresentable {
    let fileURL: URL

    func makeUIViewController(context _: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
    }

    func updateUIViewController(_: UIActivityViewController, context _: Context) {}
}

/// Read-only and text-kit backed: a report can reach 1 MB, which a SwiftUI
/// `Text` would lay out in one blocking pass.
struct BugReportReviewTextView: UIViewRepresentable {
    let text: String
    let textColor: UIColor

    func makeUIView(context _: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.backgroundColor = .clear
        view.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        return view
    }

    func updateUIView(_ view: UITextView, context _: Context) {
        if view.text != text { view.text = text }
        view.textColor = textColor
    }
}

struct DiagnosticsLogSharePresentationModifier: ViewModifier {
    @Environment(\.appUILocalization) private var appUILocalization
    @Binding var shareItem: DiagnosticsLogPackageShareItem?
    @Binding var successMessage: String?
    @Binding var isSuccessPresented: Bool
    @Binding var sentReportID: String?
    @Binding var errorMessage: String?
    @Binding var isErrorPresented: Bool

    func body(content: Content) -> some View {
        content
            .sheet(item: $shareItem) { item in
                DiagnosticsLogShareSheet(fileURL: item.fileURL)
            }
            .onChange(of: shareItem) { previous, current in
                guard current == nil, let previous, previous.removesFileAfterSharing else { return }
                TaptionExternalBugReportPackageBuilder.removePackage(previous.fileURL)
            }
            .alert(
                appUILocalization.text(AppUIStrings.diagnosticsLogPackageCompletedTitle),
                isPresented: $isSuccessPresented
            ) {
                Button(appUILocalization.text(AppUIStrings.subtitleImportRepairOKTitle), role: .cancel) {
                    successMessage = nil
                    isSuccessPresented = false
                }
            } message: {
                Text(
                    appUILocalization.text(
                        AppUIStrings.diagnosticsLogICloudExportedTemplate
                    )
                    .replacingOccurrences(
                        of: "{filename}",
                        with: successMessage ?? ""
                    )
                )
            }
            .alert(
                appUILocalization.text(AppUIStrings.bugReportSentTitle),
                isPresented: Binding(
                    get: { sentReportID != nil },
                    set: { if !$0 { sentReportID = nil } }
                )
            ) {
                Button(appUILocalization.text(AppUIStrings.subtitleImportRepairOKTitle), role: .cancel) {
                    sentReportID = nil
                }
            } message: {
                Text(appUILocalization.text(
                    AppUIStrings.bugReportSentMessageTemplate,
                    replacements: ["{reportID}": sentReportID ?? ""]
                ))
            }
            .alert(
                appUILocalization.text(AppUIStrings.diagnosticsLogPackageFailedTitle),
                isPresented: $isErrorPresented
            ) {
                Button(appUILocalization.text(AppUIStrings.subtitleImportRepairOKTitle), role: .cancel) {
                    errorMessage = nil
                    isErrorPresented = false
                }
            } message: {
                Text(errorMessage ?? "")
            }
    }
}

extension View {
    func diagnosticsLogSharePresentation(
        shareItem: Binding<DiagnosticsLogPackageShareItem?>,
        successMessage: Binding<String?>,
        isSuccessPresented: Binding<Bool>,
        sentReportID: Binding<String?> = .constant(nil),
        errorMessage: Binding<String?>,
        isErrorPresented: Binding<Bool>
    ) -> some View {
        modifier(
            DiagnosticsLogSharePresentationModifier(
                shareItem: shareItem,
                successMessage: successMessage,
                isSuccessPresented: isSuccessPresented,
                sentReportID: sentReportID,
                errorMessage: errorMessage,
                isErrorPresented: isErrorPresented
            )
        )
    }
}
