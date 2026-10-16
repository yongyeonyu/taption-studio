import SwiftUI

/// A collapsed reference of every finger gesture of the touch widget, so a
/// reader can compare "one finger, two fingers, three fingers" side by side.
/// The current step's gesture is marked. Titles and notes come from the same
/// localized keys as the animations.
struct HelpGestureReferenceSection: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize

    let currentSpecID: String
    let copy: HelpGuideCopy

    @State private var isExpanded = false

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "list.bullet.rectangle")
                        .foregroundStyle(palette.accentPrimary)
                        .accessibilityHidden(true)
                    Text(copy.text("help.guidebook.gesture.ui.reference.header") ?? "")
                        .font(.system(size: bodySize, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: metaSize, weight: .bold))
                        .foregroundStyle(palette.secondaryText)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(Text(copy.text(isExpanded ? "help.guidebook.gesture.ui.on" : "help.guidebook.gesture.ui.off") ?? ""))
            .accessibilityIdentifier("button.help.gesture.reference.toggle")

            if isExpanded {
                ForEach(HelpGestureSpecCatalog.fingerGestures) { spec in
                    row(spec)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("panel.help.gesture.reference")
    }

    private func row(_ spec: HelpGestureSpec) -> some View {
        let isCurrent = spec.id == currentSpecID
        let title = copy.text(spec.titleKey) ?? ""
        let fingers = HelpGestureAnimationText.fingersText(spec, copy: copy)
        return HStack(alignment: .top, spacing: 10) {
            Text(verbatim: String(spec.maximumFingerCount))
                .font(.system(size: metaSize, weight: .bold, design: .rounded))
                .foregroundStyle(isCurrent ? palette.accentOnPrimary : palette.primaryText)
                .frame(width: 26, height: 26)
                .background(Circle().fill(isCurrent ? palette.accentPrimary : palette.subtleControlFill))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: bodySize, weight: .semibold))
                    .foregroundStyle(isCurrent ? palette.accentPrimary : palette.primaryText)
                if let note = copy.text(spec.noteKey) {
                    Text(note)
                        .font(.system(size: metaSize))
                        .foregroundStyle(palette.chromeInk(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title), \(fingers)"))
        .accessibilityValue(Text(copy.text(spec.noteKey) ?? ""))
        .accessibilityIdentifier("row.help.gesture.reference.\(spec.id)")
    }
}
