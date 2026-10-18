import SwiftUI
import UIKit

/// The before/after screenshot with native numbered callouts.
///
/// Screenshots carry no text: callouts are drawn here from normalized (0...1)
/// coordinates. A missing image draws a wireframe placeholder, and the callouts
/// are still placed on it so the page layout can be reviewed before capture.
struct HelpGuideImageAreaView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var labelSize = TaptionTypographyMetrics.buttonFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 44

    let step: HelpGuideStep
    let stepTitle: String
    let copy: HelpGuideCopy
    @Binding var showsAfter: Bool
    @Binding var autoFlips: Bool

    /// Shape of the wireframe shown while no screenshot exists.
    static let placeholderAspectRatio: CGFloat = 1.6
    static let autoFlipSeconds: Double = 1.6

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var currentImageName: String? {
        showsAfter ? step.afterImage : step.beforeImage
    }

    private var currentImage: UIImage? {
        currentImageName.flatMap { UIImage(named: $0) }
    }

    /// Auto flip needs two real frames to alternate between.
    private var canAutoFlip: Bool {
        step.beforeImage.flatMap { UIImage(named: $0) } != nil
            && step.afterImage.flatMap { UIImage(named: $0) } != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            controls
            picture
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: autoFlips && canAutoFlip) {
            guard autoFlips, canAutoFlip else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.autoFlipSeconds))
                if Task.isCancelled { break }
                showsAfter.toggle()
            }
        }
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: TaptionDesignMetrics.compactSpacing) {
            HStack(spacing: 0) {
                frameButton(
                    title: copy.text("help.guidebook.before") ?? "",
                    isAfter: false,
                    identifier: "button.help.guide.before"
                )
                frameButton(
                    title: copy.text("help.guidebook.after") ?? "",
                    isAfter: true,
                    identifier: "button.help.guide.after"
                )
            }
            .background(palette.subtleControlFill)
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
                    .stroke(palette.border, lineWidth: TaptionDesignMetrics.standardBorderWidth)
            )

            Spacer(minLength: 0)

            if canAutoFlip, !reduceMotion {
                Toggle(isOn: $autoFlips) {
                    Text(copy.text("help.guidebook.auto") ?? "")
                        .font(.system(size: labelSize, weight: .semibold))
                        .foregroundStyle(palette.chromeInk(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(.taptionStandard)
                .tint(palette.accentPrimary)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("toggle.help.guide.autoflip")
            }
        }
    }

    private func frameButton(title: String, isAfter: Bool, identifier: String) -> some View {
        let selected = showsAfter == isAfter
        return Button {
            autoFlips = false
            showsAfter = isAfter
        } label: {
            Text(title)
                .font(.system(size: labelSize, weight: selected ? .bold : .semibold))
                .foregroundStyle(selected ? palette.accentOnPrimary : palette.chromeInk(0.8))
                .padding(.horizontal, 14)
                .frame(minHeight: minimumHit)
                .background(selected ? palette.accentPrimary : Color.clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    // MARK: Picture

    private var picture: some View {
        let image = currentImage
        let aspect: CGFloat = image.map { $0.size.height > 0 ? $0.size.width / $0.size.height : Self.placeholderAspectRatio }
            ?? Self.placeholderAspectRatio
        return ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(calloutLayer)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(palette.cardBorder, lineWidth: TaptionDesignMetrics.standardBorderWidth)
        )
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: showsAfter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(imageAccessibilityLabel))
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier(showsAfter ? "image.help.guide.after" : "image.help.guide.before")
    }

    private var imageAccessibilityLabel: String {
        let key = showsAfter
            ? "help.guidebook.image.after.a11y"
            : "help.guidebook.image.before.a11y"
        return copy.text(key, replacements: ["{title}": stepTitle]) ?? stepTitle
    }

    private var calloutLayer: some View {
        GeometryReader { proxy in
            ForEach(step.callouts.filter { $0.isShown(afterAction: showsAfter) }, id: \.number) { callout in
                HelpGuideCalloutBadge(number: callout.number)
                    .position(
                        x: min(max(proxy.size.width * callout.x, 14), max(proxy.size.width - 14, 14)),
                        y: min(max(proxy.size.height * callout.y, 14), max(proxy.size.height - 14, 14))
                    )
            }
        }
    }

    /// Wireframe of the editor: preview on top, timeline strips below, a
    /// transport row at the bottom. Drawn, never an image, so it carries no
    /// text and cannot be mistaken for a real capture.
    private var placeholder: some View {
        ZStack {
            palette.chromeWash(0.04)
            Canvas { context, size in
                let line = palette.chromeInk(0.22)
                let faint = palette.chromeInk(0.12)
                let inset: CGFloat = 12
                let preview = CGRect(
                    x: size.width * 0.12, y: inset,
                    width: size.width * 0.76, height: size.height * 0.42
                )
                context.stroke(Path(roundedRect: preview, cornerRadius: 6), with: .color(line), lineWidth: 1.5)
                for index in 0..<3 {
                    let y = size.height * (0.56 + 0.1 * CGFloat(index))
                    let strip = CGRect(
                        x: inset, y: y,
                        width: size.width - inset * 2, height: size.height * 0.07
                    )
                    context.fill(Path(roundedRect: strip, cornerRadius: 4), with: .color(faint))
                }
                var playhead = Path()
                let playheadX = size.width * 0.5
                playhead.move(to: CGPoint(x: playheadX, y: size.height * 0.52))
                playhead.addLine(to: CGPoint(x: playheadX, y: size.height * 0.88))
                context.stroke(playhead, with: .color(palette.accentPrimary.opacity(0.8)), lineWidth: 2)
                let transport = CGRect(
                    x: size.width * 0.3, y: size.height - inset - size.height * 0.05,
                    width: size.width * 0.4, height: size.height * 0.05
                )
                context.fill(Path(roundedRect: transport, cornerRadius: 4), with: .color(faint))
            }
            VStack(spacing: 6) {
                Image(systemName: "photo")
                    .font(.system(size: labelSize + 4, weight: .medium))
                Text(copy.text("help.guidebook.screen.pending") ?? "")
                    .font(.system(size: labelSize, weight: .medium))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(palette.chromeInk(0.45))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 40)
            .padding(8)
        }
    }
}
