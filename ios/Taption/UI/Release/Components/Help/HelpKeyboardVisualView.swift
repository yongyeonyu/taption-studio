import SwiftUI

/// A drawn US ANSI keyboard that highlights the keys of the shown shortcuts.
/// Main keys are strong, modifier keys lighter; the combinations are listed as a
/// legend under the picture. Caps it cannot place degrade to the existing
/// key-cap row; with nothing placeable it draws nothing at all.
struct HelpKeyboardVisualView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize

    /// Key strings exactly as the catalog (and any remap) spells them.
    let keyStrings: [String]
    let copy: HelpGuideCopy

    /// Space between the keyboard body edge and the keys, in key units.
    private static let framePadding: CGFloat = 0.3

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var highlight: HelpKeyboardHighlight {
        HelpKeyboardHighlight.derive(fromKeyStrings: keyStrings)
    }

    var body: some View {
        let highlight = highlight
        if highlight.hasHighlight {
            VStack(alignment: .leading, spacing: 8) {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
                    let press = reduceMotion ? Press.held : Press(time: context.date.timeIntervalSinceReferenceDate)
                    Canvas { canvas, size in
                        draw(in: &canvas, size: size, highlight: highlight, press: press)
                    }
                    .aspectRatio(
                        (HelpKeyboardLayout.unitsWide + Self.framePadding * 2)
                            / (HelpKeyboardLayout.unitsHigh + Self.framePadding * 2),
                        contentMode: .fit
                    )
                    .frame(maxWidth: .infinity)
                }
                legend(for: highlight)
                if !highlight.unresolvedCaps.isEmpty {
                    HelpGuideKeyCapRowView(keys: highlight.unresolvedCaps)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(accessibilityText))
            .accessibilityIdentifier("panel.help.keyboard")
        }
    }

    private var accessibilityText: String {
        let keys = HelpKeyboardHighlight.spokenText(forKeyStrings: keyStrings)
        return copy.text("help.guidebook.keyboard.a11y", replacements: ["{keys}": keys]) ?? keys
    }

    // MARK: Press animation

    /// Modifiers go down first, then the main key taps, then everything lifts.
    private struct Press {
        let modifier: Double
        let main: Double

        static let held = Press(modifier: 1, main: 1)

        init(modifier: Double, main: Double) {
            self.modifier = modifier
            self.main = main
        }

        init(time: TimeInterval) {
            let cycle = 2.8
            let phase = time.truncatingRemainder(dividingBy: cycle)
            func ramp(_ from: Double, _ to: Double) -> Double {
                min(1, max(0, (phase - from) / (to - from)))
            }
            modifier = ramp(0, 0.2) * (1 - ramp(2.0, 2.2))
            main = ramp(0.55, 0.7) * (1 - ramp(1.5, 1.65))
        }
    }

    // MARK: Drawing

    private func draw(
        in context: inout GraphicsContext,
        size: CGSize,
        highlight: HelpKeyboardHighlight,
        press: Press
    ) {
        let unit = size.width / (HelpKeyboardLayout.unitsWide + Self.framePadding * 2)
        let body = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        context.fill(
            Path(roundedRect: body, cornerRadius: unit * 0.45),
            with: .linearGradient(
                Gradient(colors: [palette.panelBackgroundAlt, palette.touchWidgetBase]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: size.height)
            )
        )
        context.stroke(
            Path(roundedRect: body.insetBy(dx: 0.5, dy: 0.5), cornerRadius: unit * 0.45),
            with: .color(palette.touchWidgetBorder.opacity(0.7)),
            lineWidth: 1
        )
        let margin = unit * 0.1
        for cell in HelpKeyboardLayout.cells {
            let isMain = highlight.mainIdentities.contains(cell.identity)
            let isModifier = highlight.modifierIdentities.contains(cell.identity)
            let amount = isMain ? press.main : (isModifier ? press.modifier : 0)
            drawKey(
                cell, in: &context, unit: unit, margin: margin,
                role: isMain ? .main : (isModifier ? .modifier : .plain),
                pressed: amount
            )
        }
    }

    private enum KeyRole { case plain, main, modifier }

    private func drawKey(
        _ cell: HelpKeyboardCell,
        in context: inout GraphicsContext,
        unit: CGFloat,
        margin: CGFloat,
        role: KeyRole,
        pressed: Double
    ) {
        let dip = CGFloat(pressed) * unit * 0.07
        let outer = CGRect(
            x: (cell.rect.minX + Self.framePadding) * unit + margin,
            y: (cell.rect.minY + Self.framePadding) * unit + margin,
            width: cell.rect.width * unit - margin * 2,
            height: cell.rect.height * unit - margin * 2
        )
        let radius = unit * 0.14
        // Side/shadow of the cap.
        let base = outer.offsetBy(dx: 0, dy: unit * 0.06)
        context.fill(Path(roundedRect: base, cornerRadius: radius), with: .color(palette.border.opacity(0.4)))
        let face = outer.offsetBy(dx: 0, dy: dip)
        let fill: Color
        let ink: Color
        switch role {
        case .main:
            fill = palette.accentPrimary
            ink = palette.accentOnPrimary
        case .modifier:
            fill = palette.accentPrimary.opacity(0.38)
            ink = palette.primaryText
        case .plain:
            fill = palette.subtleControlFill
            ink = palette.secondaryText.opacity(0.85)
        }
        context.fill(Path(roundedRect: face, cornerRadius: radius), with: .color(fill))
        context.stroke(
            Path(roundedRect: face, cornerRadius: radius),
            with: .color(role == .plain ? palette.border.opacity(0.35) : palette.accentPrimary),
            lineWidth: role == .plain ? 0.8 : 1.4
        )
        if role == .main, pressed > 0.01 {
            context.stroke(
                Path(roundedRect: face.insetBy(dx: -unit * 0.08, dy: -unit * 0.08), cornerRadius: radius + unit * 0.06),
                with: .color(palette.accentPrimary.opacity(0.45 * pressed)),
                lineWidth: unit * 0.1
            )
        }
        guard !cell.legend.isEmpty else { return }
        let fontSize = unit * (cell.legend.count > 2 ? 0.30 : 0.42)
        context.draw(
            Text(verbatim: cell.legend)
                .font(.system(size: fontSize, weight: role == .plain ? .medium : .bold, design: .rounded))
                .foregroundColor(ink),
            at: CGPoint(x: face.midX, y: face.midY),
            anchor: .center
        )
    }

    // MARK: Legend

    private func legend(for highlight: HelpKeyboardHighlight) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                swatch(palette.accentPrimary, text: copy.text("help.guidebook.keyboard.main") ?? "")
                if !highlight.modifierIdentities.isEmpty {
                    swatch(palette.accentPrimary.opacity(0.38), text: copy.text("help.guidebook.keyboard.modifier") ?? "")
                }
            }
            HelpGuideFlowLayout(spacing: 8, lineSpacing: 6) {
                ForEach(Array(highlight.combos.enumerated()), id: \.offset) { _, combo in
                    comboChip(combo)
                }
            }
        }
    }

    private func swatch(_ color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(color)
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(palette.accentPrimary, lineWidth: 1))
                .frame(width: 18, height: 14)
            Text(text)
                .font(.system(size: metaSize, weight: .semibold))
                .foregroundStyle(palette.chromeInk(0.8))
        }
    }

    private func comboChip(_ combo: HelpKeyboardCombo) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(combo.caps.enumerated()), id: \.offset) { index, cap in
                if index > 0 {
                    Text(verbatim: "+")
                        .font(.system(size: metaSize, weight: .semibold))
                        .foregroundStyle(palette.secondaryText)
                }
                let identity = HelpKeyboardKeyResolver.identity(forCap: cap)
                let isModifier = identity.map(HelpKeyboardKeyResolver.modifierIdentities.contains) ?? false
                let onlyModifiers = combo.identities.allSatisfy(HelpKeyboardKeyResolver.modifierIdentities.contains)
                let light = isModifier && !onlyModifiers
                Text(verbatim: cap)
                    .font(.system(size: metaSize + 1, weight: .bold, design: .rounded))
                    .foregroundStyle(light ? palette.primaryText : palette.accentOnPrimary)
                    .padding(.horizontal, 7)
                    .frame(minWidth: 26, minHeight: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(light ? palette.accentPrimary.opacity(0.38) : palette.accentPrimary)
                    )
            }
        }
    }
}
