import SwiftUI

// Touch-widget chapter pages beyond the single gestures (HLPTW1029A): the
// widget map, the one-page summary and the "not like this" comparisons. All
// drawing comes from the gesture specs; these views own no gesture numbers.

/// A small looping animation of one gesture spec, without controls. Reduce
/// Motion shows the last phase's key frame.
struct HelpGestureLoopThumbnail: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isOnScreen = false

    let spec: HelpGestureSpec
    let copy: HelpGuideCopy
    /// Draws a hand on the touches, for a preview read without any other text.
    var showsHand = false

    /// The hand hangs from the touch nearest the stage's bottom right, its fingertip
    /// (the top left of `hand.point.up.left.fill`) on that finger's ring, so it covers
    /// none of the numbered finger circles the renderer drew: one finger keeps its
    /// number, two and three read their order from the circles while the hand still
    /// says a hand makes them.
    private func drawHand(_ frame: HelpGestureFrame, in context: inout GraphicsContext, size: CGSize) {
        guard showsHand, !frame.fingers.isEmpty else { return }
        let scale = size.width / spec.stage.width
        let anchorFinger = frame.fingers.max { ($0.point.x + $0.point.y) < ($1.point.x + $1.point.y) } ?? frame.fingers[0]
        let touch = CGPoint(x: anchorFinger.point.x * scale, y: anchorFinger.point.y * scale)
        // The renderer's finger ring: radius 15 plus its 2.5 pt stroke.
        let ringRadius: CGFloat = 16.25
        let side = min(size.width * 0.16, 30)
        let fingertip = CGPoint(
            x: touch.x + ringRadius * CGFloat(0.5).squareRoot(),
            y: touch.y + ringRadius * CGFloat(0.5).squareRoot()
        )
        let hand = context.resolve(
            Text(Image(systemName: "hand.point.up.left.fill"))
                .font(.system(size: side))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        )
        context.draw(
            hand,
            at: CGPoint(x: min(fingertip.x, size.width - side), y: min(fingertip.y, size.height - side)),
            anchor: .topLeading
        )
    }

    var body: some View {
        let renderer = HelpGestureSceneRenderer(
            spec: spec,
            palette: editorInterfaceSettings.palette,
            units: HelpGestureRenderUnits(
                points: copy.text("help.guidebook.gesture.ui.unit.points") ?? "",
                seconds: copy.text("help.guidebook.gesture.ui.unit.seconds") ?? ""
            )
        )
        Group {
            if reduceMotion {
                Canvas { context, size in
                    var drawing = context
                    renderer.draw(spec.frame(at: spec.phases.last?.keyTime ?? 0), in: &drawing, size: size)
                }
            } else {
                // Paused off screen and while the app is inactive, as the full player is:
                // the summary page keeps about twenty of these alive at once.
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !(isOnScreen && scenePhase == .active))) { timeline in
                    Canvas { context, size in
                        var drawing = context
                        let loop = max(spec.duration, 0.1)
                        let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: loop)
                        let frame = spec.frame(at: time)
                        renderer.draw(frame, in: &drawing, size: size)
                        drawHand(frame, in: &drawing, size: size)
                    }
                }
            }
        }
        .aspectRatio(spec.stage.width / spec.stage.height, contentMode: .fit)
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .accessibilityHidden(true)
    }
}

/// The touch widget drawn as three areas; each opens the pages for that area.
struct HelpWidgetMapView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize

    let copy: HelpGuideCopy
    let onOpen: (String) -> Void

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private struct Area: Identifiable {
        let id: String
        let labelKey: String
        let pageID: String
        let count: Int
    }

    private var handleArea: Area {
        Area(id: "handle", labelKey: "help.focused.map.handle", pageID: HelpGestureSpecCatalog.handleDragID, count: 1)
    }

    private var trackpadArea: Area {
        let pages = HelpFocusedCatalog.pages(in: .trackpad)
        return Area(id: "trackpad", labelKey: "help.focused.map.trackpad", pageID: pages.first?.id ?? "", count: pages.count)
    }

    private var buttonsArea: Area {
        let pages = HelpFocusedCatalog.pages(in: .buttons)
        return Area(id: "buttons", labelKey: "help.focused.map.buttons", pageID: pages.first?.id ?? "", count: pages.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
            Text(copy.text("help.focused.map.hint") ?? "")
                .font(.system(size: bodySize))
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: TaptionDesignMetrics.compactSpacing) {
                area(handleArea, height: 64) {
                    ZStack {
                        Capsule().fill(palette.panelBackground).frame(height: 18)
                        Rectangle().fill(palette.accentPrimary).frame(width: 2)
                        Circle().fill(palette.accentPrimary).frame(width: 18, height: 18)
                    }
                    .padding(.horizontal, TaptionDesignMetrics.largeSpacing)
                }
                area(trackpadArea, height: 150) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(palette.touchWidgetBase)
                        .overlay(
                            Image(systemName: "hand.point.up.left")
                                .font(.system(size: 30))
                                .foregroundStyle(palette.secondaryText)
                        )
                        .padding(TaptionDesignMetrics.compactSpacing)
                }
                area(buttonsArea, height: 72) {
                    HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                        ForEach(["chevron.left.2", "chevron.left", "play.fill", "chevron.right", "chevron.right.2", "scissors", "eraser"], id: \.self) { name in
                            Image(systemName: name)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                                .frame(width: 34, height: 34)
                                .background(RoundedRectangle(cornerRadius: 8).fill(palette.subtleControlFill))
                        }
                    }
                }
            }
            .padding(TaptionDesignMetrics.compactSpacing)
            .background(RoundedRectangle(cornerRadius: 16).fill(palette.panelBackgroundAlt))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(palette.touchWidgetBorder, lineWidth: 1))
        }
    }

    private func area<Content: View>(_ area: Area, height: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        let label = copy.text(area.labelKey) ?? ""
        return Button {
            onOpen(area.pageID)
        } label: {
            ZStack(alignment: .topLeading) {
                content()
                    .frame(maxWidth: .infinity, minHeight: height)
                HStack(spacing: 4) {
                    Text(label)
                        .font(.system(size: metaSize, weight: .semibold))
                    Text(verbatim: "\(area.count)")
                        .font(TaptionTypographyMetrics.timecodeFont(size: metaSize, weight: .semibold))
                    Image(systemName: "chevron.right")
                        .font(.system(size: metaSize, weight: .semibold))
                }
                .foregroundStyle(palette.accentOnPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentPrimary))
                .padding(6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("button.help.focused.map.\(area.id)")
    }
}

/// Every gesture as a small loop; a tile opens its page.
struct HelpGestureSummaryView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var metaSize = TaptionTypographyMetrics.metadataFontSize

    let copy: HelpGuideCopy
    let onOpen: (String) -> Void

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        let pages = HelpFocusedCatalog.pages(in: .trackpad) + HelpFocusedCatalog.pages(in: .buttons)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: TaptionDesignMetrics.compactSpacing)], spacing: TaptionDesignMetrics.compactSpacing) {
            ForEach(pages) { page in
                if let spec = HelpGestureSpecCatalog.spec(for: page.id) {
                    Button {
                        onOpen(page.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HelpGestureLoopThumbnail(spec: spec, copy: copy)
                            Text(copy.text(page.titleKey) ?? page.id)
                                .font(.system(size: metaSize, weight: .semibold))
                                .foregroundStyle(palette.primaryText)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 10).fill(palette.subtleControlFill))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("button.help.focused.summary.\(page.id)")
                }
            }
        }
    }
}

/// A mistake played next to the correct gesture.
struct HelpGestureMistakeView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize

    let mistake: HelpGestureMistake
    let copy: HelpGuideCopy

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
            label("xmark.octagon.fill", key: "help.focused.mistake.wrong", color: palette.destructiveAccent)
            HelpGestureAnimationView(spec: mistake.spec, copy: copy, offersTryIt: false)
            if let correct = HelpGestureSpecCatalog.spec(for: mistake.correctSpecID) {
                label("checkmark.circle.fill", key: "help.focused.mistake.right", color: palette.accentPrimary)
                HelpGestureAnimationView(spec: correct, copy: copy, offersTryIt: false)
            }
        }
    }

    private func label(_ symbol: String, key: String, color: Color) -> some View {
        Label(copy.text(key) ?? "", systemImage: symbol)
            .font(.system(size: bodySize, weight: .semibold))
            .foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}
