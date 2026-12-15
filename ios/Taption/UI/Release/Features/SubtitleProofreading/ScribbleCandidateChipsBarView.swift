import SwiftUI

/// Compact floating chip bar shown after an Apple Pencil Scribble pause
/// (`SCRCHP1215`, `FEAT-031` Phase 3 Step 1). Shows 1–3 candidate chips and an
/// icon-only dismiss control; tapping a chip applies one Undo-backed replacement.
struct ScribbleCandidateChipsBarView: View {
    let session: ScribbleCandidateChipsSession
    let maxWidth: CGFloat
    let onSelectChip: (String) -> Void
    let onDismiss: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let palette = editorInterfaceSettings.palette
        HStack(spacing: 6) {
            ForEach(Array(session.chips.enumerated()), id: \.offset) { index, chip in
                Button {
                    onSelectChip(chip)
                } label: {
                    Text(verbatim: chip)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.badgeBackground)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(palette.chromeInk(0.14), lineWidth: 0.75)
                                )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.scribble_candidate_chip.\(index)")
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.chromeInk(0.75))
                    .frame(width: 32, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(appUILocalization.text(AppUIStrings.subtitleProofreadingCloseTitle))
            .accessibilityIdentifier("button.scribble_candidate_chips.close")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: maxWidth, alignment: .leading)
        .background(
            Capsule(style: .continuous)
                .fill(palette.floatingPopupSurface)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(palette.chromeInk(0.16), lineWidth: 0.75)
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) {
            onDismiss()
        }
        .accessibilityIdentifier("bar.scribble_candidate_chips")
    }
}
