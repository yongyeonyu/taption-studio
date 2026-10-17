import Combine
import SwiftUI
import UIKit

/// App-owned menu presentation. The calling feature retains its selection and
/// commands; this view owns only the transient presentation and card chrome.
struct TaptionPopupMenu<Actions: View, MenuLabel: View>: View {
    let title: String
    var systemImage = "list.bullet"
    @ViewBuilder let actions: () -> Actions
    @ViewBuilder let label: () -> MenuLabel
    @State private var isPresented = false

    var body: some View {
        Button {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { isPresented = true }
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .taptionPopupMenu(
            title: title,
            systemImage: systemImage,
            isPresented: $isPresented,
            content: actions
        )
    }
}

extension View {
    func taptionContextMenu<MenuContent: View>(
        title: String,
        systemImage: String = "list.bullet",
        isEnabled: Bool = true,
        identifier: String = "command_menu",
        @ViewBuilder content: @escaping () -> MenuContent
    ) -> some View {
        modifier(TaptionContextMenuPresenter(
            title: title, systemImage: systemImage,
            isEnabled: isEnabled, identifier: identifier, menuContent: content
        ))
    }

    func taptionPopupMenu<MenuContent: View>(
        title: String,
        systemImage: String = "list.bullet",
        isPresented: Binding<Bool>,
        identifier: String = "command_menu",
        cardWidth: CGFloat = TaptionPopupMetrics.menuWidth,
        anchorsToSource: Bool = true,
        @ViewBuilder content: @escaping () -> MenuContent
    ) -> some View {
        modifier(TaptionPopupMenuPresenter(
            title: title,
            systemImage: systemImage,
            isPresented: isPresented,
            identifier: identifier,
            cardWidth: cardWidth,
            anchorsToSource: anchorsToSource,
            menuContent: content
        ))
    }

    func taptionConfirmationMenu<Actions: View>(
        _ title: String,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .visible,
        identifier: String = "command_menu",
        @ViewBuilder actions: @escaping () -> Actions
    ) -> some View {
        taptionPopupMenu(title: title, isPresented: isPresented, identifier: identifier, anchorsToSource: false, content: actions)
    }

    func taptionConfirmationMenu<Actions: View, Message: View>(
        _ title: String,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .visible,
        identifier: String = "command_menu",
        @ViewBuilder actions: @escaping () -> Actions,
        @ViewBuilder message: @escaping () -> Message
    ) -> some View {
        taptionPopupMenu(title: title, isPresented: isPresented, identifier: identifier, anchorsToSource: false) {
            message().taptionPopupMenuMessageStyle()
            actions()
        }
    }

    func taptionConfirmationMenu<Data, Actions: View, Message: View>(
        _ title: String,
        isPresented: Binding<Bool>,
        titleVisibility: Visibility = .visible,
        identifier: String = "command_menu",
        presenting data: Data?,
        @ViewBuilder actions: @escaping (Data) -> Actions,
        @ViewBuilder message: @escaping (Data) -> Message
    ) -> some View {
        taptionPopupMenu(title: title, isPresented: isPresented, identifier: identifier, anchorsToSource: false) {
            if let data {
                message(data).taptionPopupMenuMessageStyle()
                actions(data)
            }
        }
    }

    private func taptionPopupMenuMessageStyle() -> some View {
        modifier(TaptionPopupMenuMessageStyle())
    }
}

extension View {
    /// C3: one-line text prompt in the app popup menu. It replaces a system
    /// alert with a `TextField` so the prompt takes the shared card, scrim,
    /// type scale and command rows. The caller keeps the draft binding and
    /// receives the committed text from `onConfirm`; Cancel and a scrim tap
    /// leave the draft for the caller to reset.
    func taptionTextPromptMenu(
        _ title: String,
        isPresented: Binding<Bool>,
        text: Binding<String>,
        placeholder: String,
        confirmTitle: String,
        cancelTitle: String,
        isConfirmEnabled: Bool = true,
        identifier: String = "text_prompt_menu",
        onConfirm: @escaping (String) -> Void
    ) -> some View {
        taptionPopupMenu(
            title: title,
            isPresented: isPresented,
            identifier: identifier,
            anchorsToSource: false
        ) {
            TaptionTextPromptMenuContent(
                text: text,
                placeholder: placeholder,
                confirmTitle: confirmTitle,
                cancelTitle: cancelTitle,
                isConfirmEnabled: isConfirmEnabled,
                identifier: identifier,
                onConfirm: onConfirm
            )
        }
    }
}

private struct TaptionTextPromptMenuContent: View {
    @Binding var text: String
    let placeholder: String
    let confirmTitle: String
    let cancelTitle: String
    let isConfirmEnabled: Bool
    let identifier: String
    let onConfirm: (String) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.taptionPopupMenuDismiss) private var dismissMenu
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(TaptionPopupTextRole.body.font)
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .taptionTextFieldChrome(palette: editorInterfaceSettings.palette)
            .focused($isFocused)
            .submitLabel(.done)
            .onSubmit(confirm)
            .onAppear { isFocused = true }
            .accessibilityIdentifier("field.\(identifier)")

        Button(confirmTitle, action: { onConfirm(text) })
            .disabled(!isConfirmEnabled)
            .accessibilityIdentifier("button.\(identifier).confirm")

        Button(cancelTitle, role: .cancel) {}
            .accessibilityIdentifier("button.\(identifier).cancel")
    }

    private func confirm() {
        guard isConfirmEnabled else { return }
        onConfirm(text)
        dismissMenu()
    }
}

private struct TaptionContextMenuPresenter<MenuContent: View>: ViewModifier {
    let title: String
    let systemImage: String
    let isEnabled: Bool
    let identifier: String
    @ViewBuilder let menuContent: () -> MenuContent
    @State private var isPresented = false

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .highPriorityGesture(LongPressGesture().onEnded { _ in present() })
                .accessibilityAction(named: Text(title), present)
                .taptionPopupMenu(
                    title: title, systemImage: systemImage,
                    isPresented: $isPresented, identifier: identifier, content: menuContent
                )
        } else {
            content
        }
    }

    private func present() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { isPresented = true }
    }
}

private struct TaptionPopupMenuPresenter<MenuContent: View>: ViewModifier {
    let title: String
    let systemImage: String
    @Binding var isPresented: Bool
    let identifier: String
    let cardWidth: CGFloat
    let anchorsToSource: Bool
    @ViewBuilder let menuContent: () -> MenuContent
    @State private var sourceFrame = CGRect.zero
    @StateObject private var nativePresentation = TaptionPopupMenuNativePresentation()
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                sourceFrame = $0
            }
            .background {
                if isPresented {
                    TaptionPopupMenuNativeAnchor(
                        presentation: nativePresentation,
                        menu: AnyView(
                            TaptionPopupMenuOverlay(
                                title: title,
                                systemImage: systemImage,
                                identifier: identifier,
                                cardWidth: cardWidth,
                                sourceFrame: anchorsToSource ? sourceFrame : nil,
                                onDismiss: dismiss,
                                content: menuContent
                            )
                            .environment(\.editorInterfaceSettings, editorInterfaceSettings)
                            .environment(\.appUILocalization, appUILocalization)
                            .environment(\.colorScheme, colorScheme)
                            .environment(\.taptionPopupMenuDismiss, dismiss)
                        ),
                        identifier: identifier,
                        isRequested: { isPresented },
                        onDismiss: dismiss
                    )
                    .frame(width: 1, height: 1)
                    .accessibilityHidden(true)
                }
            }
            .transaction(value: isPresented) { $0.disablesAnimations = true }
            .onChange(of: isPresented) { _, presented in
                AutomationLogger.shared.log("popup_menu_visibility", fields: [
                    "menu": .string(identifier), "presented": .bool(presented)
                ])
            }
    }

    private func dismiss() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { isPresented = false }
        nativePresentation.dismiss()
    }
}

/// Over-full-screen presentation retains the live editor hierarchy, its
/// responders and playback surfaces. Only an open menu mounts an anchor view.
private final class TaptionPopupMenuHostingController: UIHostingController<AnyView> {
    var dismissalWaiters: [UUID: () -> Void] = [:]

    func finishDismissal() {
        let callbacks = Array(dismissalWaiters.values)
        dismissalWaiters.removeAll()
        callbacks.forEach { $0() }
    }
}

private final class TaptionPopupMenuNativePresentation: NSObject, ObservableObject, UIAdaptivePresentationControllerDelegate {
    let objectWillChange = ObservableObjectPublisher()
    private let requestID = UUID()
    private var hostingController: TaptionPopupMenuHostingController?
    private weak var dismissingController: TaptionPopupMenuHostingController?
    private weak var waitingFor: TaptionPopupMenuHostingController?
    private var onDismiss: (() -> Void)?
    private var identifier = "command_menu"

    func update(menu: AnyView, from anchor: UIView, identifier: String,
                isRequested: @escaping () -> Bool, onDismiss: @escaping () -> Void) {
        guard isRequested(), anchor.window != nil else { return }
        self.identifier = identifier
        self.onDismiss = onDismiss
        if let hostingController {
            hostingController.rootView = menu
            return
        }
        var responder: UIResponder? = anchor
        while let current = responder, !(current is UIViewController) {
            responder = current.next
        }
        guard let presenter = responder as? UIViewController else { return }
        if let previous = presenter.presentedViewController as? TaptionPopupMenuHostingController {
            // A final layout of our closing anchor is not a new request.
            guard previous !== dismissingController else { return }
            // A command can request its confirmation before UIKit has finished
            // dismissing this menu. Resume from that completion, never a timer.
            if waitingFor !== previous {
                cancelWaiting()
                waitingFor = previous
                log("waiting_for_menu_dismissal")
            }
            previous.dismissalWaiters[requestID] = { [weak self, weak anchor] in
                guard let self, let anchor else { return }
                self.waitingFor = nil
                self.update(menu: menu, from: anchor, identifier: identifier,
                            isRequested: isRequested, onDismiss: onDismiss)
            }
            return
        }
        guard presenter.presentedViewController == nil else {
            log("blocked", fields: ["presented_controller": .string(
                String(describing: type(of: presenter.presentedViewController!)))])
            return
        }
        cancelWaiting()
        let controller = TaptionPopupMenuHostingController(rootView: menu)
        controller.modalPresentationStyle = .overFullScreen
        controller.view.backgroundColor = .clear
        controller.view.isOpaque = false
        controller.view.accessibilityViewIsModal = true
        hostingController = controller
        presenter.present(controller, animated: false)
        controller.presentationController?.delegate = self
        log("presented")
    }

    func dismiss() {
        cancelWaiting()
        onDismiss = nil
        guard let controller = hostingController else { return }
        hostingController = nil
        dismissingController = controller
        log("dismissed")
        controller.dismiss(animated: false) { [weak self] in
            self?.dismissingController = nil
            controller.finishDismissal()
        }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        let callback = onDismiss
        let controller = hostingController
        hostingController = nil
        onDismiss = nil
        callback?()
        controller?.finishDismissal()
    }

    private func cancelWaiting() {
        waitingFor?.dismissalWaiters.removeValue(forKey: requestID)
        waitingFor = nil
    }

    private func log(_ stage: String, fields: [String: AutomationLogValue] = [:]) {
        AutomationLogger.shared.log("popup_menu_presentation", fields: fields.merging([
            "menu": .string(identifier), "stage": .string(stage),
            "presentation_id": .string(requestID.uuidString)
        ]) { _, value in value })
    }
}

private struct TaptionPopupMenuNativeAnchor: UIViewRepresentable {
    let presentation: TaptionPopupMenuNativePresentation
    let menu: AnyView
    let identifier: String
    let isRequested: () -> Bool
    let onDismiss: () -> Void

    func makeCoordinator() -> TaptionPopupMenuNativePresentation { presentation }

    func makeUIView(context: Context) -> TaptionPopupMenuAnchorView {
        let view = TaptionPopupMenuAnchorView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: TaptionPopupMenuAnchorView, context: Context) {
        view.onAttach = { anchor in
            presentation.update(menu: menu, from: anchor, identifier: identifier,
                                isRequested: isRequested, onDismiss: onDismiss)
        }
        view.onAttach?(view)
    }

    static func dismantleUIView(_ view: TaptionPopupMenuAnchorView, coordinator: TaptionPopupMenuNativePresentation) {
        view.onAttach = nil
        coordinator.dismiss()
    }
}

private final class TaptionPopupMenuAnchorView: UIView {
    var onAttach: ((UIView) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { onAttach?(self) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if window != nil { onAttach?(self) }
    }
}

struct TaptionPopupMenuOverlay<MenuContent: View>: View {
    let title: String
    let systemImage: String
    var identifier = "command_menu"
    var cardWidth: CGFloat = TaptionPopupMetrics.menuWidth
    var sourceFrame: CGRect? = nil
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> MenuContent

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var contentHeight: CGFloat = TaptionPopupMetrics.rowHeight * 2

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        GeometryReader { geometry in
            let viewport = geometry.frame(in: .global)
            let layout = TaptionPopupMenuLayout.frame(
                viewport: viewport,
                source: sourceFrame,
                preferredWidth: cardWidth,
                contentHeight: contentHeight
            )
            ZStack(alignment: .topLeading) {
                palette.overlayScrim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onDismiss)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                    header
                    Divider().overlay(palette.decorativeDivider)
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                            content()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .taptionPopupTextStyle(.body, palette: palette)
                        .buttonStyle(TaptionPopupMenuActionStyle())
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                            contentHeight = $0
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: max(0, layout.height - TaptionPopupMenuLayout.headerHeight))
                }
                .padding(TaptionPopupMetrics.contentPadding)
                .frame(width: layout.width, height: layout.height, alignment: .topLeading)
                .taptionMainScreenPopupChrome(palette: palette)
                .position(
                    x: layout.midX - viewport.minX,
                    y: layout.midY - viewport.minY
                )
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.\(identifier)")
        .accessibilityAddTraits(.isModal)
    }

    private var header: some View {
        HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
            Image(systemName: systemImage)
                .font(.system(size: TaptionPopupMetrics.iconSlotWidth, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .accessibilityHidden(true)
            Text(title)
                .taptionPopupTextStyle(.title, palette: palette)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(palette.secondaryText)
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(appUILocalization.text(AppUIStrings.commonCancelTitle))
            .accessibilityIdentifier("button.\(identifier).close")
        }
        .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
    }
}

nonisolated enum TaptionPopupMenuLayout {
    static var headerHeight: CGFloat {
        TaptionControlMetrics.minimumTouchTargetHeight
            + TaptionPopupMetrics.contentPadding * 2
            + TaptionPopupMetrics.sectionSpacing * 2 + 1
    }

    static func frame(viewport: CGRect, source: CGRect?, preferredWidth: CGFloat, contentHeight: CGFloat) -> CGRect {
        let padding = TaptionPopupMetrics.contentPadding
        let width = min(preferredWidth, max(0, viewport.width - padding * 2))
        let desiredHeight = headerHeight + max(0, contentHeight)
        let maximumHeight = max(0, viewport.height - padding * 2)
        var height = min(desiredHeight, maximumHeight)
        var x = viewport.minX + padding
        var y = viewport.maxY - TaptionControlMetrics.minimumTouchTargetHeight - height

        if let source, !source.isEmpty, viewport.intersects(source) {
            let above = max(0, source.minY - viewport.minY - padding - TaptionPopupMetrics.actionSpacing)
            let below = max(0, viewport.maxY - source.maxY - padding - TaptionPopupMetrics.actionSpacing)
            let opensAbove = above >= desiredHeight || above >= below
            height = min(desiredHeight, maximumHeight, opensAbove ? above : below)
            x = source.minX
            y = opensAbove
                ? source.minY - TaptionPopupMetrics.actionSpacing - height
                : source.maxY + TaptionPopupMetrics.actionSpacing
        }
        x = min(max(x, viewport.minX + padding), viewport.maxX - padding - width)
        y = min(max(y, viewport.minY + padding), viewport.maxY - padding - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

private struct TaptionPopupMenuDismissKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

private extension EnvironmentValues {
    var taptionPopupMenuDismiss: () -> Void {
        get { self[TaptionPopupMenuDismissKey.self] }
        set { self[TaptionPopupMenuDismissKey.self] = newValue }
    }
}

/// Plain command buttons keep their original action/role. Closing and triggering
/// both occur in the input callback, including confirmation and cancel buttons.
private struct TaptionPopupMenuActionStyle: PrimitiveButtonStyle {
    @Environment(\.taptionPopupMenuDismiss) private var dismissMenu
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let palette = editorInterfaceSettings.palette
        let destructive = configuration.role == .destructive
        let foreground = !isEnabled ? palette.mutedText
            : (destructive ? palette.destructiveAccent : palette.primaryText)
        // UXD015H C19: only the destructive and cancel roles draw a role glyph.
        // An immediate action keeps its OWN icon (when its label has one); the
        // former leading chevron looked like navigation.
        let roleSymbol: String? = destructive ? "trash" : (configuration.role == .cancel ? "xmark" : nil)
        Button {
            // The action may read confirmation data owned by the presentation
            // binding. Deliver it before dismissal clears that data or unmounts
            // the primitive button's configuration.
            configuration.trigger()
            dismissMenu()
        } label: {
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                if let roleSymbol {
                    Image(systemName: roleSymbol)
                        .font(.system(size: TaptionPopupMetrics.iconSlotWidth, weight: .semibold))
                        .frame(width: TaptionPopupMetrics.iconSlotWidth)
                        .accessibilityHidden(true)
                }
                configuration.label
                    .labelStyle(TaptionPopupMenuActionLabelStyle(showsOwnIcon: roleSymbol == nil))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(TaptionPopupTextRole.action.font)
            .foregroundStyle(foreground)
            .padding(.horizontal, TaptionButtonFamily.listRowAction.metrics.horizontalPadding)
            .frame(maxWidth: .infinity, minHeight: TaptionPopupMetrics.rowHeight, alignment: .leading)
            .background(palette.chromeWash(isEnabled ? 0.06 : 0.025))
            .taptionSoftControlChrome(border: destructive
                ? palette.destructiveAccent.opacity(0.55) : palette.popupBorder.opacity(0.65))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A `Label` action shows its own icon in the shared icon slot; a title-only
/// action (plain `Text`) is unaffected. Role glyph rows hide the label icon so
/// destructive/cancel rows never show two glyphs.
private struct TaptionPopupMenuActionLabelStyle: LabelStyle {
    let showsOwnIcon: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: TaptionPopupMetrics.rowSpacing) {
            if showsOwnIcon {
                configuration.icon
                    .font(.system(size: TaptionPopupMetrics.iconSlotWidth, weight: .semibold))
                    .frame(width: TaptionPopupMetrics.iconSlotWidth)
                    .accessibilityHidden(true)
            }
            configuration.title
        }
    }
}

private struct TaptionPopupMenuMessageStyle: ViewModifier {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    func body(content: Content) -> some View {
        content
            .taptionPopupTextStyle(.body, palette: editorInterfaceSettings.palette)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
