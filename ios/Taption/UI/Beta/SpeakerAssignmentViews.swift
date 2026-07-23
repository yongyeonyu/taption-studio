import SwiftUI

struct SpeakerChipView: View {
    let speaker: String?
    var compact = false
    var isActive = false
    let action: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let slot = SpeakerPresentation.slot(for: speaker)
        Button(action: action) {
            HStack(spacing: compact ? 3 : 5) {
                Circle()
                    .fill(SpeakerPalette.color(hex: slot.colorHex))
                    .frame(width: compact ? 6 : 7, height: compact ? 6 : 7)
                Text(
                    compact
                        ? slot.shortLabel
                        : appUILocalization.text(slot.name)
                )
                    .font(.system(size: compact ? 9 : 11, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(SpeakerPalette.color(hex: slot.colorHex))
            .padding(.horizontal, compact ? 5 : 7)
            .frame(height: compact ? 20 : 22)
            .background(SpeakerPalette.color(hex: slot.colorHex).opacity(isActive ? 0.18 : 0.10))
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(SpeakerPalette.color(hex: slot.colorHex).opacity(isActive ? 0.92 : 0.58), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.text(
                "Assign \(appUILocalization.text(slot.name))"
            )
        )
        .accessibilityIdentifier("button.speaker_assign.\(slot.id)")
    }
}

struct SpeakerLineAssignmentChipView: View {
    let lineIndex: Int
    let speaker: String?
    var compact = false
    var isActive = false
    let action: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let slot = SpeakerPresentation.slotIfKnown(for: speaker)
        let accentColor = slot.map { SpeakerPalette.color(hex: $0.colorHex) } ?? Color.white.opacity(0.42)
        let label = slot?.shortLabel
            ?? appUILocalization.text(SpeakerPresentation.noneLabel)

        Button(action: action) {
            HStack(spacing: compact ? 3 : 5) {
                Text("\(lineIndex + 1)")
                    .font(.system(size: compact ? 8 : 10, weight: .black, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.54))

                Circle()
                    .fill(slot == nil ? Color.clear : accentColor)
                    .frame(width: compact ? 6 : 7, height: compact ? 6 : 7)
                    .overlay(
                        Circle()
                            .stroke(accentColor.opacity(slot == nil ? 0.84 : 0.92), style: StrokeStyle(lineWidth: 1, dash: slot == nil ? [2, 1] : []))
                    )

                Text(label)
                    .font(.system(size: compact ? 8 : 10, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(slot == nil ? Color.white.opacity(0.72) : accentColor)
            .padding(.horizontal, compact ? 5 : 7)
            .frame(height: compact ? 20 : 22)
            .background((slot == nil ? Color.white : accentColor).opacity(isActive ? 0.16 : 0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke((slot == nil ? Color.white : accentColor).opacity(isActive ? 0.9 : 0.48), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.text(
                "Assign line \(lineIndex + 1) \(slot.map { appUILocalization.text($0.name) } ?? appUILocalization.text(SpeakerPresentation.noneLabel))"
            )
        )
        .accessibilityIdentifier("button.speaker_assign.line.\(lineIndex).\(slot?.id ?? "none")")
    }
}

struct SpeakerLineAssignmentIconView: View {
    let lineIndex: Int
    let speaker: String?
    var isActive = false
    var iconWidth: CGFloat
    var lineHeight: CGFloat
    let action: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let slot = SpeakerPresentation.slotIfKnown(for: speaker)
        let accentColor = slot.map { SpeakerPalette.color(hex: $0.colorHex) } ?? Color.white.opacity(0.46)
        let iconLabel = slot?.shortLabel ?? "--"

        Button(action: action) {
            Text(iconLabel)
                .font(.system(size: max(8, min(11, iconWidth * 0.36)), weight: .black, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundStyle(slot == nil ? Color.white.opacity(0.58) : accentColor)
                .frame(width: iconWidth, height: max(16, lineHeight - 3), alignment: .center)
                .background((slot == nil ? Color.white : accentColor).opacity(isActive ? 0.18 : 0.10))
                .overlay {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(
                            accentColor.opacity(isActive ? 0.92 : 0.54),
                            style: StrokeStyle(lineWidth: isActive ? 1.25 : 1, dash: slot == nil ? [3, 2] : [])
                        )
                }
                .frame(width: iconWidth, height: lineHeight, alignment: .center)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.text(
                "Assign line \(lineIndex + 1) \(slot.map { appUILocalization.text($0.name) } ?? appUILocalization.text(SpeakerPresentation.noneLabel))"
            )
        )
        .accessibilityIdentifier("button.speaker_assign.icon.\(lineIndex).\(slot?.id ?? "none")")
    }
}

struct SpeakerColorLaneView: View {
    let speaker: String?
    var isActive = false
    let action: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let slot = SpeakerPresentation.slot(for: speaker)
        Button(action: action) {
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(SpeakerPalette.color(hex: slot.colorHex).opacity(isActive ? 0.26 : 0.16))
                Rectangle()
                    .fill(SpeakerPalette.color(hex: slot.colorHex))
                    .frame(width: 3)
                Text(appUILocalization.text(slot.name))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(SpeakerPalette.color(hex: slot.colorHex).opacity(0.96))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.leading, 8)
                    .padding(.trailing, 6)
            }
            .overlay(Rectangle().stroke(Color.white.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.text(
                "Assign \(appUILocalization.text(slot.name))"
            )
        )
        .accessibilityIdentifier("lane.speaker_assign.\(slot.id)")
    }
}

enum SpeakerPalette {
    static func color(hex: String) -> Color {
        var raw = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("#") {
            raw.removeFirst()
        }
        guard raw.count == 6, let value = Int(raw, radix: 16) else {
            return Color.gray
        }
        let red = Double((value >> 16) & 0xff) / 255.0
        let green = Double((value >> 8) & 0xff) / 255.0
        let blue = Double(value & 0xff) / 255.0
        return Color(red: red, green: green, blue: blue)
    }
}
