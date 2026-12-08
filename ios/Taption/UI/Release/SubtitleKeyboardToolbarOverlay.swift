import SwiftUI
import UIKit

/// Pass-through window that hosts the floating subtitle editing toolbar
/// (KBF1127A01) above the editor. The system keyboard still draws over it, so
/// the toolbar is kept above the keyboard. Only the toolbar's frame takes
/// touches; everything else falls through to the keyboard and the editor. It
/// never becomes key, so the subtitle text view keeps first responder.
@MainActor
final class SubtitleKeyboardToolbarOverlayWindow: UIWindow {
    var interactiveFrame: CGRect = .null

    override var canBecomeKey: Bool { false }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, interactiveFrame.contains(point) else { return nil }
        return super.hitTest(point, with: event)
    }

    /// Lowest level that still draws over the system keyboard host.
    nonisolated static let minimumKeyboardLevel: CGFloat = 10_000_000

    /// One level above every keyboard or text-effects window in the scene.
    nonisolated static func level(aboveWindows windows: [(className: String, level: CGFloat)]) -> CGFloat {
        let keyboardLevels = windows
            .filter { $0.className.contains("Keyboard") || $0.className.contains("TextEffects") }
            .map(\.level)
        return max(minimumKeyboardLevel, keyboardLevels.max() ?? 0) + 1
    }
}

/// Places and drags the toolbar inside the overlay. A one-second hold on any
/// button lifts it (the button's own action is then suppressed); while lifted
/// every drag input moves it, and release saves the placement once.
struct SubtitleKeyboardFloatingToolbar: View {
    @Environment(\.editorInterfaceSettings) private var settings
    @Environment(\.appUILocalization) private var localization
    let home: CGRect
    let bounds: CGRect
    /// Top edge of the software keyboard in the same coordinates as `bounds`.
    var keyboardTop: CGFloat = .infinity
    let placement: SubtitleKeyboardToolbarPlacement?
    let enabled: Bool
    let onPressBegan: () -> Void
    let onPressEnded: () -> Void
    let onAction: (SubtitleSoftwareKeyboardAction) -> Void
    /// `KAO1125A01`: nil hides the kaomoji button (library missing).
    var kaomojiLibrary: KaomojiLibrary? = nil
    /// `KAOSRC1208`: the edited subtitle's text and caret, for typed search.
    var kaomojiSearchContext: () -> (text: String, selection: NSRange)? = { nil }
    var onInsertKaomoji: (String, NSRange?) -> Void = { _, _ in }
    var artLibrary: FeaturePhoneArtLibrary? = nil
    var onInsertArt: ([String], NSRange?) -> Void = { _, _ in }
    /// `KAOCLR1208`: take the typed search word out of the subtitle.
    var onRemoveKaomojiSearch: (NSRange) -> Void = { _ in }
    let onInteractiveFrame: (CGRect) -> Void
    let onPlacementChange: (SubtitleKeyboardToolbarPlacement?) -> Void

    private struct Lift {
        var start: CGRect
        var anchor: CGSize?
        var frame: CGRect
    }

    @State private var lift: Lift?
    @State private var isKaomojiOpen = false
    /// `KAOCLR1208`: where the open picker's typed search started; nil once a
    /// pick has used the word.
    @State private var kaomojiSearchAnchor: KaomojiPickerSearchAnchor?

    private var movableBounds: CGRect {
        SubtitleKeyboardToolbarPlacementPolicy.movableBounds(bounds, keyboardTop: keyboardTop)
    }

    private var restingFrame: CGRect {
        SubtitleKeyboardToolbarPlacementPolicy.frame(
            home: home, placement: placement, bounds: bounds, keyboardTop: keyboardTop
        )
    }

    var body: some View {
        let live = lift?.frame ?? restingFrame
        let panel = kaomojiPanelFrame(toolbar: live)
        ZStack(alignment: .topLeading) {
            if lift != nil, !SubtitleKeyboardToolbarPlacementPolicy.isDocked(live, home: home) {
                RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius)
                    .strokeBorder(settings.palette.controlAccentA,
                                  style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .frame(width: home.width, height: home.height)
                    .position(x: home.midX, y: home.midY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            SubtitleSoftwareKeyboardToolbar(
                enabled: enabled,
                isLifted: lift != nil,
                onPressBegan: onPressBegan,
                onPressEnded: onPressEnded,
                onAction: onAction,
                onLift: {
                    isKaomojiOpen = false
                    lift = Lift(start: restingFrame, anchor: nil, frame: restingFrame)
                },
                onResetPlacement: placement == nil ? nil : { onPlacementChange(nil) },
                onKaomoji: kaomojiLibrary == nil ? nil : { isKaomojiOpen.toggle() },
                isKaomojiOpen: isKaomojiOpen
            )
            .frame(width: live.width, height: live.height)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged(move)
                    .onEnded { _ in drop() }
            )
            .position(x: live.midX, y: live.midY)
            if let panel, let kaomojiLibrary {
                KaomojiPickerView(
                    library: kaomojiLibrary,
                    settings: settings,
                    localization: localization,
                    onPick: { text, typedRange in
                        // One insert per open: the picker closes so the next
                        // keystroke goes on typing the subtitle.
                        kaomojiSearchAnchor = nil
                        isKaomojiOpen = false
                        onInsertKaomoji(text, typedRange)
                    },
                    onClose: { isKaomojiOpen = false },
                    artLibrary: artLibrary,
                    onPickArt: { lines, typedRange in
                        kaomojiSearchAnchor = nil
                        isKaomojiOpen = false
                        onInsertArt(lines, typedRange)
                    },
                    searchContext: kaomojiSearchContext,
                    onSearchAnchorChange: { anchor in
                        if isKaomojiOpen { kaomojiSearchAnchor = anchor }
                    }
                )
                .frame(width: panel.width, height: panel.height)
                .position(x: panel.midX, y: panel.midY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ignoresSafeArea()
        .onChange(of: panel.map { live.union($0) } ?? live, initial: true) { _, frame in
            onInteractiveFrame(frame)
        }
        .onChange(of: enabled) { _, isEnabled in
            if !isEnabled { isKaomojiOpen = false }
        }
        .onChange(of: isKaomojiOpen) { wasOpen, isOpen in
            // Closed without a pick: the word typed to search goes away.
            guard wasOpen, !isOpen else { return }
            defer { kaomojiSearchAnchor = nil }
            guard let anchor = kaomojiSearchAnchor,
                  let context = kaomojiSearchContext(),
                  let range = KaomojiPickerSearchPolicy.rangeToRemoveOnClose(
                    since: anchor, text: context.text, selection: context.selection
                  ) else { return }
            onRemoveKaomojiSearch(range)
        }
    }

    private func kaomojiPanelFrame(toolbar: CGRect) -> CGRect? {
        guard isKaomojiOpen, enabled, lift == nil, kaomojiLibrary != nil else { return nil }
        return KaomojiPickerPanelPlacementPolicy.frame(toolbar: toolbar, bounds: movableBounds)
    }

    private func move(_ value: DragGesture.Value) {
        guard var current = lift else { return }
        // The hold may end after the finger drifted; measure from the lift.
        let anchor = current.anchor ?? value.translation
        current.anchor = anchor
        current.frame = SubtitleKeyboardToolbarPlacementPolicy.dragFrame(
            start: current.start,
            translation: CGSize(width: value.translation.width - anchor.width,
                                height: value.translation.height - anchor.height),
            home: home,
            bounds: movableBounds
        )
        lift = current
    }

    private func drop() {
        guard let current = lift else { return }
        lift = nil
        onPlacementChange(SubtitleKeyboardToolbarPlacementPolicy.releasedPlacement(
            dropped: current.frame, home: home, bounds: bounds
        ))
    }
}

/// Zero-size anchor inside the editor canvas that owns the overlay window while
/// the toolbar is visible. `home` is in window coordinates.
struct SubtitleKeyboardToolbarOverlayHost: UIViewRepresentable {
    let home: CGRect
    let keyboardHeight: CGFloat
    let enabled: Bool
    let settings: EditorInterfaceSettings
    let localization: AppUILocalization
    let onPressBegan: () -> Void
    let onPressEnded: () -> Void
    let onAction: (SubtitleSoftwareKeyboardAction) -> Void
    var kaomojiLibrary: KaomojiLibrary? = nil
    /// `KAOSRC1208`: the edited subtitle's text and caret, for typed search.
    var kaomojiSearchContext: () -> (text: String, selection: NSRange)? = { nil }
    var onInsertKaomoji: (String, NSRange?) -> Void = { _, _ in }
    var artLibrary: FeaturePhoneArtLibrary? = nil
    var onInsertArt: ([String], NSRange?) -> Void = { _, _ in }
    var onRemoveKaomojiSearch: (NSRange) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: AnchorView, context: Context) {
        context.coordinator.latest = self
        context.coordinator.render(in: view.window)
    }

    static func dismantleUIView(_ view: AnchorView, coordinator: Coordinator) {
        coordinator.tearDown()
    }

    final class AnchorView: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.render(in: window)
        }
    }

    @MainActor
    final class Coordinator {
        var latest: SubtitleKeyboardToolbarOverlayHost?
        private var window: SubtitleKeyboardToolbarOverlayWindow?
        private var hosting: OverlayHostingController?
        private let store = SubtitleKeyboardToolbarPlacementStore()
        private lazy var placement = store.load()

        func render(in mainWindow: UIWindow?) {
            guard let host = latest, let mainWindow, let scene = mainWindow.windowScene else {
                tearDown()
                return
            }
            let (window, hosting) = overlay(in: scene)
            hosting.mainController = mainWindow.rootViewController
            window.overrideUserInterfaceStyle = mainWindow.overrideUserInterfaceStyle
            window.windowLevel = UIWindow.Level(rawValue: SubtitleKeyboardToolbarOverlayWindow.level(
                aboveWindows: scene.windows.filter { $0 !== window }
                    .map { (String(describing: type(of: $0)), $0.windowLevel.rawValue) }
            ))
            let bounds = window.bounds.inset(by: window.safeAreaInsets)
            // The keyboard height is measured from the bottom of the screen.
            let screen = scene.screen
            let keyboardTop = mainWindow.convert(
                CGPoint(x: 0, y: screen.bounds.maxY - host.keyboardHeight),
                from: screen.coordinateSpace
            ).y
            hosting.rootView = AnyView(
                SubtitleKeyboardFloatingToolbar(
                    home: host.home,
                    bounds: bounds,
                    keyboardTop: keyboardTop,
                    placement: placement,
                    enabled: host.enabled,
                    onPressBegan: host.onPressBegan,
                    onPressEnded: host.onPressEnded,
                    onAction: host.onAction,
                    kaomojiLibrary: host.kaomojiLibrary,
                    kaomojiSearchContext: host.kaomojiSearchContext,
                    onInsertKaomoji: host.onInsertKaomoji,
                    artLibrary: host.artLibrary,
                    onInsertArt: host.onInsertArt,
                    onRemoveKaomojiSearch: host.onRemoveKaomojiSearch,
                    onInteractiveFrame: { [weak window] frame in window?.interactiveFrame = frame },
                    onPlacementChange: { [weak self, weak mainWindow] newValue in
                        guard let self else { return }
                        placement = newValue
                        store.save(newValue)
                        render(in: mainWindow)
                    }
                )
                .environment(\.editorInterfaceSettings, host.settings)
                .environment(\.appUILocalization, host.localization)
            )
            if window.isHidden { window.isHidden = false }
        }

        func tearDown() {
            window?.isHidden = true
            window?.rootViewController = nil
            window = nil
            hosting = nil
        }

        private func overlay(
            in scene: UIWindowScene
        ) -> (SubtitleKeyboardToolbarOverlayWindow, OverlayHostingController) {
            if let window, let hosting, window.windowScene === scene { return (window, hosting) }
            tearDown()
            let window = SubtitleKeyboardToolbarOverlayWindow(windowScene: scene)
            let hosting = OverlayHostingController(rootView: AnyView(EmptyView()))
            hosting.safeAreaRegions = []
            hosting.view.backgroundColor = .clear
            window.backgroundColor = .clear
            window.rootViewController = hosting
            window.accessibilityIdentifier = "window.subtitle_keyboard_toolbar"
            self.window = window
            self.hosting = hosting
            return (window, hosting)
        }
    }

    /// Defers status bar and orientation to the editor so the overlay never
    /// changes them.
    final class OverlayHostingController: UIHostingController<AnyView> {
        weak var mainController: UIViewController?
        override var prefersStatusBarHidden: Bool { mainController?.prefersStatusBarHidden ?? false }
        override var preferredStatusBarStyle: UIStatusBarStyle {
            mainController?.preferredStatusBarStyle ?? .default
        }
        override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
            mainController?.supportedInterfaceOrientations ?? .all
        }
    }
}
