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
                AppUIStrings.diagnosticsLogPackageCompletedTitle,
                isPresented: $isSuccessPresented
            ) {
                Button(AppUIStrings.subtitleImportRepairOKTitle, role: .cancel) {
                    successMessage = nil
                    isSuccessPresented = false
                }
            } message: {
                Text(successMessage ?? "")
            }
            .alert(
                AppUIStrings.diagnosticsLogPackageFailedTitle,
                isPresented: $isErrorPresented
            ) {
                Button(AppUIStrings.subtitleImportRepairOKTitle, role: .cancel) {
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
