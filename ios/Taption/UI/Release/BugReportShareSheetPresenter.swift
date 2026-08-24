import MessageUI
import UIKit

enum BugReportMailPresentationEvent: String, Equatable, Sendable {
    case mailUnavailable = "mail_unavailable"
    case presentationFailed = "presentation_failed"
    case presented
    case cancelled
    case saved
    case sent
    case failed
}

@MainActor
enum BugReportMailPresenter {
    private static var activeCoordinator: Coordinator?

    static func canSendMail() -> Bool {
        MFMailComposeViewController.canSendMail()
    }

    static func present(
        subject: String,
        body: String,
        packageURL: URL,
        onEvent: @escaping (BugReportMailPresentationEvent) -> Void
    ) {
        guard canSendMail() else {
            TaptionExternalBugReportPackageBuilder.removePackage(packageURL)
            onEvent(.mailUnavailable)
            return
        }
        guard activeCoordinator == nil,
              let window = keyWindow(),
              let presenter = topmostViewController(from: window.rootViewController),
              let attachment = try? Data(contentsOf: packageURL),
              TaptionGzip.decompressed(
                attachment,
                maximumOutputByteCount: TaptionExternalBugReportPolicy.maximumUncompressedByteCount
              ) != nil else {
            TaptionExternalBugReportPackageBuilder.removePackage(packageURL)
            onEvent(.presentationFailed)
            return
        }

        let controller = MFMailComposeViewController()
        let coordinator = Coordinator(packageURL: packageURL, onEvent: onEvent)
        activeCoordinator = coordinator
        controller.mailComposeDelegate = coordinator
        controller.setSubject(subject)
        controller.setMessageBody(body, isHTML: false)
        controller.setBccRecipients([TaptionExternalBugReportPolicy.supportBccAddress])
        controller.addAttachmentData(
            attachment,
            mimeType: TaptionExternalBugReportPolicy.attachmentMIMEType,
            fileName: packageURL.lastPathComponent
        )
        presenter.present(controller, animated: true) {
            onEvent(.presented)
        }
    }

    private static func finish(_ coordinator: Coordinator) {
        if activeCoordinator === coordinator {
            activeCoordinator = nil
        }
    }

    private static func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
    }

    private static func topmostViewController(from root: UIViewController?) -> UIViewController? {
        var current = root
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }

    private final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let packageURL: URL
        let onEvent: (BugReportMailPresentationEvent) -> Void

        init(
            packageURL: URL,
            onEvent: @escaping (BugReportMailPresentationEvent) -> Void
        ) {
            self.packageURL = packageURL
            self.onEvent = onEvent
        }

        func mailComposeController(
            _ controller: MFMailComposeViewController,
            didFinishWith result: MFMailComposeResult,
            error: Error?
        ) {
            let event: BugReportMailPresentationEvent
            if error != nil {
                event = .failed
            } else {
                switch result {
                case .cancelled: event = .cancelled
                case .saved: event = .saved
                case .sent: event = .sent
                case .failed: event = .failed
                @unknown default: event = .failed
                }
            }
            controller.dismiss(animated: true) { [self] in
                TaptionExternalBugReportPackageBuilder.removePackage(packageURL)
                onEvent(event)
                BugReportMailPresenter.finish(self)
            }
        }
    }
}
