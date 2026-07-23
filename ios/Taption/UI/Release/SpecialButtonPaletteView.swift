import CoreTransferable
import SwiftUI

/// Drag-and-drop transfer of a catalog identifier (its stable raw value).
extension SpecialButtonCatalog: Transferable {
    nonisolated static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(
            exporting: { $0.rawValue },
            importing: { raw in
                guard let value = SpecialButtonCatalog(rawValue: raw) else {
                    throw SpecialButtonCatalogTransferError.unknownIdentifier
                }
                return value
            }
        )
    }
}

enum SpecialButtonCatalogTransferError: Error {
    case unknownIdentifier
}

/// Phase 3 (A4/Q7): the palette that configures the special-button rail. The
/// top section is a fixed 2×3 slot grid (drop targets + reorder source); the
/// middle section is the remaining catalog (drag sources); the bottom section
/// maps keyboard shortcuts (Q7) onto the same catalog. All placement mutations
/// go through the pure `SpecialButtonPlacementEditor` and commit upward.
struct SpecialButtonPaletteView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    let keyBindings: [SpecialButtonKeyBinding]
    let onCommitPlacements: ([SpecialButtonCatalog]) -> Void
    var onAssignKeyBinding: (SpecialButtonCatalog, SpecialButtonKeyChord?) -> Void = { _, _ in }

    @State private var workingPlacements: [SpecialButtonCatalog]
    private let slotSize: CGFloat = 46

    init(
        placements: [SpecialButtonCatalog],
        keyBindings: [SpecialButtonKeyBinding],
        onCommitPlacements: @escaping ([SpecialButtonCatalog]) -> Void,
        onAssignKeyBinding: @escaping (SpecialButtonCatalog, SpecialButtonKeyChord?) -> Void = { _, _ in }
    ) {
        self.keyBindings = keyBindings
        self.onCommitPlacements = onCommitPlacements
        self.onAssignKeyBinding = onAssignKeyBinding
        _workingPlacements = State(initialValue: placements)
    }

    private var slotColumns: [GridItem] {
        Array(
            repeating: GridItem(.fixed(slotSize), spacing: 10),
            count: SpecialButtonCatalog.placementColumnCount
        )
    }

    private var availableColumns: [GridItem] {
        [GridItem(.adaptive(minimum: slotSize + 6), spacing: 10)]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                placedSection
                availableSection
                shortcutSection
            }
            .padding()
        }
        .accessibilityIdentifier("panel.special.palette")
    }

    // MARK: - Placed rail (2×3 slots)

    private var placedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(appUILocalization.text("Rail (drag to arrange)"))
                .font(.subheadline.weight(.semibold))
            LazyVGrid(columns: slotColumns, spacing: 10) {
                ForEach(0..<SpecialButtonCatalog.placementSlotCount, id: \.self) { index in
                    slotView(at: index)
                }
            }
        }
    }

    @ViewBuilder
    private func slotView(at index: Int) -> some View {
        let button = index < workingPlacements.count ? workingPlacements[index] : nil
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: button == nil ? [4] : []))
                .foregroundStyle(Color.secondary.opacity(0.5))
            if let button {
                catalogGlyph(for: button)
                    .draggable(button)
                    .overlay(alignment: .topTrailing) {
                        Button {
                            commit(SpecialButtonPlacementEditor.removing(button, from: workingPlacements))
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("button.special.remove.\(button.rawValue)")
                        .offset(x: 4, y: -4)
                    }
            } else {
                Image(systemName: "plus")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: slotSize, height: slotSize)
        .dropDestination(for: SpecialButtonCatalog.self) { items, _ in
            guard let dropped = items.first else { return false }
            commit(SpecialButtonPlacementEditor.placing(dropped, at: index, in: workingPlacements))
            return true
        }
        .accessibilityIdentifier("slot.special.\(index)")
    }

    // MARK: - Available catalog

    private var availableSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(appUILocalization.text("Buttons"))
                .font(.subheadline.weight(.semibold))
            let available = SpecialButtonPlacementEditor.available(given: workingPlacements)
            if available.isEmpty {
                Text(appUILocalization.text("All buttons are on the rail."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: availableColumns, spacing: 10) {
                    ForEach(available) { button in
                        catalogGlyph(for: button)
                            .frame(width: slotSize, height: slotSize)
                            .draggable(button)
                            .onTapGesture {
                                commit(SpecialButtonPlacementEditor.appending(button, to: workingPlacements))
                            }
                            .accessibilityIdentifier("catalog.special.\(button.rawValue)")
                    }
                }
            }
        }
        .dropDestination(for: SpecialButtonCatalog.self) { items, _ in
            // Dropping back onto the catalog removes the button from the rail.
            guard let dropped = items.first else { return false }
            commit(SpecialButtonPlacementEditor.removing(dropped, from: workingPlacements))
            return true
        }
    }

    // MARK: - Keyboard shortcuts (Q7)

    private var shortcutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(appUILocalization.text("Keyboard Shortcuts"))
                .font(.subheadline.weight(.semibold))
            ForEach(SpecialButtonCatalog.catalogOrder) { button in
                HStack {
                    catalogGlyph(for: button, size: 30)
                    Text(appUILocalization.text(button.fallbackLabel))
                        .font(.footnote)
                    Spacer()
                    Text(boundChord(for: button)?.displayString ?? "—")
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                    Menu {
                        if let suggested = button.suggestedKeyChord {
                            Button(appUILocalization.text("Use \(suggested.displayString)")) {
                                onAssignKeyBinding(button, suggested)
                            }
                        }
                        Button(appUILocalization.text("Clear"), role: .destructive) {
                            onAssignKeyBinding(button, nil)
                        }
                    } label: {
                        Image(systemName: "keyboard")
                    }
                    .accessibilityIdentifier("shortcut.special.\(button.rawValue)")
                }
            }
        }
    }

    private func boundChord(for button: SpecialButtonCatalog) -> SpecialButtonKeyChord? {
        keyBindings.first { $0.action == button }?.chord
    }

    // MARK: - Shared glyph

    @ViewBuilder
    private func catalogGlyph(for button: SpecialButtonCatalog, size: CGFloat? = nil) -> some View {
        let dimension = size ?? (slotSize - 8)
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.black.opacity(0.25))
            if let symbol = button.primarySymbolName {
                Image(systemName: symbol)
                    .font(.system(size: dimension * 0.5, weight: .semibold))
            } else if let glyph = button.textGlyph {
                Text(glyph)
                    .font(.system(size: dimension * 0.42, weight: .bold))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
        }
        .frame(width: dimension, height: dimension)
    }

    private func commit(_ placements: [SpecialButtonCatalog]) {
        let normalized = EditorInterfaceSettings.normalizedSpecialButtonPlacements(placements)
        workingPlacements = normalized
        onCommitPlacements(normalized)
    }
}
