import SwiftUI
import Testing
import UIKit
@testable import Taption

/// UXD015H lane C4: on a phone the Settings scroll body must be exactly as wide
/// as the scroll viewport. A row whose minimum width exceeds the card widens the
/// whole body, which clipped sliders, toggles and the custom-theme actions at the
/// panel's right edge. The tests host the real popup and read the backing
/// UIScrollView, so they measure the laid-out content instead of source text.
@MainActor
struct UXDC4SettingsCompactWidthTests {
    private func makePopup(_ category: EditorSettingsPopupView.SettingsCategory) -> EditorSettingsPopupView {
        EditorSettingsPopupView(
            settings: EditorInterfaceSettings(),
            isPremiumActive: true,
            showsVoiceSettings: false,
            showsSpeakerSettings: false,
            showsDiagnosticsLogExport: false,
            temporaryWorkspaceUsage: .empty,
            initialCategory: category,
            onChange: { _ in },
            onLoadUserDefault: {},
            onSaveUserDefault: { _ in },
            onRequestPremiumFeature: { _ in },
            onRefreshTemporaryWorkspaceUsage: {},
            onClearTemporaryWorkspace: {},
            onPrepareDiagnosticsLogPackage: {},
            onDismiss: {}
        )
    }

    private func scrollViews(in view: UIView) -> [UIScrollView] {
        var found: [UIScrollView] = []
        if let scroll = view as? UIScrollView { found.append(scroll) }
        for subview in view.subviews { found.append(contentsOf: scrollViews(in: subview)) }
        return found
    }

    /// Inner width the popup column hands to its scroll body at this window width.
    private func expectedBodyWidth(windowWidth: CGFloat, compact: Bool) -> CGFloat {
        let layout = PopupViewportPolicy.primaryEditorLayout(
            compact: compact,
            viewport: CGSize(width: windowWidth, height: 874)
        )
        return layout.panelSize.width - layout.panelInset * 2
    }

    /// Widest laid-out extent (views and layers) of the Settings scroll body and
    /// the viewport it scrolls in, both in the scroll view's coordinate space.
    private func measureBody(
        category: EditorSettingsPopupView.SettingsCategory,
        sizeClass: UserInterfaceSizeClass,
        windowWidth: CGFloat
    ) -> (content: CGFloat, viewport: CGFloat, dump: String)? {
        let popup = makePopup(category)
        let root = AnyView(
            popup
                .environment(\.horizontalSizeClass, sizeClass)
                .environment(\.editorInterfaceSettings, EditorInterfaceSettings())
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: windowWidth, height: 874))
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        window.layoutIfNeeded()
        guard let view = window.rootViewController?.view else { return nil }
        // The body is the tallest vertical scroll view (no overlay is presented).
        let candidates = scrollViews(in: view).filter { $0.bounds.width > 100 }
        guard let body = candidates.max(by: { $0.bounds.height < $1.bounds.height }) else {
            return nil
        }
        var widest: CGFloat = 0
        var lines: [String] = [
            "scroll bounds=\(body.bounds) contentSize=\(body.contentSize)"
        ]
        func visit(layer: CALayer, depth: Int) {
            let frame = layer.convert(layer.bounds, to: body.layer)
            if frame.width > 1, frame.height > 1 { widest = max(widest, frame.maxX) }
            if depth < 6 {
                lines.append(String(repeating: " ", count: depth)
                    + "\(type(of: layer)) x=\(Int(frame.minX)) w=\(Int(frame.width))")
            }
            for sublayer in layer.sublayers ?? [] { visit(layer: sublayer, depth: depth + 1) }
        }
        visit(layer: body.layer, depth: 0)
        return (widest, body.bounds.width, lines.prefix(80).joined(separator: "\n"))
    }

    @Test(arguments: [
        EditorSettingsPopupView.SettingsCategory.control,
        .display
    ])
    func compactSettingsBodyIsNoWiderThanItsViewportOnAnIPhone17(
        category: EditorSettingsPopupView.SettingsCategory
    ) throws {
        let measured = try #require(
            measureBody(category: category, sizeClass: .compact, windowWidth: 402)
        )
        print("UXDC4 \(category) compact: content=\(measured.content) viewport=\(measured.viewport)")
        let expected = expectedBodyWidth(windowWidth: 402, compact: true)
        #expect(abs(measured.viewport - expected) <= 0.5, "\(measured.dump)")
        #expect(measured.content <= expected + 0.5, "\(measured.dump)")
    }

    @Test(arguments: [
        EditorSettingsPopupView.SettingsCategory.control,
        .display
    ])
    func compactSettingsBodyIsNoWiderThanItsViewportAtIPhoneSEWidth(
        category: EditorSettingsPopupView.SettingsCategory
    ) throws {
        let measured = try #require(
            measureBody(category: category, sizeClass: .compact, windowWidth: 375)
        )
        print("UXDC4 \(category) compact: content=\(measured.content) viewport=\(measured.viewport)")
        let expected = expectedBodyWidth(windowWidth: 375, compact: true)
        #expect(abs(measured.viewport - expected) <= 0.5, "\(measured.dump)")
        #expect(measured.content <= expected + 0.5, "\(measured.dump)")
    }

    /// Negative control: the same popup forced to the regular row layout at a
    /// phone width must overflow, proving the measurement can fail.
    @Test func regularRowLayoutAtAPhoneWidthOverflowsSoTheMeasurementCanFail() throws {
        let measured = try #require(
            measureBody(category: .control, sizeClass: .regular, windowWidth: 402)
        )
        let expected = expectedBodyWidth(windowWidth: 402, compact: true)
        // The scroll body itself grows past the column the popup gives it.
        #expect(max(measured.viewport, measured.content) > expected + 40, "\(measured.dump)")
    }
}
