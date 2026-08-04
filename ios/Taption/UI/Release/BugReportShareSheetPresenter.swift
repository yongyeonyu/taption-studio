import UIKit

/// iPad presents `UIActivityViewController` as a popover and *requires* an
/// anchor; without one UIKit raises at present time. The settings popup is a
/// SwiftUI overlay, so its button reports its own frame in global coordinates
/// and this pure policy turns that into a window-space `sourceRect`.
enum BugReportSharePopoverAnchorPolicy {
    /// A zero-size anchor makes the popover arrow read as detached from the
    /// button, so every resolved rect is at least this big.
    static let minimumAnchorSize = CGSize(width: 8, height: 8)

    static func sourceRect(for anchor: CGRect, in bounds: CGRect) -> CGRect {
        let fallback = centeredRect(
            atX: bounds.midX,
            y: bounds.midY,
            width: minimumAnchorSize.width,
            height: minimumAnchorSize.height
        )
        // `.zero` is the "never laid out" state of the button's stored frame.
        // Anchoring there would put the popover arrow on the window corner.
        guard anchor != .zero, !anchor.isNull, !anchor.isInfinite, !bounds.isEmpty else {
            return fallback
        }
        let center = CGPoint(x: anchor.midX, y: anchor.midY)
        guard center.x.isFinite, center.y.isFinite, bounds.contains(center) else {
            return fallback
        }
        return centeredRect(
            atX: center.x,
            y: center.y,
            width: max(anchor.width, minimumAnchorSize.width),
            height: max(anchor.height, minimumAnchorSize.height)
        )
    }

    private static func centeredRect(
        atX x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        height: CGFloat
    ) -> CGRect {
        CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)
    }
}

/// Supplies the report header as the shared text and gives Mail a subject
/// without the `setValue(forKey: "subject")` KVC hack.
final class BugReportShareItemSource: NSObject, UIActivityItemSource {
    private let headerText: String
    private let subject: String

    init(headerText: String, subject: String) {
        self.headerText = headerText
        self.subject = subject
    }

    func activityViewControllerPlaceholderItem(_: UIActivityViewController) -> Any {
        headerText
    }

    func activityViewController(
        _: UIActivityViewController,
        itemForActivityType _: UIActivity.ActivityType?
    ) -> Any? {
        headerText
    }

    func activityViewController(
        _: UIActivityViewController,
        subjectForActivityType _: UIActivity.ActivityType?
    ) -> String {
        subject
    }
}

/// Presents the offline problem-report share sheet from the topmost view
/// controller. Deliberately UIKit-direct: the settings popup is a SwiftUI
/// overlay inside the editor, so a `.sheet` attached there could not carry an
/// iPad popover anchor tied to the tapped button.
@MainActor
enum BugReportShareSheetPresenter {
    static func present(
        activityItems: [Any],
        anchor: CGRect,
        completion: @escaping (Bool) -> Void = { _ in }
    ) {
        guard let window = keyWindow(),
              let presenter = topmostViewController(from: window.rootViewController) else {
            completion(false)
            return
        }
        let controller = UIActivityViewController(
            activityItems: activityItems,
            applicationActivities: nil
        )
        if let popover = controller.popoverPresentationController {
            popover.sourceView = window
            popover.sourceRect = BugReportSharePopoverAnchorPolicy.sourceRect(
                for: anchor,
                in: window.bounds
            )
            popover.permittedArrowDirections = [.up, .down]
        }
        presenter.present(controller, animated: true) {
            completion(true)
        }
    }

    private static func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
    }

    private static func topmostViewController(
        from root: UIViewController?
    ) -> UIViewController? {
        var current = root
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }
}
