import SwiftUI

/// Phase 3 (A4): renders the user-configured special buttons as a compact rail
/// and dispatches taps through the shared `SpecialButtonActionHandlers`. The
/// placement list comes from `EditorInterfaceSettings.specialButtonPlacements`;
/// the rail is data-driven so adding a catalog case needs no view change.
struct SpecialButtonRailView: View {
    let placements: [SpecialButtonCatalog]
    let handlers: SpecialButtonActionHandlers
    /// Optional per-button enablement (defaults to always enabled).
    var isEnabled: (SpecialButtonCatalog) -> Bool = { _ in true }
    var buttonSize: CGFloat = 34
    var spacing: CGFloat = 8

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.fixed(buttonSize), spacing: spacing),
            count: SpecialButtonCatalog.placementColumnCount
        )
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: spacing) {
            ForEach(placements) { button in
                SpecialButtonCell(
                    button: button,
                    size: buttonSize,
                    isEnabled: isEnabled(button)
                ) { direction in
                    SpecialButtonActionDispatcher.dispatch(button, direction: direction, using: handlers)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.special.rail")
    }
}

/// A single placed special button. Directional buttons render a paired
/// backward/forward control; single buttons render one tap target.
struct SpecialButtonCell: View {
    let button: SpecialButtonCatalog
    let size: CGFloat
    let isEnabled: Bool
    let onActivate: (SpecialButtonDirection) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var tintColor: Color {
        if editorInterfaceSettings.whiteModeEnabled {
            return editorInterfaceSettings.palette.primaryText
        }
        if let tint = ScissorsTintPolicy.tint(for: button.tintRole) {
            return ScissorsTintPolicy.color(for: tint)
        }
        return editorInterfaceSettings.palette.accentPrimary
    }

    var body: some View {
        Group {
            switch button.activation {
            case .single:
                singleButton
            case .directional:
                directionalButton
            }
        }
        .frame(width: size, height: size)
        .opacity(isEnabled ? 1 : 0.35)
        .disabled(!isEnabled)
        .accessibilityIdentifier(button.accessibilityIdentifier)
        .accessibilityLabel(Text(button.fallbackLabel))
    }

    private var singleButton: some View {
        Button {
            onActivate(.forward)
        } label: {
            glyphLabel(symbol: button.primarySymbolName, glyph: button.textGlyph)
        }
        .buttonStyle(.plain)
    }

    private var directionalButton: some View {
        HStack(spacing: 0) {
            Button {
                onActivate(.backward)
            } label: {
                glyphLabel(symbol: button.reverseSymbolName, glyph: nil)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(button.accessibilityIdentifier + ".backward")

            Button {
                onActivate(.forward)
            } label: {
                glyphLabel(symbol: button.primarySymbolName, glyph: button.textGlyph)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(button.accessibilityIdentifier + ".forward")
        }
    }

    @ViewBuilder
    private func glyphLabel(symbol: String?, glyph: String?) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(editorInterfaceSettings.palette.subtleControlFill)
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(tintColor)
            } else if let glyph {
                Text(glyph)
                    .font(.system(size: size * 0.40, weight: .bold))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(tintColor)
            }
        }
        .contentShape(Rectangle())
    }
}
