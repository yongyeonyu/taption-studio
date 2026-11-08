import SwiftUI
import TaptionBottomMenuKit

/// IPHNUX1107: the iPhone editor's top bar, like VLLO / CapCut: Home and the
/// project name on the left; undo, redo, save and the emphasised export on the
/// right. Icon-only (AGENTS.md); each button's meaning is its accessibility
/// label. It floats over the top of the preview where the old rail sat.
struct PhoneEditorTopBarView: View {
    let title: String
    let canUndo: Bool
    let canRedo: Bool
    /// Unsaved changes turn Save red (PHNCHR1105 rule, kept).
    let hasUnsavedChanges: Bool
    let onAction: (PhoneTopBarActionID) -> Void
    var onTitle: (() -> Void)? = nil

    static let height: CGFloat = 44

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        HStack(spacing: 2) {
            iconButton(.home)
            titleView
                .frame(maxWidth: .infinity, alignment: .leading)
            // IPHNUX1107: the iPhone key column no longer has undo/redo, so the
            // history tour step points here.
            iconButton(.undo, isEnabled: canUndo)
                .helpCoreTutorialAnchor(.specialUndo)
            iconButton(.redo, isEnabled: canRedo)
                .helpCoreTutorialAnchor(.specialRedo)
            iconButton(.save, tint: hasUnsavedChanges ? BottomMenuSavePresentation.dirtyColor() : nil)
            exportButton
        }
        .padding(.horizontal, 6)
        .frame(height: Self.height)
        .background(palette.topMenuBarBackground.allowsHitTesting(false))
        // The video stage owns window-level tap recognizers by geometry; the
        // bar opts out so a tap on it never reaches the video underneath.
        .background(VideoSurfaceControlExclusion())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bar.phone.top")
    }

    private var titleView: some View {
        Button {
            onTitle?()
        } label: {
            Text(verbatim: title)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(palette.chromeInk(0.92))
                .padding(.horizontal, 4)
                .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(onTitle == nil)
        .accessibilityLabel(title)
        .accessibilityHint(appUILocalization.text("Shows the video details."))
        .accessibilityIdentifier("label.phone.top.title")
    }

    private func iconButton(
        _ action: PhoneTopBarActionID,
        isEnabled: Bool = true,
        tint: Color? = nil
    ) -> some View {
        Button {
            onAction(action)
        } label: {
            Image(systemName: PhoneToolDockPresentation.icon(for: action))
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(tint ?? palette.chromeInk(0.92))
                .opacity(isEnabled ? 1 : 0.38)
                .frame(width: 40, height: TaptionControlMetrics.minimumTouchTargetHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(appUILocalization.text(PhoneToolDockPresentation.label(for: action)))
        .accessibilityIdentifier(PhoneToolCatalog.accessibilityID(for: action))
    }

    private var exportButton: some View {
        Button {
            onAction(.export)
        } label: {
            Image(systemName: PhoneToolDockPresentation.icon(for: .export))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(palette.accentOnPrimary)
                .frame(width: 44, height: 30)
                .background(Capsule(style: .continuous).fill(palette.accentPrimary))
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appUILocalization.text(PhoneToolDockPresentation.label(for: .export)))
        .accessibilityIdentifier(PhoneToolCatalog.accessibilityID(for: .export))
        .padding(.leading, 4)
    }
}
