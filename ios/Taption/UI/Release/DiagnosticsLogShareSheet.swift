import SwiftUI
import UIKit

struct DiagnosticsLogPackageShareItem: Identifiable, Equatable {
    let id = UUID()
    let fileURL: URL
}

struct DiagnosticsLogShareSheet: UIViewControllerRepresentable {
    let fileURL: URL

    func makeUIViewController(context _: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
    }

    func updateUIViewController(_: UIActivityViewController, context _: Context) {}
}

struct DiagnosticsLogSharePresentationModifier: ViewModifier {
    @Environment(\.appUILocalization) private var appUILocalization
    @Binding var shareItem: DiagnosticsLogPackageShareItem?
    @Binding var successMessage: String?
    @Binding var isSuccessPresented: Bool
    @Binding var errorMessage: String?
    @Binding var isErrorPresented: Bool

    func body(content: Content) -> some View {
        content
            .sheet(item: $shareItem) { item in
                DiagnosticsLogShareSheet(fileURL: item.fileURL)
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
        errorMessage: Binding<String?>,
        isErrorPresented: Binding<Bool>
    ) -> some View {
        modifier(
            DiagnosticsLogSharePresentationModifier(
                shareItem: shareItem,
                successMessage: successMessage,
                isSuccessPresented: isSuccessPresented,
                errorMessage: errorMessage,
                isErrorPresented: isErrorPresented
            )
        )
    }
}
