import SwiftUI
import Combine
import UIKit

struct SubtitleEditorScrubTranscriptLayoutKey: Equatable {
    let subtitlesRevision: Int
    let panelWidthPixels: Int
    let textSizeStep: Int
    let hidesTimeTags: Bool
    /// Identifies which viewport index produced the row heights this surface
    /// snapshotted. Without it the surface kept the synchronous approximate
    /// heights forever, because the width-aware exact index installs
    /// asynchronously and moves no other field in this key — so scrolling and
    /// resting disagreed on row height.
    let viewportIndexGeneration: Int
    let visualState: SubtitleEditorScrubTranscriptVisualStateKey
}

typealias SubtitleEditorScrubTranscriptRowPresentationProvider =
    (SubtitleSegment) -> SubtitleEditorScrubTranscriptRowPresentation

struct SubtitleEditorScrubTranscriptSelectionAppearance {
    let fillColor: UIColor?
    let strokeColor: UIColor
}

struct SubtitleEditorScrubTranscriptSpeakerBadge {
    let label: String
    let color: UIColor
    let isAssigned: Bool
}

struct SubtitleEditorScrubTranscriptRowPresentation {
    let id: UUID
    let rowHeight: CGFloat
    let drawsSelectionChrome: Bool
    let panelBackgroundColor: UIColor
    let rowOverlayColor: UIColor?
    let selectionAppearance: SubtitleEditorScrubTranscriptSelectionAppearance
    let unselectedOverlapStrokeColor: UIColor?
    let startTimeText: String?
    let endTimeText: String?
    let showsTimeDivider: Bool
    let timeColumnWidth: CGFloat
    let timeTextColor: UIColor
    let timeBorderColor: UIColor
    let timeDividerColor: UIColor
    let textLines: [String]
    let textColor: UIColor
    let editLogText: String?
    let editLogColor: UIColor
    let fontSize: CGFloat
    let lineHeight: CGFloat
    let showsLowConfidenceUnderline: Bool
    let speakerBadges: [SubtitleEditorScrubTranscriptSpeakerBadge]
    let speakerLaneWidth: CGFloat
    let warningColor: UIColor?
    let markerColor: UIColor?
    let markerBadgeText: String?
    let deleteFillColor: UIColor
    let deleteBorderColor: UIColor
    let deleteSymbolColor: UIColor
    let gapPrimaryActionText: String?
    let gapSecondaryActionText: String?
    let gapActionTextColor: UIColor
}

/// Normal-mode timeline navigation uses a retained UIKit transcript instead of
/// swapping one synthetic row over a frozen list. UICollectionView keeps only
/// the surrounding rows resident, reuses/prefetches cells, and moves the whole
/// transcript to the next centered row. Its lightweight cells consume
/// precomputed text/time/speaker presentations and the shipping row metrics;
/// no SwiftUI host is created or diffed on a boundary frame.
struct SubtitleEditorScrubTranscriptView: UIViewRepresentable {
    let sourceName: String
    let subtitlesRevision: Int
    let subtitles: [SubtitleSegment]
    let layoutKey: SubtitleEditorScrubTranscriptLayoutKey
    let panelBackground: UIColor
    let rowPresentation:
        SubtitleEditorScrubTranscriptRowPresentationProvider

    func makeUIView(context: Context) -> SubtitleEditorScrubTranscriptHostView {
        let view = SubtitleEditorScrubTranscriptHostView()
        view.configure(
            sourceName: sourceName,
            subtitles: subtitles,
            layoutKey: layoutKey,
            panelBackground: panelBackground,
            rowPresentation: rowPresentation
        )
        return view
    }

    func updateUIView(
        _ view: SubtitleEditorScrubTranscriptHostView,
        context: Context
    ) {
        view.configure(
            sourceName: sourceName,
            subtitles: subtitles,
            layoutKey: layoutKey,
            panelBackground: panelBackground,
            rowPresentation: rowPresentation
        )
    }
}

@MainActor
private final class SubtitleEditorScrubTranscriptRowDrawingView: UIView {
    var presentation: SubtitleEditorScrubTranscriptRowPresentation? {
        didSet {
            isOpaque = presentation != nil
            setNeedsDisplay()
        }
    }
    var showsFocusChrome = false {
        didSet {
            guard oldValue != showsFocusChrome else { return }
            setNeedsDisplay()
        }
    }

    /// Gap between the trailing-lane controls. The shipping SwiftUI row lays
    /// its trailing controls out in an `HStack(spacing: 16)`; this surface
    /// must use the same gap or the icons shift sideways at handoff.
    private static let trailingLaneSpacing: CGFloat =
        SubtitleEditorRowTrailingLanePolicy.elementSpacing

    private static let warningImage = UIImage(
        systemName: "exclamationmark.triangle.fill",
        withConfiguration: UIImage.SymbolConfiguration(
            pointSize: SubtitleEditorRowWarningPresentation.iconPointSize,
            weight: .bold
        )
    )
    private static let markerImage = UIImage(
        systemName: TimelineMarker.iconSystemName,
        withConfiguration: UIImage.SymbolConfiguration(
            pointSize: 13,
            weight: .bold
        )
    )
    private static let deleteImage = UIImage(
        systemName: "xmark",
        withConfiguration: UIImage.SymbolConfiguration(
            pointSize: SubtitleEditorDeleteControlVisualContract.symbolSize,
            weight: .bold
        )
    )

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func draw(_ rect: CGRect) {
        guard let presentation,
              let context = UIGraphicsGetCurrentContext() else {
            return
        }
        context.saveGState()
        presentation.panelBackgroundColor.setFill()
        context.fill(rect)
        if let rowOverlayColor = presentation.rowOverlayColor {
            rowOverlayColor.setFill()
            // The shipping row's background stops short of the trailing
            // padding; filling the whole cell left a one-point band of
            // alternating fill that appeared only while scrubbing.
            context.fill(
                CGRect(
                    x: rect.minX,
                    y: rect.minY,
                    width: max(
                        0,
                        rect.width
                            - SubtitleEditorPanelLayoutMetrics
                                .rowContentTrailingPadding
                    ),
                    height: rect.height
                )
            )
        }

        let chromeFrame = SubtitleEditorScrubTranscriptFollowPolicy
            .selectionChromeFrame(
                in: rect
            )
        if showsFocusChrome && presentation.drawsSelectionChrome {
            presentation.selectionAppearance.fillColor?.setFill()
            if presentation.selectionAppearance.fillColor != nil {
                context.fill(chromeFrame)
            }
            stroke(
                chromeFrame,
                color: presentation.selectionAppearance.strokeColor,
                lineWidth:
                    SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth
            )
        } else if let overlapStroke =
                    presentation.unselectedOverlapStrokeColor {
            stroke(
                chromeFrame,
                color: overlapStroke,
                lineWidth:
                    SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth
            )
        }

        let contentLeading =
            SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding
        var contentX = contentLeading
        if presentation.timeColumnWidth > 0 {
            drawTimePair(
                presentation,
                in: CGRect(
                    x: contentX,
                    y: 0,
                    width: presentation.timeColumnWidth,
                    height: rect.height
                )
            )
            contentX += presentation.timeColumnWidth + 16
        }

        let textStackHeight =
            presentation.lineHeight
                * CGFloat(max(1, presentation.textLines.count))
            + SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
                * CGFloat(max(0, presentation.textLines.count - 1))
        let textStackY = max(0, (rect.height - textStackHeight) / 2)

        if presentation.speakerLaneWidth > 0 {
            drawSpeakerBadges(
                presentation,
                x: contentX,
                stackY: textStackY
            )
            contentX += presentation.speakerLaneWidth + 12
        }

        let deleteSize = SubtitleEditorDeleteControlVisualContract.hitTargetSize
        // Trailing lane geometry mirrors the shipping SwiftUI row: the delete
        // control's right edge sits at `W - rowContentTrailingPadding - 2`,
        // and every gap in the lane is the row HStack's 16pt spacing.
        let deleteFrame = CGRect(
            x: rect.maxX
                - SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding
                - 2
                - deleteSize,
            y: (rect.height - deleteSize) / 2,
            width: deleteSize,
            height: deleteSize
        )
        drawDeleteControl(
            presentation,
            in: deleteFrame,
            enabled: showsFocusChrome && presentation.drawsSelectionChrome
        )

        // Owner (07-29) 1-C — unified trailing lane, leading to trailing:
        // marker flag, warning triangle, source label, Del
        // (`SubtitleEditorRowTrailingLanePolicy.order`). The source label and
        // the warning slot are FIXED-width columns reserved on every row, so
        // the label starts on the same vertical line in every row and the
        // subtitle text keeps the whole remaining width. Before this change
        // this surface drew label → marker → warning → Del while the shipping
        // row drew the label inline right after the text, so a drag release
        // visibly jumped the label from right to left (B-3 mismatch #9b).
        var trailingX = deleteFrame.minX - Self.trailingLaneSpacing
        trailingX -= SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth
        if let editLogText = presentation.editLogText {
            drawTrailingText(
                editLogText,
                color: presentation.editLogColor,
                font: UIFont.systemFont(ofSize: 11, weight: .regular),
                in: CGRect(
                    x: trailingX,
                    y: 0,
                    width: SubtitleEditorPanelLayoutMetrics
                        .subtitleSourceLabelColumnWidth,
                    height: rect.height
                )
            )
        }
        trailingX -= Self.trailingLaneSpacing
        // The warning slot stays reserved even without a warning so the label
        // column cannot shift between a warned and an unwarned row.
        trailingX -= SubtitleEditorRowWarningPresentation.reservedWidth
        if let warningColor = presentation.warningColor {
            drawSymbol(
                Self.warningImage,
                color: warningColor,
                in: CGRect(
                    x: trailingX,
                    y: (rect.height - 14) / 2,
                    width: 14,
                    height: 14
                )
            )
        }
        trailingX -= Self.trailingLaneSpacing
        if let markerColor = presentation.markerColor {
            trailingX -= SubtitleEditorRowWarningPresentation.reservedWidth
            drawSymbol(
                Self.markerImage,
                color: markerColor,
                in: CGRect(
                    x: trailingX,
                    y: (rect.height - 14) / 2,
                    width: 14,
                    height: 14
                )
            )
            if let markerBadgeText = presentation.markerBadgeText {
                drawMarkerCount(
                    markerBadgeText,
                    color: markerColor,
                    origin: CGPoint(x: trailingX + 8, y: rect.midY - 11)
                )
            }
            trailingX -= Self.trailingLaneSpacing
        }

        if let primary = presentation.gapPrimaryActionText,
           let secondary = presentation.gapSecondaryActionText {
            drawGapActions(
                primary: primary,
                secondary: secondary,
                color: presentation.gapActionTextColor,
                borderColor: presentation.timeBorderColor,
                availableFrame: CGRect(
                    x: contentX,
                    y: 0,
                    width: max(0, trailingX - contentX),
                    height: rect.height
                )
            )
        } else {
            drawSubtitleText(
                presentation,
                frame: CGRect(
                    x: contentX,
                    y: textStackY,
                    width: max(0, trailingX - contentX),
                    height: textStackHeight
                )
            )
        }
        context.restoreGState()
    }

    private func drawTimePair(
        _ presentation: SubtitleEditorScrubTranscriptRowPresentation,
        in frame: CGRect
    ) {
        let pairHeight = min(
            max(22, presentation.fontSize * 1.82),
            max(0, frame.height - 4)
        )
        let pairFrame = CGRect(
            x: frame.minX,
            y: frame.midY - pairHeight / 2,
            width: frame.width,
            height: pairHeight
        )
        let pairPath = UIBezierPath(
            roundedRect: pairFrame,
            cornerRadius: 6
        )
        presentation.timeBorderColor.setStroke()
        pairPath.lineWidth = 0.8
        pairPath.stroke()

        let labels = [
            presentation.startTimeText,
            presentation.endTimeText
        ].compactMap { $0 }
        guard !labels.isEmpty else { return }
        let inset =
            SubtitleEditorPanelLayoutMetrics.timeTagPairHorizontalInset
        let dividerWidth: CGFloat = presentation.showsTimeDivider ? 0.8 : 0
        let spacing = SubtitleEditorPanelLayoutMetrics.timeTagCellSpacing
        let cellWidth = SubtitleEditorPanelLayoutMetrics.timeTagCellWidth(
            columnWidth: frame.width,
            visibleCellCount: labels.count,
            spacing: spacing,
            dividerWidth: dividerWidth
        )
        var x = pairFrame.minX + inset
        drawCenteredText(
            labels[0],
            color: presentation.timeTextColor,
            font: .monospacedSystemFont(
                ofSize: max(8, presentation.fontSize - 2),
                weight: .semibold
            ),
            in: CGRect(
                x: x,
                y: pairFrame.minY,
                width: cellWidth,
                height: pairFrame.height
            )
        )
        guard labels.count > 1 else { return }
        x += cellWidth + spacing / 2
        if presentation.showsTimeDivider {
            let dividerHeight = min(
                pairFrame.height - 2,
                max(22, presentation.fontSize * 1.82)
            )
            presentation.timeDividerColor.setFill()
            UIRectFill(
                CGRect(
                    x: x,
                    y: pairFrame.midY - dividerHeight / 2,
                    width: dividerWidth,
                    height: dividerHeight
                )
            )
            x += dividerWidth + spacing / 2
        } else {
            x += spacing
        }
        drawCenteredText(
            labels[1],
            color: presentation.timeTextColor,
            font: .monospacedSystemFont(
                ofSize: max(8, presentation.fontSize - 2),
                weight: .semibold
            ),
            in: CGRect(
                x: x,
                y: pairFrame.minY,
                width: cellWidth,
                height: pairFrame.height
            )
        )
    }

    private func drawSpeakerBadges(
        _ presentation: SubtitleEditorScrubTranscriptRowPresentation,
        x: CGFloat,
        stackY: CGFloat
    ) {
        let iconWidth = SubtitleEditorSpeakerLaneLayout.speakerIconWidth(
            fontSize: presentation.fontSize
        )
        for (index, badge) in presentation.speakerBadges.enumerated() {
            let lineY = stackY
                + CGFloat(index)
                    * (
                        presentation.lineHeight
                        + SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
                    )
            let badgeFrame = CGRect(
                x: x + (presentation.speakerLaneWidth - iconWidth) / 2,
                y: lineY + 1.5,
                width: iconWidth,
                height: max(16, presentation.lineHeight - 3)
            )
            let path = UIBezierPath(
                roundedRect: badgeFrame,
                cornerRadius: 3
            )
            // Fill: alpha replaced, matching the shipping row, which fills an
            // unassigned badge with plain white at this opacity rather than
            // with the badge tint.
            badge.color.withAlphaComponent(
                showsFocusChrome ? 0.18 : 0.10
            ).setFill()
            path.fill()
            // Multiplied, not replaced. The shipping row applies these as
            // SwiftUI `.opacity(_:)` on top of the badge color's own alpha, so
            // replacing it made unassigned badges (white at 0.46) draw far
            // brighter on this surface than on the shipping row.
            badge.color.withAlphaComponent(
                badge.color.cgColor.alpha * (showsFocusChrome ? 0.92 : 0.54)
            ).setStroke()
            path.lineWidth = showsFocusChrome ? 1.25 : 1
            if badge.isAssigned {
                path.stroke()
            } else {
                let dash: [CGFloat] = [3, 2]
                path.setLineDash(dash, count: dash.count, phase: 0)
                path.stroke()
            }
            drawCenteredText(
                badge.label,
                color: badge.isAssigned
                    ? badge.color
                    : UIColor(SpeakerPalette.unassignedGlyphColor),
                font: .monospacedSystemFont(
                    ofSize: max(8, min(11, iconWidth * 0.36)),
                    weight: .black
                ),
                in: badgeFrame
            )
        }
    }

    private func drawSubtitleText(
        _ presentation: SubtitleEditorScrubTranscriptRowPresentation,
        frame: CGRect
    ) {
        let font = UIFont.systemFont(
            ofSize: presentation.fontSize,
            weight: .regular
        )
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.lineBreakMode = .byTruncatingTail
        for (index, line) in presentation.textLines.enumerated() {
            let lineFrame = CGRect(
                x: frame.minX,
                y: frame.minY
                    + CGFloat(index)
                        * (
                            presentation.lineHeight
                            + SubtitleEditorPanelLayoutMetrics
                                .subtitleLineSpacing
                        )
                    + max(0, (presentation.lineHeight - font.lineHeight) / 2),
                width: frame.width,
                height: font.lineHeight
            )
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: presentation.textColor,
                .paragraphStyle: paragraph
            ]
            if presentation.showsLowConfidenceUnderline {
                attributes[.underlineStyle] =
                    NSUnderlineStyle.single.rawValue
                    | NSUnderlineStyle.patternDot.rawValue
                attributes[.underlineColor] = presentation.textColor
            }
            ((line.isEmpty ? " " : line) as NSString).draw(
                in: lineFrame,
                withAttributes: attributes
            )
        }
    }

    private func drawDeleteControl(
        _ presentation: SubtitleEditorScrubTranscriptRowPresentation,
        in frame: CGRect,
        enabled: Bool
    ) {
        let alpha: CGFloat = enabled ? 1 : 0.42
        let visualFrame =
            SubtitleEditorDeleteControlVisualContract.visualFrame(
                in: frame
            )
        let circle = UIBezierPath(ovalIn: visualFrame)
        // The shipping row applies the disabled alpha *on top of* the fill's
        // own opacity. Replacing the component instead made the enabled
        // control fully opaque here and translucent there.
        presentation.deleteFillColor
            .withAlphaComponent(presentation.deleteFillColor.cgColor.alpha * alpha)
            .setFill()
        circle.fill()
        if SubtitleEditorDeleteControlVisualContract.drawsBorder(
            isSelected: enabled
        ) {
            presentation.deleteBorderColor.setStroke()
            circle.lineWidth = 1
            circle.stroke()
        }
        let symbolSize = SubtitleEditorDeleteControlVisualContract.symbolSize
        drawSymbol(
            Self.deleteImage,
            color: presentation.deleteSymbolColor.withAlphaComponent(
                presentation.deleteSymbolColor.cgColor.alpha * alpha
            ),
            in: CGRect(
                x: visualFrame.midX - symbolSize / 2,
                y: visualFrame.midY - symbolSize / 2,
                width: symbolSize,
                height: symbolSize
            )
        )
    }

    private func drawGapActions(
        primary: String,
        secondary: String,
        color: UIColor,
        borderColor: UIColor,
        availableFrame: CGRect
    ) {
        let spacing: CGFloat = 8
        let buttonWidth = max(
            52,
            min(88, (availableFrame.width - spacing) / 2)
        )
        let totalWidth = buttonWidth * 2 + spacing
        var x = max(
            availableFrame.minX,
            availableFrame.maxX - totalWidth
        )
        for title in [primary, secondary] {
            let frame = CGRect(
                x: x,
                y: availableFrame.midY - 12,
                width: buttonWidth,
                height: 24
            )
            let path = UIBezierPath(
                roundedRect: frame,
                cornerRadius: 5
            )
            borderColor.setStroke()
            path.lineWidth = 1
            path.stroke()
            drawCenteredText(
                title,
                color: color.withAlphaComponent(
                    showsFocusChrome ? 1 : 0.55
                ),
                font: .systemFont(ofSize: 10, weight: .semibold),
                in: frame.insetBy(dx: 3, dy: 0)
            )
            x += buttonWidth + spacing
        }
    }

    private func drawMarkerCount(
        _ text: String,
        color: UIColor,
        origin: CGPoint
    ) {
        let frame = CGRect(
            x: origin.x,
            y: origin.y,
            width: 18,
            height: 13
        )
        let path = UIBezierPath(
            roundedRect: frame,
            cornerRadius: frame.height / 2
        )
        color.setFill()
        path.fill()
        drawCenteredText(
            text,
            color: .white,
            font: .systemFont(ofSize: 9, weight: .bold),
            in: frame
        )
    }

    private func drawCenteredText(
        _ text: String,
        color: UIColor,
        font: UIFont,
        in frame: CGRect
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        let drawFrame = CGRect(
            x: frame.minX,
            y: frame.midY - font.lineHeight / 2,
            width: frame.width,
            height: font.lineHeight
        )
        (text as NSString).draw(
            in: drawFrame,
            withAttributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraph
            ]
        )
    }

    /// Owner (07-29) 1-C: the source label is right-aligned inside its fixed
    /// trailing column on both surfaces.
    private func drawTrailingText(
        _ text: String,
        color: UIColor,
        font: UIFont,
        in frame: CGRect
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right
        paragraph.lineBreakMode = .byTruncatingTail
        let drawFrame = CGRect(
            x: frame.minX,
            y: frame.midY - font.lineHeight / 2,
            width: frame.width,
            height: font.lineHeight
        )
        (text as NSString).draw(
            in: drawFrame,
            withAttributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraph
            ]
        )
    }


    /// Draws `image` at its natural symbol size, centered inside the reserved
    /// column. `frame` is the column, not the glyph box: stretching the glyph
    /// to fill it made the scrub surface render warning/marker/delete symbols
    /// visibly larger and non-uniformly scaled compared with the shipping
    /// SwiftUI row, which draws each symbol at its intrinsic size.
    private func drawSymbol(
        _ image: UIImage?,
        color: UIColor,
        in frame: CGRect
    ) {
        guard let image else { return }
        let size = image.size
        let glyphFrame = CGRect(
            x: frame.midX - size.width / 2,
            y: frame.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
        image.withTintColor(
            color,
            renderingMode: .alwaysOriginal
        ).draw(in: glyphFrame)
    }

    private func stroke(
        _ frame: CGRect,
        color: UIColor,
        lineWidth: CGFloat
    ) {
        color.setStroke()
        // Centered on the path, matching SwiftUI's `Shape.stroke`. Insetting
        // by half the line width kept the stroke fully inside the frame and
        // left the shipping row's border one point further out.
        let path = UIBezierPath(rect: frame)
        path.lineWidth = lineWidth
        path.stroke()
    }
}

@MainActor
private final class SubtitleEditorScrubTranscriptCell: UICollectionViewCell {
    private let drawingView = SubtitleEditorScrubTranscriptRowDrawingView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        backgroundColor = .clear
        contentView.isOpaque = true
        contentView.addSubview(drawingView)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func configure(
        presentation: SubtitleEditorScrubTranscriptRowPresentation,
        selected: Bool
    ) {
        drawingView.presentation = presentation
        isSelected = selected
        drawingView.showsFocusChrome =
            selected && presentation.drawsSelectionChrome
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        isSelected = false
        drawingView.showsFocusChrome = false
        drawingView.presentation = nil
    }

    override var isSelected: Bool {
        didSet {
            drawingView.showsFocusChrome =
                isSelected
                && (drawingView.presentation?.drawsSelectionChrome ?? false)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        drawingView.frame = contentView.bounds
    }
}

@MainActor
final class SubtitleEditorScrubTranscriptHostView:
    UIView,
    UICollectionViewDataSource,
    UICollectionViewDelegateFlowLayout {
    private static let reuseIdentifier = "SubtitleEditorScrubTranscriptCell"

    private let flowLayout: UICollectionViewFlowLayout
    private let collectionView: UICollectionView
    private var transactionCancellable: AnyCancellable?
    private var sourceName = ""
    private var presentations:
        [SubtitleEditorScrubTranscriptRowPresentation] = []
    private var rowHeights: [CGFloat] = []
    private var rowMidpointOffsets: [CGFloat] = []
    private var rowHeightSum: CGFloat = 0
    private var indexByID: [UUID: Int] = [:]
    private var layoutKey: SubtitleEditorScrubTranscriptLayoutKey?
    private var activeSubtitleID: UUID?
    private var lastLaidOutSize: CGSize = .zero
    private var pendingHandoffHide: DispatchWorkItem?

    override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        flowLayout = layout
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: frame)

        clipsToBounds = true
        isOpaque = true
        isUserInteractionEnabled = false
        alpha = 0
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.showsVerticalScrollIndicator = false
        collectionView.alwaysBounceVertical = false
        collectionView.isPrefetchingEnabled = true
        collectionView.isUserInteractionEnabled = false
        collectionView.register(
            SubtitleEditorScrubTranscriptCell.self,
            forCellWithReuseIdentifier: Self.reuseIdentifier
        )
        addSubview(collectionView)

        transactionCancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] transaction in
                self?.consume(transaction)
            }
    }

    required init?(coder: NSCoder) {
        nil
    }

    deinit {
        pendingHandoffHide?.cancel()
        transactionCancellable?.cancel()
    }

    func configure(
        sourceName: String,
        subtitles: [SubtitleSegment],
        layoutKey: SubtitleEditorScrubTranscriptLayoutKey,
        panelBackground: UIColor,
        rowPresentation:
            SubtitleEditorScrubTranscriptRowPresentationProvider
    ) {
        let sourceChanged = self.sourceName != sourceName
        let layoutChanged = self.layoutKey != layoutKey
        self.sourceName = sourceName
        backgroundColor = panelBackground
        collectionView.backgroundColor = panelBackground

        if sourceChanged || layoutChanged {
            pendingHandoffHide?.cancel()
            pendingHandoffHide = nil
            self.layoutKey = layoutKey
            presentations = subtitles.map(rowPresentation)
            rowHeights = presentations.map { max(1, $0.rowHeight) }
            var accumulatedHeight: CGFloat = 0
            rowMidpointOffsets = rowHeights.map { rowHeight in
                let midpoint = accumulatedHeight + rowHeight / 2
                accumulatedHeight += rowHeight
                return midpoint
            }
            rowHeightSum = accumulatedHeight
            indexByID = Dictionary(
                uniqueKeysWithValues: presentations.enumerated().map {
                    ($0.element.id, $0.offset)
                }
            )
            activeSubtitleID = nil
            alpha = 0
            collectionView.reloadData()
            flowLayout.invalidateLayout()
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        collectionView.frame = bounds
        guard bounds.size != lastLaidOutSize else { return }
        lastLaidOutSize = bounds.size
        // Contract 16: the first subtitle starts at the very top and the last one
        // lands at the very bottom. Half-viewport head/tail insets would centre
        // both edges instead, which is the opposite behaviour and also diverges
        // from the shipping list, so both insets stay zero and the boundary
        // clamp in `centeredContentOffset` owns the edge behaviour for both
        // surfaces.
        flowLayout.sectionInset = UIEdgeInsets(
            top: SubtitleEditorBoundaryFocusPolicy.headContentInset,
            left: 0,
            bottom: SubtitleEditorBoundaryFocusPolicy.tailContentInset,
            right: 0
        )
        flowLayout.invalidateLayout()
        // Pay the complete collection-layout cost when the panel geometry
        // changes, before a timeline gesture begins. Focus changes below use
        // the O(1) precomputed row midpoint and never force layout in the
        // input-to-display path.
        collectionView.layoutIfNeeded()
        if let activeSubtitleID,
           let index = indexByID[activeSubtitleID] {
            centerRow(at: index)
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        numberOfItemsInSection section: Int
    ) -> Int {
        _ = section
        return presentations.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: Self.reuseIdentifier,
            for: indexPath
        ) as? SubtitleEditorScrubTranscriptCell else {
            return UICollectionViewCell()
        }
        guard presentations.indices.contains(indexPath.item) else {
            return cell
        }
        let presentation = presentations[indexPath.item]
        cell.configure(
            presentation: presentation,
            selected: presentation.id == activeSubtitleID
        )
        return cell
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        _ = collectionViewLayout
        let height = rowHeights.indices.contains(indexPath.item)
            ? rowHeights[indexPath.item]
            : SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
        return CGSize(width: collectionView.bounds.width, height: max(1, height))
    }

    private func consume(_ transaction: PlaybackActiveSubtitleVisualTransaction) {
        guard transaction.sourceName == sourceName,
              transaction.presentationSource.isTimelineScrub else {
            return
        }
        #if DEBUG
        guard !ActiveSubtitleVisualTransactionDebugPolicy.skips(
            .subtitleEditor,
            transaction: transaction
        ) else { return }
        #endif
        if transaction.isFinal {
            collectionView.layer.removeAllAnimations()
            applyFocusedRow(from: transaction)
            // The final root selection is published immediately before this
            // leaf event, but SwiftUI positions the shipping list on the next
            // update turn. Retain the identical transcript briefly so the
            // handoff cannot flash the pre-scrub scroll position.
            scheduleHideAfterFinalSelectionHandoff()
            return
        }
        pendingHandoffHide?.cancel()
        pendingHandoffHide = nil
        applyFocusedRow(from: transaction)
    }

    /// Applies both intermediate and release-frame focus through one path.
    /// Release can land on a different subtitle from the last sampled move, so
    /// skipping the final transaction leaves the old row centered until the
    /// retained transcript disappears.
    private func applyFocusedRow(
        from transaction: PlaybackActiveSubtitleVisualTransaction
    ) {
        guard let nextID = transaction.activeSubtitleID
                ?? transaction.activeSubtitleSegment?.id else {
            let previousIndex = activeSubtitleID.flatMap { indexByID[$0] }
            activeSubtitleID = nil
            if let previousIndex,
               presentations.indices.contains(previousIndex) {
                collectionView.deselectItem(
                    at: IndexPath(item: previousIndex, section: 0),
                    animated: false
                )
            }
            if alpha == 0 {
                alpha = 1
            }
            accessibilityValue = ""
            return
        }
        guard let nextIndex = indexByID[nextID] else {
            return
        }

        if activeSubtitleID == nextID {
            let wasVisible = alpha > 0
            if !wasVisible {
                centerRow(at: nextIndex)
                alpha = 1
                logPresentationGeometry(focusedIndex: nextIndex)
            }
            accessibilityIdentifier =
                "overlay.subtitle_editor.timeline_scrub_transcript"
            accessibilityValue = transaction.activeSubtitleText
            return
        }

        let previousID = activeSubtitleID
        let previousIndex = previousID.flatMap { indexByID[$0] } ?? nextIndex
        activeSubtitleID = nextID
        if presentations.indices.contains(previousIndex),
           previousIndex != nextIndex {
            collectionView.deselectItem(
                at: IndexPath(item: previousIndex, section: 0),
                animated: false
            )
        }
        collectionView.selectItem(
            at: IndexPath(item: nextIndex, section: 0),
            animated: false,
            scrollPosition: []
        )
        let wasVisible = alpha > 0
        centerRow(at: nextIndex)
        if !wasVisible {
            alpha = 1
            logPresentationGeometry(focusedIndex: nextIndex)
        }
        accessibilityIdentifier = "overlay.subtitle_editor.timeline_scrub_transcript"
        accessibilityValue = transaction.activeSubtitleText
    }

    private func logPresentationGeometry(focusedIndex: Int) {
        guard rowHeights.indices.contains(focusedIndex),
              rowMidpointOffsets.indices.contains(focusedIndex) else {
            return
        }
        let rowHeight = rowHeights[focusedIndex]
        let rowCenterY = flowLayout.sectionInset.top
            + rowMidpointOffsets[focusedIndex]
        let presentedCenterY = rowCenterY
            - collectionView.contentOffset.y
        let viewportCenterY = collectionView.bounds.height / 2
        let selectionChromeFrame = SubtitleEditorScrubTranscriptFollowPolicy
            .selectionChromeFrame(
                in: CGRect(
                    origin: .zero,
                    size: CGSize(
                        width: collectionView.bounds.width,
                        height: rowHeight
                    )
                )
            )
        AutomationLogger.shared.log(
            "subtitle_editor_scrub_transcript_presented",
            fields: [
                "subtitle_count": .int(presentations.count),
                "visible_row_count": .int(
                    min(
                        presentations.count,
                        max(
                            1,
                            Int(
                                ceil(
                                    collectionView.bounds.height
                                        / max(1, rowHeight)
                                )
                            ) + 2
                        )
                    )
                ),
                "focused_row_index": .int(focusedIndex),
                "focused_row_height": .double(Double(rowHeight)),
                "viewport_width": .double(Double(collectionView.bounds.width)),
                "viewport_height": .double(Double(collectionView.bounds.height)),
                "focused_row_presented_center_y": .double(
                    Double(presentedCenterY)
                ),
                "viewport_center_y": .double(Double(viewportCenterY)),
                "center_delta_y": .double(
                    Double(abs(presentedCenterY - viewportCenterY))
                ),
                "selection_chrome_min_x": .double(
                    Double(selectionChromeFrame.minX)
                ),
                "selection_chrome_max_x": .double(
                    Double(selectionChromeFrame.maxX)
                ),
                "selection_chrome_min_y": .double(
                    Double(selectionChromeFrame.minY)
                ),
                "selection_chrome_max_y": .double(
                    Double(selectionChromeFrame.maxY)
                ),
                "row_geometry_authority": .string(
                    "shipping_metrics_lightweight_cell"
                )
            ]
        )
    }

    private func scheduleHideAfterFinalSelectionHandoff() {
        pendingHandoffHide?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            UIView.performWithoutAnimation {
                self.alpha = 0
            }
            let previousIndex = self.activeSubtitleID.flatMap {
                self.indexByID[$0]
            }
            self.activeSubtitleID = nil
            if let previousIndex,
               self.presentations.indices.contains(previousIndex) {
                self.collectionView.deselectItem(
                    at: IndexPath(item: previousIndex, section: 0),
                    animated: false
                )
            }
            self.pendingHandoffHide = nil
        }
        pendingHandoffHide = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now()
                + SubtitleEditorScrubTranscriptFollowPolicy.finalHandoffDelay,
            execute: workItem
        )
    }

    private func centerRow(at index: Int) {
        guard presentations.indices.contains(index),
              rowMidpointOffsets.indices.contains(index) else { return }
        let rowCenterY = flowLayout.sectionInset.top
            + rowMidpointOffsets[index]
        let contentHeight = flowLayout.sectionInset.top
            + rowHeightSum
            + flowLayout.sectionInset.bottom
        let targetY = SubtitleEditorScrubTranscriptFollowPolicy.centeredContentOffset(
            rowCenterY: rowCenterY,
            contentHeight: contentHeight,
            viewportHeight: collectionView.bounds.height
        )
        let target = CGPoint(x: 0, y: targetY)
        // Timeline input is authoritative for the same display frame. A
        // cosmetic scroll animation leaves the focused row between positions
        // for several display frames and compounds when 240 Hz samples cross
        // consecutive subtitle boundaries. Translate the retained transcript
        // immediately; surrounding rows move as one continuous list.
        UIView.performWithoutAnimation {
            collectionView.setContentOffset(target, animated: false)
        }
    }
}
