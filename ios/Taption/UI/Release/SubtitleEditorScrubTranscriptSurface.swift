import SwiftUI
import Combine
import UIKit

struct SubtitleEditorScrubTranscriptLayoutKey: Equatable {
    let subtitlesRevision: Int
    /// The promoted UIKit transcript is visually above the shipping SwiftUI
    /// list. It must rebuild for the exact same speaker/search projection or
    /// stale unfiltered rows remain visible over a correctly filtered list.
    let projectionKey: SubtitleEditorSpeakerFilterProjectionKey
    let panelWidthPixels: Int
    let textSizeStep: Int
    let hidesTimeTags: Bool
    /// Owner (07-29) promotion: the surface renders in edit mode too, where
    /// the row packets pin the start-only time tag (1-A). A mode flip moves
    /// this key so stale normal-mode packets cannot survive into edit mode.
    let usesEditModeRowPresentation: Bool
    /// Identifies which viewport index produced the row heights this surface
    /// snapshotted. Without it the surface kept the synchronous approximate
    /// heights forever, because the width-aware exact index installs
    /// asynchronously and moves no other field in this key — so scrolling and
    /// resting disagreed on row height.
    let viewportIndexGeneration: Int
    let visualState: SubtitleEditorScrubTranscriptVisualStateKey

    /// True when every input that is shared by ALL rows is unchanged, so a
    /// cached row packet may be reused per row once that row's own inputs
    /// (its segment and `SubtitleEditorScrubTranscriptRowReuseToken`) also
    /// match. The document revision, the viewport index generation and the
    /// per-ID warning sets are deliberately excluded: their effect on a row is
    /// exactly what the per-row segment + token comparison covers.
    func sharesRowReuseScope(with other: Self) -> Bool {
        projectionKey == other.projectionKey
            && panelWidthPixels == other.panelWidthPixels
            && textSizeStep == other.textSizeStep
            && hidesTimeTags == other.hidesTimeTags
            && usesEditModeRowPresentation == other.usesEditModeRowPresentation
            && visualState.sharesRowReuseScope(with: other.visualState)
    }
}

private extension SubtitleEditorScrubTranscriptVisualStateKey {
    func sharesRowReuseScope(with other: Self) -> Bool {
        timelineMarkerFrames == other.timelineMarkerFrames
            && timelineMarkerContentKinds == other.timelineMarkerContentKinds
            && timelineMarkersFPS == other.timelineMarkersFPS
            && interfaceSettings == other.interfaceSettings
            && showsSpeakerIcon == other.showsSpeakerIcon
            && subtitleStyleSettings == other.subtitleStyleSettings
            && isPremiumActive == other.isPremiumActive
            && allowsContentEditing == other.allowsContentEditing
    }
}

/// Every per-row input a row packet reads besides the segment itself and the
/// shared `sharesRowReuseScope` inputs. Equal segment + equal token under an
/// equal scope means a fresh provider call would return the cached packet.
struct SubtitleEditorScrubTranscriptRowReuseToken: Equatable {
    let rowHeight: CGFloat
    /// Alternate-row fill follows the viewport index position parity.
    let displayIndexIsOdd: Bool
    let isOverlapping: Bool
    let isLowConfidence: Bool
    let hasUnsavedTimingChange: Bool
    let hasUnsavedTextChange: Bool
    let hasLintFindings: Bool
    var hasAdjacentDuplicate: Bool = false
    /// TYPEFX1128: the row text is green while the line has the typing
    /// effect. Without this key the host reused the old packet, so the color
    /// appeared only after some other change touched the row.
    var hasTypingEffect: Bool = false

    func matchesIgnoringParity(_ other: Self) -> Bool {
        rowHeight == other.rowHeight
            && isOverlapping == other.isOverlapping
            && isLowConfidence == other.isLowConfidence
            && hasUnsavedTimingChange == other.hasUnsavedTimingChange
            && hasUnsavedTextChange == other.hasUnsavedTextChange
            && hasLintFindings == other.hasLintFindings
            && hasAdjacentDuplicate == other.hasAdjacentDuplicate
            && hasTypingEffect == other.hasTypingEffect
    }
}

typealias SubtitleEditorScrubTranscriptRowReuseTokenProvider =
    (SubtitleSegment) -> SubtitleEditorScrubTranscriptRowReuseToken

/// Owner (07-29) promotion inputs resolved by the panel and pushed into the
/// retained host on every update. Everything here is equality-guarded inside
/// the host, so a resting re-render costs comparisons only.
struct SubtitleEditorScrubTranscriptPromotionState {
    let isPromoted: Bool
    let usesEditModeRowPresentation: Bool
    /// True while normal-mode playback lets this retained surface own the
    /// boundary-to-boundary center offset. Falling false ends that drive and
    /// mirrors the shipping list's one final handoff offset.
    let isPlaybackFollowActive: Bool
    /// The row whose selection chrome the surface paints while no scrub drive
    /// is live (at rest the shipping list owns selection truth).
    let mirroredActiveSubtitleID: UUID?
    /// Edit mode: the live shipping row (caret / 1-B overlay / text editing)
    /// exposed through a transparent mask window.
    let exposedRowID: UUID?
    /// Extra window height below the exposed row band for the 1-B overlay's
    /// downward growth.
    let exposedRowExtensionHeight: CGFloat
}

typealias SubtitleEditorScrubTranscriptRowPresentationProvider =
    (SubtitleSegment) -> SubtitleEditorScrubTranscriptRowPresentation

struct SubtitleEditorScrubTranscriptSelectionAppearance {
    let fillColor: UIColor?
    let strokeColor: UIColor
    let usesLeadingAccent: Bool
}

struct SubtitleEditorScrubTranscriptSpeakerBadge {
    let label: String
    let color: UIColor
    let isAssigned: Bool
    let avatarImage: UIImage?
    let avatarCropMode: SpeakerAvatarCropMode
    let avatarBackgroundColor: UIColor?
    let avatarBorderStyle: SpeakerAvatarBorderStyle
    let avatarBorderColor: UIColor?
    let avatarSquareCornerRadius: CGFloat
    let avatarUsesTemplateTint: Bool

    init(
        label: String,
        color: UIColor,
        isAssigned: Bool,
        avatarImage: UIImage?,
        avatarCropMode: SpeakerAvatarCropMode,
        avatarBackgroundColor: UIColor? = nil,
        avatarBorderStyle: SpeakerAvatarBorderStyle = .none,
        avatarBorderColor: UIColor? = nil,
        avatarSquareCornerRadius: CGFloat = 0,
        avatarUsesTemplateTint: Bool
    ) {
        self.label = label
        self.color = color
        self.isAssigned = isAssigned
        self.avatarImage = avatarImage
        self.avatarCropMode = avatarCropMode
        self.avatarBackgroundColor = avatarBackgroundColor
        self.avatarBorderStyle = avatarBorderStyle.normalized
        self.avatarBorderColor = avatarBorderColor
        self.avatarSquareCornerRadius = max(0, avatarSquareCornerRadius)
        self.avatarUsesTemplateTint = avatarUsesTemplateTint
    }
}

struct SubtitleEditorScrubTranscriptRowPresentation {
    let id: UUID
    let rowHeight: CGFloat
    let drawsSelectionChrome: Bool
    /// Mirrors the shipping row's delete button: disabled at a read-only zoom.
    var allowsDeleteControl = true
    var panelBackgroundColor: UIColor
    var rowOverlayColor: UIColor?
    let selectionAppearance: SubtitleEditorScrubTranscriptSelectionAppearance
    let unselectedOverlapStrokeColor: UIColor?
    let startTimeText: String?
    let endTimeText: String?
    let showsTimeDivider: Bool
    let timeColumnWidth: CGFloat
    let timeTextColor: UIColor
    var selectedTimeTextColor: UIColor?
    var unassignedSpeakerInk: UIColor?

    func timeInk(focused: Bool) -> UIColor {
        focused ? (selectedTimeTextColor ?? timeTextColor) : timeTextColor
    }
    let timeBorderColor: UIColor
    let timeDividerColor: UIColor
    let textLines: [String]
    let textColor: UIColor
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
    /// Owner 2026-08-05: the painted "+" carries the SAME enabled/disabled
    /// state as the shipping row's button, so picture and finger cannot
    /// disagree about whether the control is available. Defaulted, because the
    /// promoted topology (the one this surface exists for) always owns the
    /// glyph and is therefore always enabled.
    var gapActionIsEnabled = true
    /// Muted ink for the disabled glyph, resolved by the panel from the palette.
    var gapActionDisabledColor: UIColor = .gray
    var isGap = false
    /// SOLGAP1127: the transcript's only row is this gap, so its "+" is drawn
    /// active without focus chrome (`SoleSilenceRowAddPolicy`).
    var isSoleSilenceRow = false
    /// Set when `rowOverlayColor` is decided only by the row's display-index
    /// parity. A row insert/remove flips the parity of every later row; with
    /// both variants on the packet the host re-picks the fill instead of
    /// rebuilding each of those rows.
    var parityRowOverlayColors: (even: UIColor?, odd: UIColor?)?
}

/// Normal-mode timeline navigation and playback follow use a retained UIKit
/// transcript instead of moving the virtualized SwiftUI list on every input
/// frame or subtitle boundary. UICollectionView keeps only the surrounding
/// rows resident, reuses/prefetches cells, and moves the whole transcript to
/// the next centered row. Its lightweight cells consume
/// precomputed text/time/speaker presentations and the shipping row metrics;
/// no SwiftUI host is created or diffed on a boundary frame.
struct SubtitleEditorScrubTranscriptView: UIViewRepresentable {
    let sourceName: String
    let subtitles: [SubtitleSegment]
    let layoutKey: SubtitleEditorScrubTranscriptLayoutKey
    let panelBackground: UIColor
    let moveModePanelBackground: UIColor
    let moveModeRowFill: UIColor
    let committedPresentationCoordinator:
        SubtitleTimelineCommittedPresentationCoordinator
    let promotionState: SubtitleEditorScrubTranscriptPromotionState
    /// Mirror source: the shipping list's scroll driver. Promoted surfaces
    /// register on it so at-rest scrolling moves both surfaces in one turn.
    let scrollDriver: SubtitleEditorScrollDriver?
    /// Owner 2026-08-05 defect #5 (build 34 "moved 뒤 안 됨" / build 35 "아예 안
    /// 됨"): the promoted surface paints the silence row's "+", so it also
    /// answers for it. Every other point still passes through to the shipping
    /// list untouched.
    let onGapAddTapped: (UUID) -> Void
    let rowPresentation:
        SubtitleEditorScrubTranscriptRowPresentationProvider
    /// Optional: when supplied, a document/visual-state change rebuilds only
    /// the rows whose inputs moved instead of every row packet.
    var rowReuseToken: SubtitleEditorScrubTranscriptRowReuseTokenProvider?
    /// Optional: when supplied, row presentations are materialized lazily as
    /// `UICollectionView` requests visible cells instead of building all rows eagerly.
    var rowHeightProvider: ((SubtitleSegment) -> CGFloat)? = nil
    var textSynchronizationStore: EditorTextSynchronizationStore?

    func makeUIView(context: Context) -> SubtitleEditorScrubTranscriptHostView {
        let view = SubtitleEditorScrubTranscriptHostView()
        view.setTextSynchronizationStore(textSynchronizationStore)
        view.onGapAddTapped = onGapAddTapped
        view.configure(
            sourceName: sourceName,
            subtitles: subtitles,
            layoutKey: layoutKey,
            panelBackground: panelBackground,
            rowPresentation: rowPresentation,
            rowReuseToken: rowReuseToken,
            rowHeightProvider: rowHeightProvider
        )
        view.configureMoveModeColors(
            panelBackground: moveModePanelBackground,
            rowFill: moveModeRowFill
        )
        view.setSubtitlePresentationCoordinator(committedPresentationCoordinator)
        view.configurePromotion(promotionState, scrollDriver: scrollDriver)
        return view
    }

    func updateUIView(
        _ view: SubtitleEditorScrubTranscriptHostView,
        context: Context
    ) {
        // Diagnostic attribution only: this update runs inside the SwiftUI view
        // update, so anything it reaches that writes SwiftUI state is a
        // violation. The probe names this owner in the device log instead of
        // leaving the promoted surface as an unresolved bisect candidate.
        SubtitleEditorScrollNotificationPhaseProbe.withPhase(
            .scrubTranscriptUpdateUIView
        ) {
            view.onGapAddTapped = onGapAddTapped
            view.setTextSynchronizationStore(textSynchronizationStore)
            view.configure(
                sourceName: sourceName,
                subtitles: subtitles,
                layoutKey: layoutKey,
                panelBackground: panelBackground,
                rowPresentation: rowPresentation,
                rowReuseToken: rowReuseToken,
                rowHeightProvider: rowHeightProvider
            )
            view.configureMoveModeColors(
                panelBackground: moveModePanelBackground,
                rowFill: moveModeRowFill
            )
            view.setSubtitlePresentationCoordinator(committedPresentationCoordinator)
            view.configurePromotion(promotionState, scrollDriver: scrollDriver)
        }
    }

    static func dismantleUIView(
        _ view: SubtitleEditorScrubTranscriptHostView,
        coordinator _: ()
    ) {
        view.setSubtitlePresentationCoordinator(nil)
        view.setTextSynchronizationStore(nil)
    }
}

@MainActor
private final class SubtitleEditorScrubTranscriptRowBackgroundView: UIView {
    var presentation: SubtitleEditorScrubTranscriptRowPresentation? {
        didSet {
            updateAppearance()
            setNeedsLayout()
        }
    }
    var showsFocusChrome = false {
        didSet {
            guard oldValue != showsFocusChrome else { return }
            updateChromeAppearance()
        }
    }

    private let rowOverlayLayer = CALayer()
    private let chromeFillLayer = CALayer()
    private let chromeStrokeLayer = CAShapeLayer()
    private let leadingAccentLayer = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = true
        layer.addSublayer(rowOverlayLayer)
        layer.addSublayer(chromeFillLayer)
        layer.addSublayer(chromeStrokeLayer)
        layer.addSublayer(leadingAccentLayer)
        chromeStrokeLayer.fillColor = UIColor.clear.cgColor
        chromeStrokeLayer.lineJoin = .miter
        chromeStrokeLayer.contentsScale = UIScreen.main.scale
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard presentation != nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rowOverlayLayer.frame = CGRect(
            x: bounds.minX,
            y: bounds.minY,
            width: max(
                0,
                bounds.width
                    - SubtitleEditorPanelLayoutMetrics
                        .rowContentTrailingPadding
            ),
            height: bounds.height
        )
        let chromeFrame = SubtitleEditorScrubTranscriptFollowPolicy
            .selectionChromeFrame(in: bounds)
        chromeFillLayer.frame = chromeFrame
        chromeStrokeLayer.frame = bounds
        chromeStrokeLayer.path = UIBezierPath(rect: chromeFrame).cgPath
        leadingAccentLayer.frame = CGRect(
            x: chromeFrame.minX,
            y: chromeFrame.minY,
            width: SubtitleEditorPanelLayoutMetrics
                .selectionLeadingAccentWidth,
            height: chromeFrame.height
        )
        CATransaction.commit()
    }

    private func updateAppearance() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.backgroundColor = presentation?.panelBackgroundColor.cgColor
        rowOverlayLayer.backgroundColor = presentation?.rowOverlayColor?.cgColor
        rowOverlayLayer.isHidden = presentation?.rowOverlayColor == nil
        updateChromeAppearance(disablesActions: false)
        CATransaction.commit()
    }

    private func updateChromeAppearance(disablesActions: Bool = true) {
        if disablesActions {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        defer {
            if disablesActions {
                CATransaction.commit()
            }
        }
        guard let presentation else {
            chromeFillLayer.isHidden = true
            chromeStrokeLayer.isHidden = true
            leadingAccentLayer.isHidden = true
            return
        }

        chromeFillLayer.isHidden = true
        chromeStrokeLayer.isHidden = true
        leadingAccentLayer.isHidden = true
        if showsFocusChrome && presentation.drawsSelectionChrome {
            if let fillColor = presentation.selectionAppearance.fillColor {
                chromeFillLayer.backgroundColor = fillColor.cgColor
                chromeFillLayer.isHidden = false
            }
            if presentation.selectionAppearance.usesLeadingAccent {
                leadingAccentLayer.backgroundColor =
                    presentation.selectionAppearance.strokeColor.cgColor
                leadingAccentLayer.isHidden = false
            } else {
                chromeStrokeLayer.strokeColor =
                    presentation.selectionAppearance.strokeColor.cgColor
                chromeStrokeLayer.lineWidth =
                    SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth
                chromeStrokeLayer.isHidden = false
            }
        } else if let overlapStroke =
                    presentation.unselectedOverlapStrokeColor {
            chromeStrokeLayer.strokeColor = overlapStroke.cgColor
            chromeStrokeLayer.lineWidth =
                SubtitleEditorPanelLayoutMetrics.selectionChromeStrokeWidth
            chromeStrokeLayer.isHidden = false
        }
    }
}

@MainActor
private final class SubtitleEditorScrubTranscriptRowDrawingView: UIView {
    enum Scope {
        case content
        case focusControls
    }

    private let scope: Scope
    var hidesSubtitleText = false {
        didSet {
            if oldValue != hidesSubtitleText { setNeedsDisplay() }
        }
    }
    var presentation: SubtitleEditorScrubTranscriptRowPresentation? {
        didSet {
            setNeedsDisplay()
        }
    }
    var showsFocusChrome = false {
        didSet {
            guard oldValue != showsFocusChrome else { return }
            if scope == .focusControls {
                setNeedsDisplay()
            }
        }
    }

    /// Gap between the trailing-lane controls. This surface reads the same
    /// reduced spacing as the shipping SwiftUI row so handoff stays fixed.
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

    init(scope: Scope) {
        self.scope = scope
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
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
        let contentLeading =
            SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding
        var contentX = contentLeading
        let textStackHeight =
            presentation.lineHeight
                * CGFloat(max(1, presentation.textLines.count))
            + SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
                * CGFloat(max(0, presentation.textLines.count - 1))
        let textStackY = max(0, (rect.height - textStackHeight) / 2)
        let deleteFrame = SubtitleEditorSilenceAddControlSlot.deleteControlFrame(
            inRow: CGRect(origin: .zero, size: rect.size)
        )

        if scope == .focusControls {
            // Only the two rows changing focus refresh their time ink. Leave
            // the text layout and the cached presentation packets intact.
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
            }
            if presentation.speakerLaneWidth > 0 {
                drawSpeakerBadges(
                    presentation,
                    x: contentX
                        + (presentation.timeColumnWidth > 0
                            ? presentation.timeColumnWidth + 16
                            : 0),
                    stackY: textStackY
                )
            }
            if let primary = presentation.gapPrimaryActionText {
                // Focus chrome changes without rebuilding retained row packets.
                // Draw the silence action in this same dynamic layer so the
                // playhead outline and active "+" update in one transaction.
                drawGapAddControl(
                    primary: primary,
                    presentation: presentation,
                    in: SubtitleEditorSilenceAddControlSlot.columnFrame(
                        deleteControlFrame: deleteFrame
                    ),
                    isVisuallyActive: SoleSilenceRowAddPolicy.drawsActiveAdd(
                        isSelectedOrFocused: showsFocusChrome,
                        isSoleSilenceRow: presentation.isSoleSilenceRow
                    )
                )
            }
            drawDeleteControl(
                presentation,
                in: deleteFrame,
                enabled: showsFocusChrome
                    && presentation.drawsSelectionChrome
                    && presentation.allowsDeleteControl
            )
            context.restoreGState()
            return
        }

        if presentation.timeColumnWidth > 0 {
            contentX += presentation.timeColumnWidth + 16
        }

        if presentation.speakerLaneWidth > 0 {
            contentX += presentation.speakerLaneWidth + 12
        }

        // Trailing lane geometry mirrors the shipping SwiftUI row: the delete
        // control's right edge sits at `W - rowContentTrailingPadding - 2`,
        // and every gap in the lane is the shared reduced trailing spacing.
        // The anchor is resolved by the shared slot so this drawing pass and
        // the host's gap-add hit test cannot drift apart.
        // Fixed two-slot marker/warning cluster.  A lone icon is always drawn
        // in the slot nearest Del; with both, the marker leads the warning.
        // The shipping row reads this identical pure policy.
        //
        // Owner (07-29) 3: the edit-log column is gone from BOTH editor
        // surfaces — it moved into the highlight popup and its width went to
        // the subtitle text. Dropping it from the shipping row alone would
        // re-open B-3 mismatch #9b in reverse: releasing a drag would make the
        // label pop into existence on the row that had just been drawn without
        // it. The warning slot stays reserved even without a warning so the
        // trailing lane cannot shift between a warned and an unwarned row.
        var trailingX = deleteFrame.minX - Self.trailingLaneSpacing
        let markerWarningSlots = SubtitleEditorMarkerWarningTrailingClusterPolicy.slots(
            hasMarker: presentation.markerColor != nil,
            hasWarning: presentation.warningColor != nil
        )
        for slot in markerWarningSlots.reversed() {
            trailingX -= SubtitleEditorRowWarningPresentation.reservedWidth
            let symbolFrame = CGRect(
                x: trailingX,
                y: (rect.height - 14) / 2,
                width: 14,
                height: 14
            )
            switch slot {
            case .markerFlag:
                if let markerColor = presentation.markerColor {
                    drawSymbol(Self.markerImage, color: markerColor, in: symbolFrame)
                    if let markerBadgeText = presentation.markerBadgeText {
                        drawMarkerCount(
                            markerBadgeText,
                            color: markerColor,
                            origin: CGPoint(x: trailingX + 8, y: rect.midY - 11)
                        )
                    }
                }
            case .warningIcon:
                if let warningColor = presentation.warningColor {
                    drawSymbol(Self.warningImage, color: warningColor, in: symbolFrame)
                }
            case .empty:
                break
            }
            trailingX -= Self.trailingLaneSpacing
        }

        if presentation.gapPrimaryActionText == nil && !hidesSubtitleText {
            drawSubtitleText(
                presentation,
                frame: Self.subtitleTextFrame(presentation, in: rect)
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
            color: presentation.timeInk(focused: showsFocusChrome),
            font: .monospacedSystemFont(
                ofSize: Self.timeTagGlyphSize(presentation.fontSize),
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
            color: presentation.timeInk(focused: showsFocusChrome),
            font: .monospacedSystemFont(
                ofSize: Self.timeTagGlyphSize(presentation.fontSize),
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

    /// iPhone time tags are drawn smaller (IPHN019A1 stage 4); the column
    /// width uses the same scaled font so glyphs and column agree.
    private static func timeTagGlyphSize(_ fontSize: CGFloat) -> CGFloat {
        if UIDevice.current.userInterfaceIdiom == .phone {
            return max(8, SubtitleEditorPanelLayoutMetrics.timeTagFontSize(fontSize, isPhone: true) - 1)
        }
        return max(8, fontSize - 2)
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
            if let avatarImage = badge.avatarImage {
                drawSpeakerAvatar(
                    avatarImage,
                    cropMode: badge.avatarCropMode,
                    backgroundColor: badge.avatarBackgroundColor,
                    borderStyle: badge.avatarBorderStyle,
                    borderColor: badge.avatarBorderColor ?? badge.color,
                    squareCornerRadius: badge.avatarSquareCornerRadius,
                    usesTemplateTint: badge.avatarUsesTemplateTint,
                    tintColor: badge.color,
                    in: badgeFrame.insetBy(dx: 1, dy: 1)
                )
            } else {
                drawCenteredText(
                    badge.label,
                    color: badge.isAssigned
                        ? badge.color
                        : (showsFocusChrome ? presentation.selectedTimeTextColor : nil)
                            ?? presentation.unassignedSpeakerInk ?? UIColor(SpeakerPalette.unassignedGlyphColor),
                    font: .monospacedSystemFont(
                        ofSize: max(8, min(11, iconWidth * 0.36)),
                        weight: .black
                    ),
                    in: badgeFrame
                )
            }
        }
    }

    private func drawSpeakerAvatar(
        _ sourceImage: UIImage,
        cropMode: SpeakerAvatarCropMode,
        backgroundColor: UIColor?,
        borderStyle: SpeakerAvatarBorderStyle,
        borderColor: UIColor,
        squareCornerRadius: CGFloat,
        usesTemplateTint: Bool,
        tintColor: UIColor,
        in frame: CGRect
    ) {
        guard frame.width > 0, frame.height > 0 else { return }
        let image = usesTemplateTint
            ? sourceImage.withTintColor(tintColor, renderingMode: .alwaysOriginal)
            : sourceImage
        guard image.size.width > 0, image.size.height > 0,
              let context = UIGraphicsGetCurrentContext() else { return }
        let avatarSize = min(frame.width, frame.height)
        let resolvedCornerRadius = backgroundColor == nil
            ? 0
            : min(
                avatarSize / 2,
                squareCornerRadius * avatarSize / 44
            )
        context.saveGState()
        let targetFrame: CGRect
        switch cropMode {
        case .none:
            let scale = min(
                frame.width / image.size.width,
                frame.height / image.size.height
            )
            let scaledSize = CGSize(
                width: image.size.width * scale,
                height: image.size.height * scale
            )
            targetFrame = CGRect(
                x: frame.midX - scaledSize.width / 2,
                y: frame.midY - scaledSize.height / 2,
                width: scaledSize.width,
                height: scaledSize.height
            )
        case .circle:
            let side = min(frame.width, frame.height)
            let clipFrame = CGRect(
                x: frame.midX - side / 2,
                y: frame.midY - side / 2,
                width: side,
                height: side
            )
            context.addEllipse(in: clipFrame)
            context.clip()
            let scale = max(
                clipFrame.width / image.size.width,
                clipFrame.height / image.size.height
            )
            let scaledSize = CGSize(
                width: image.size.width * scale,
                height: image.size.height * scale
            )
            targetFrame = CGRect(
                x: clipFrame.midX - scaledSize.width / 2,
                y: clipFrame.midY - scaledSize.height / 2,
                width: scaledSize.width,
                height: scaledSize.height
            )
        case .original:
            UIBezierPath(
                roundedRect: frame,
                cornerRadius: resolvedCornerRadius
            ).addClip()
            let scale = min(
                frame.width / image.size.width,
                frame.height / image.size.height
            )
            let scaledSize = CGSize(
                width: image.size.width * scale,
                height: image.size.height * scale
            )
            targetFrame = CGRect(
                x: frame.midX - scaledSize.width / 2,
                y: frame.midY - scaledSize.height / 2,
                width: scaledSize.width,
                height: scaledSize.height
            )
        }
        if cropMode != .none, let backgroundColor {
            backgroundColor.setFill()
            context.fill(frame)
        }
        context.interpolationQuality = usesTemplateTint ? .high : .medium
        image.draw(in: targetFrame)
        context.restoreGState()

        drawSpeakerAvatarBorder(
            cropMode: cropMode,
            borderStyle: borderStyle,
            borderColor: borderColor,
            cornerRadius: resolvedCornerRadius,
            in: frame
        )
    }

    private func drawSpeakerAvatarBorder(
        cropMode: SpeakerAvatarCropMode,
        borderStyle: SpeakerAvatarBorderStyle,
        borderColor: UIColor,
        cornerRadius: CGFloat,
        in frame: CGRect
    ) {
        let normalizedStyle = borderStyle.normalized
        guard cropMode != .none, normalizedStyle.isVisible,
              let context = UIGraphicsGetCurrentContext() else { return }
        let avatarSize = min(frame.width, frame.height)
        let lineWidth = max(
            1,
            avatarSize * CGFloat(normalizedStyle.width) / 44
        )
        let borderFrame = frame.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
        context.saveGState()
        context.setStrokeColor(borderColor.cgColor)
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        switch normalizedStyle.lineStyle {
        case .none, .solid:
            context.setLineDash(phase: 0, lengths: [])
        case .dashed:
            context.setLineDash(
                phase: 0,
                lengths: [lineWidth * 3, lineWidth * 2]
            )
        case .dotted:
            context.setLineDash(
                phase: 0,
                lengths: [0, lineWidth * 2.2]
            )
        }
        switch cropMode {
        case .none:
            break
        case .circle:
            context.strokeEllipse(in: borderFrame)
        case .original:
            let borderCornerRadius = max(0, cornerRadius - lineWidth / 2)
            context.addPath(
                CGPath(
                    roundedRect: borderFrame,
                    cornerWidth: borderCornerRadius,
                    cornerHeight: borderCornerRadius,
                    transform: nil
                )
            )
            context.strokePath()
        }
        context.restoreGState()
    }

    static func subtitleTextFrame(
        _ presentation: SubtitleEditorScrubTranscriptRowPresentation,
        in bounds: CGRect
    ) -> CGRect {
        let leading = SubtitleEditorPanelLayoutMetrics.rowContentLeadingPadding
            + (presentation.timeColumnWidth > 0 ? presentation.timeColumnWidth + 16 : 0)
            + (presentation.speakerLaneWidth > 0 ? presentation.speakerLaneWidth + 12 : 0)
        let deleteFrame = SubtitleEditorSilenceAddControlSlot.deleteControlFrame(inRow: bounds)
        let slots = SubtitleEditorMarkerWarningTrailingClusterPolicy.slots(
            hasMarker: presentation.markerColor != nil,
            hasWarning: presentation.warningColor != nil
        )
        let trailing = deleteFrame.minX - trailingLaneSpacing
            - CGFloat(slots.count) * (SubtitleEditorRowWarningPresentation.reservedWidth + trailingLaneSpacing)
        let height = presentation.lineHeight * CGFloat(max(1, presentation.textLines.count))
            + SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing * CGFloat(max(0, presentation.textLines.count - 1))
        return CGRect(x: leading, y: max(0, (bounds.height - height) / 2),
                      width: max(0, trailing - leading), height: height)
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

    // Owner batch 2026-08-04 #1: the labeled "Row"/"Cap" pills are replaced by
    // the single red "+" circle, mirroring the SwiftUI silence row so the
    // scrub-time retained surface stays pixel-consistent with it.
    //
    // Owner 2026-08-04 #6: `column` is the warning triangle's reserved column,
    // resolved from the delete control by the shared slot metric. Fill, stroke
    // and opacity match the shipping button too. Both surfaces use the same
    // selected/current-row emphasis while keeping every silence add action
    // reachable.
    private func drawGapAddControl(
        primary: String,
        presentation: SubtitleEditorScrubTranscriptRowPresentation,
        in column: CGRect,
        isVisuallyActive: Bool
    ) {
        let frame = SubtitleEditorSilenceAddControlSlot.visualFrame(
            inColumn: column
        )
        let isEnabled = presentation.gapActionIsEnabled
        let addPresentation = SubtitleEditorSilenceAddPresentation.resolve(
            actionState: isEnabled ? .enabled : .rowReadOnly,
            isVisuallyActive: isVisuallyActive
        )
        let visualOpacity = SubtitleEditorSilenceAddIconStyle.visualOpacity(
            presentation: addPresentation
        )
        let path = UIBezierPath(ovalIn: frame)
        presentation.deleteFillColor.withAlphaComponent(visualOpacity).setFill()
        path.fill()
        // The inactive/disabled presentation drops the ring exactly like the
        // shipping SwiftUI button.
        if SubtitleEditorSilenceAddIconStyle.drawsRing(
            presentation: addPresentation
        ) {
            let ringColor = addPresentation.usesActivePalette
                ? presentation.gapActionTextColor
                : presentation.gapActionDisabledColor
            ringColor.withAlphaComponent(visualOpacity).setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        let glyphBaseColor = addPresentation.usesActivePalette
            ? presentation.gapActionTextColor
            : presentation.gapActionDisabledColor
        drawCenteredText(
            primary,
            color: glyphBaseColor.withAlphaComponent(visualOpacity),
            font: .systemFont(
                ofSize: SubtitleEditorDeleteControlVisualContract.symbolSize,
                weight: SubtitleEditorSilenceAddIconStyle.uiSymbolWeight(
                    presentation: addPresentation
                )
            ),
            in: frame
        )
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

}

@MainActor
private final class SubtitleEditorScrubTranscriptCell: UICollectionViewCell {
    private var synchronizedTextState: EditorSynchronizedTextState?
    private(set) var synchronizedTextDisplay: SubtitleEditorSynchronizedTextDisplay?
    private let rowBackgroundView =
        SubtitleEditorScrubTranscriptRowBackgroundView()
    private let drawingView = SubtitleEditorScrubTranscriptRowDrawingView(
        scope: .content
    )
    private let focusControlsView = SubtitleEditorScrubTranscriptRowDrawingView(
        scope: .focusControls
    )

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        backgroundColor = .clear
        contentView.isOpaque = true
        contentView.addSubview(rowBackgroundView)
        contentView.addSubview(drawingView)
        contentView.addSubview(focusControlsView)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func configure(
        presentation: SubtitleEditorScrubTranscriptRowPresentation,
        selected: Bool,
        synchronizedTextState: EditorSynchronizedTextState? = nil
    ) {
        rowBackgroundView.presentation = presentation
        drawingView.presentation = presentation
        focusControlsView.presentation = presentation
        setFocusChrome(selected)
        setSynchronizedTextState(synchronizedTextState)
    }

    func setSynchronizedTextState(_ state: EditorSynchronizedTextState?) {
        synchronizedTextState = state?.segmentID == drawingView.presentation?.id ? state : nil
        updateSynchronizedTextDisplay()
    }

    private func updateSynchronizedTextDisplay() {
        guard let state = synchronizedTextState,
              let presentation = drawingView.presentation, !presentation.isGap else {
            drawingView.hidesSubtitleText = false
            synchronizedTextDisplay?.removeFromSuperview()
            synchronizedTextDisplay = nil
            return
        }
        let display: SubtitleEditorSynchronizedTextDisplay
        if let existing = synchronizedTextDisplay {
            display = existing
        } else {
            display = SubtitleEditorSynchronizedTextDisplay()
            synchronizedTextDisplay = display
            contentView.insertSubview(display, aboveSubview: drawingView)
        }
        drawingView.hidesSubtitleText = true
        display.frame = SubtitleEditorScrubTranscriptRowDrawingView.subtitleTextFrame(
            presentation, in: contentView.bounds
        )
        // The host passes the publisher's value directly: @Published emits
        // before store.state changes, so rereading it here would lag one key.
        display.configure(
            segmentID: presentation.id, text: state.text, store: nil,
            font: .systemFont(ofSize: presentation.fontSize), textColor: presentation.textColor,
            lineHeight: presentation.lineHeight,
            lineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing, state: state
        )
    }

    /// This visual-only transcript does not accept collection selection input.
    /// Updating its focus layer directly avoids UICollectionView selection
    /// bookkeeping in the 240 Hz subtitle-boundary path.
    func setFocusChrome(_ focused: Bool) {
        let resolvedFocus = focused
            && (drawingView.presentation?.drawsSelectionChrome ?? false)
        rowBackgroundView.showsFocusChrome = resolvedFocus
        focusControlsView.showsFocusChrome = resolvedFocus
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        setFocusChrome(false)
        rowBackgroundView.presentation = nil
        drawingView.presentation = nil
        focusControlsView.presentation = nil
        setSynchronizedTextState(nil)
    }

    var showsFocusChromeForTesting: Bool {
        rowBackgroundView.showsFocusChrome
    }

    var gapAddPresentationForTesting:
        SubtitleEditorSilenceAddPresentation? {
        guard let presentation = focusControlsView.presentation,
              presentation.gapPrimaryActionText != nil else {
            return nil
        }
        return SubtitleEditorSilenceAddPresentation.resolve(
            actionState: presentation.gapActionIsEnabled
                ? .enabled
                : .rowReadOnly,
            isVisuallyActive: SoleSilenceRowAddPolicy.drawsActiveAdd(
                isSelectedOrFocused: focusControlsView.showsFocusChrome,
                isSoleSilenceRow: presentation.isSoleSilenceRow
            )
        )
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        rowBackgroundView.frame = contentView.bounds
        drawingView.frame = contentView.bounds
        focusControlsView.frame = contentView.bounds
        updateSynchronizedTextDisplay()
    }
}

@MainActor
final class SubtitleEditorScrubTranscriptHostView:
    UIView,
    UICollectionViewDataSource,
    UICollectionViewDelegateFlowLayout,
    SubtitleTimelineCommittedPresentationConsumer {
    private static let reuseIdentifier = "SubtitleEditorScrubTranscriptCell"

    private let flowLayout: UICollectionViewFlowLayout
    private let collectionView: UICollectionView
    private var transactionCancellable: AnyCancellable?
    private weak var textSynchronizationStore: EditorTextSynchronizationStore?
    private var textSynchronizationCancellable: AnyCancellable?
    private var synchronizedTextState: EditorSynchronizedTextState?

    func setTextSynchronizationStore(_ store: EditorTextSynchronizationStore?) {
        guard textSynchronizationStore !== store else { return }
        textSynchronizationCancellable?.cancel()
        textSynchronizationStore = store
        if let store {
            textSynchronizationCancellable = store.$state.sink { [weak self] state in
                self?.applySynchronizedTextState(state)
            }
        } else {
            textSynchronizationCancellable = nil
            applySynchronizedTextState(nil)
        }
    }

    private func applySynchronizedTextState(_ state: EditorSynchronizedTextState?) {
        let affectedIDs = Set([synchronizedTextState?.segmentID, state?.segmentID].compactMap { $0 })
        synchronizedTextState = state
        for id in affectedIDs {
            guard let index = indexByID[id],
                  let cell = collectionView.cellForItem(at: IndexPath(item: index, section: 0))
                    as? SubtitleEditorScrubTranscriptCell else { continue }
            cell.setSynchronizedTextState(state)
        }
    }

    func synchronizedTextDisplayForTesting(id: UUID) -> SubtitleEditorSynchronizedTextDisplay? {
        guard let index = indexByID[id],
              let cell = collectionView.cellForItem(at: IndexPath(item: index, section: 0))
                as? SubtitleEditorScrubTranscriptCell else { return nil }
        return cell.synchronizedTextDisplay
    }
    private var sourceName = ""
    private var presentations:
        [SubtitleEditorScrubTranscriptRowPresentation?] = []
    private var presentationSubtitles: [SubtitleSegment] = []
    private var canonicalSubtitles: [SubtitleSegment] = []
    private var canonicalPresentations:
        [SubtitleEditorScrubTranscriptRowPresentation?] = []
    private var rowHeightProvider: ((SubtitleSegment) -> CGFloat)?
    /// Row index of each canonical UUID, kept parallel to `canonicalSubtitles`.
    private var canonicalIndexByID: [UUID: Int] = [:]
    /// Layout key the canonical row packets were built under. `configure`
    /// rebuilds every packet when this key moves, so an equal key means a
    /// cached packet for an unchanged row equals a fresh provider call.
    private var canonicalPresentationsLayoutKey: SubtitleEditorScrubTranscriptLayoutKey?
    /// Per-row reuse tokens parallel to `canonicalPresentations`. `nil` marks a
    /// packet that was not built from the current token inputs (a commit
    /// packet relocation, a clip-edit row) and therefore is never reused.
    private var canonicalReuseTokens: [SubtitleEditorScrubTranscriptRowReuseToken?] = []
    private var rowReuseTokenProvider: SubtitleEditorScrubTranscriptRowReuseTokenProvider?
    /// The provider's own `panelBackgroundColor` (shared by every row under one
    /// reuse scope). Commit relocation overwrites it on reused rows, so a
    /// reused packet is restored to the value a fresh provider call returns.
    private var providerPanelBackgroundColor: UIColor?
    /// True while `presentations` holds the canonical rows in canonical order,
    /// so `indexByID` can be kept when a commit preserves that order.
    private var presentationsMirrorCanonicalRows = false
    private var canonicalPanelBackground: UIColor = .clear
    private var moveModePanelBackground: UIColor = .clear
    private var moveModeRowFill: UIColor = .clear
    private weak var subtitlePresentationCoordinator:
        SubtitleTimelineCommittedPresentationCoordinator?
    private var subtitlePresentationIsActive = true
    private var lastLivePresentationGeneration: UInt64 = 0
    private var isWholeSegmentMovePresentationActive = false
    private var clipEditTopology: SubtitleTimelineClipEditTopology?
    private var clipEditRowsByID: [UUID: SubtitleSegment] = [:]
    private var clipEditPresentationsByID: [UUID: SubtitleEditorScrubTranscriptRowPresentation] = [:]
    private var clipEditRangesByID: [UUID: SubtitleBoundaryFrameRange] = [:]
    private var rowHeights: [CGFloat] = []
    private var rowMidpointOffsets: [CGFloat] = []
    private var rowHeightSum: CGFloat = 0
    private var indexByID: [UUID: Int] = [:]
    private var rowPresentationProvider:
        SubtitleEditorScrubTranscriptRowPresentationProvider?
    private var layoutKey: SubtitleEditorScrubTranscriptLayoutKey?
    private var activeSubtitleID: UUID?
    private var lastLaidOutSize: CGSize = .zero
    private var pendingHandoffHide: DispatchWorkItem?
    // Owner (07-29) promotion state. Defaults describe the legacy transient
    // surface so a kill-switched session behaves exactly as before.
    private var isPromoted = false
    private var usesEditModeRowPresentation = false
    private var exposedRowID: UUID?
    private var exposedRowExtensionHeight: CGFloat = 0
    private weak var mirrorScrollDriver: SubtitleEditorScrollDriver?
    /// True between the first intermediate scrub transaction and the release
    /// frame, or throughout normal-mode playback: the bus owns the offset and
    /// at-rest mirroring stands aside. A live manual list/scrollbar gesture is
    /// the one exception during playback; the visible retained transcript must
    /// follow the user's offset in the same KVO turn.
    private var isScrubDriveActive = false
    private var isPlaybackDriveActive = false
    private let exposureMaskLayer = CAShapeLayer()
    /// Boundary-only attribution. These values are refreshed by one focused-row
    /// application and folded into its existing diagnostic row, avoiding a
    /// second logging pass on the playback boundary.
    private var lastFocusedRowSelectionMilliseconds = 0.0
    private var lastFocusedRowCenterOffsetMilliseconds = 0.0
    private var lastFocusedRowExposureMaskMilliseconds = 0.0
    private var lastFocusedRowTotalMilliseconds = 0.0
    /// 240Hz budget proof (promotion tests): counts full row-packet rebuilds.
    /// A resting reconfigure with an unchanged layout key must not move it.
    private(set) var packetRebuildCount = 0
    /// Owner C-2 (remaining): the editor's static surface is this retained row
    /// packet set. Instrumentation only — no visual or layout effect.
    private static let staticSurfaceLedger = SegmentTimelineStaticSurfaceRebuildLedger.shared

    /// Owner 2026-08-05 defect #5. The silence row's "+" is painted here, so
    /// the tap is answered here — see `gapAddHitTarget(at:)`.
    var onGapAddTapped: ((UUID) -> Void)?
    private var lastDeclinedGapAddLogTime: CFTimeInterval = 0

    /// Diagnostic band around the target. A tap inside the silence row's
    /// trailing lane but outside the glyph is the "미스" the owner asked to
    /// arbitrate from a device log; farther away it is an ordinary row tap and
    /// is not logged.
    private static let gapAddMissDiagnosticMargin: CGFloat = 18
    private static let gapAddDeclineLogMinimumInterval: CFTimeInterval = 0.25

    nonisolated struct GapAddHitTarget: Equatable {
        let index: Int
        let id: UUID
        /// Finger target in host coordinates.
        let hitTarget: CGRect
        /// The circle actually painted for this row, in host coordinates.
        let paintedGlyph: CGRect
    }

    var restsVisibleForTesting: Bool {
        alpha == 1
    }

    var hasExposureMaskForTesting: Bool {
        layer.mask != nil
    }

    var renderedSubtitleIDsForTesting: [UUID] {
        presentations.indices.compactMap { rowID(at: $0) }
    }

    var backgroundColorForTesting: UIColor? {
        backgroundColor
    }

    func startTimeTextForTesting(id: UUID) -> String? {
        guard let index = indexByID[id] else { return nil }
        return resolvedPresentation(at: index)?.startTimeText
    }

    func rowOverlayColorForTesting(id: UUID) -> UIColor? {
        guard let index = indexByID[id] else { return nil }
        return resolvedPresentation(at: index)?.rowOverlayColor
    }

    private func rowID(at index: Int) -> UUID? {
        guard presentations.indices.contains(index) else { return nil }
        if let presentation = presentations[index] {
            return presentation.id
        }
        guard presentationSubtitles.indices.contains(index) else { return nil }
        return presentationSubtitles[index].id
    }

    private func resolvedPresentation(
        at index: Int
    ) -> SubtitleEditorScrubTranscriptRowPresentation? {
        guard presentations.indices.contains(index) else { return nil }
        if let cached = presentations[index] {
            return cached
        }
        guard presentationSubtitles.indices.contains(index),
              let rowPresentationProvider else {
            return nil
        }
        let subtitle = presentationSubtitles[index]
        var built = rowPresentationProvider(subtitle)
        built.isGap = subtitle.isGap
        if providerPanelBackgroundColor == nil, presentationsMirrorCanonicalRows {
            providerPanelBackgroundColor = built.panelBackgroundColor
        }
        if isWholeSegmentMovePresentationActive {
            built.panelBackgroundColor = moveModePanelBackground
        }
        presentations[index] = built
        if presentationsMirrorCanonicalRows,
           canonicalPresentations.indices.contains(index) {
            canonicalPresentations[index] = built
            if canonicalReuseTokens.indices.contains(index),
               let rowReuseTokenProvider {
                canonicalReuseTokens[index] = rowReuseTokenProvider(subtitle)
            }
        }
        return built
    }

    var isPlaybackDriveActiveForTesting: Bool {
        isPlaybackDriveActive
    }

    var contentOffsetYForTesting: CGFloat {
        collectionView.contentOffset.y
    }

    var focusedSubtitleIDForTesting: UUID? {
        activeSubtitleID
    }

    var focusedVisibleRowCountForTesting: Int {
        collectionView.visibleCells.lazy
            .compactMap { $0 as? SubtitleEditorScrubTranscriptCell }
            .filter(\.showsFocusChromeForTesting)
            .count
    }

    func gapAddPresentationForTesting(
        id: UUID
    ) -> SubtitleEditorSilenceAddPresentation? {
        guard let index = indexByID[id],
              let cell = collectionView.cellForItem(
                  at: IndexPath(item: index, section: 0)
              ) as? SubtitleEditorScrubTranscriptCell else {
            return nil
        }
        return cell.gapAddPresentationForTesting
    }

    var collectionSelectionCountForTesting: Int {
        collectionView.indexPathsForSelectedItems?.count ?? 0
    }

    override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        flowLayout = layout
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: frame)

        Self.staticSurfaceLedger.registerSurface(role: "subtitle_editor")
        clipsToBounds = true
        isOpaque = true
        // Owner 2026-08-05 defect #5. This surface is still visual-only for
        // every point EXCEPT the silence row's painted "+": `hitTest` returns
        // `nil` everywhere else, so scrolling, row taps, text editing and the
        // shipping row's own controls keep reaching the SwiftUI list exactly as
        // they did while this flag was `false`. The one claimed rectangle is
        // the glyph this surface drew, resolved from the same row geometry in
        // the same view — which is the only way the visible "+" can survive a
        // move, a scroll, a re-promotion or an exposure change and still be the
        // control the finger activates.
        isUserInteractionEnabled = true
        // Ancestor recognizers can cancel raw UIView touch delivery even when
        // this host wins hit testing. Own the tap with one recognizer so that
        // cancellation cannot strand the visible add button. UIKit cancels a
        // moved tap; every point outside the glyph still passes through.
        let gapAddTap = UITapGestureRecognizer(
            target: self,
            action: #selector(handleGapAddTap(_:))
        )
        gapAddTap.numberOfTouchesRequired = 1
        addGestureRecognizer(gapAddTap)
        alpha = 0
        // 661 regression (device XCUI keyboard lanes): this surface is VISUAL
        // ONLY. Promotion parks an opaque full-panel collection view over the
        // shipping SwiftUI list in both modes, and on physical iPads the AX
        // server intermittently pruned the covered list content
        // (`row.subtitle_segment.*` / `field.subtitle_segment_text.*`) from
        // the XCUI query tree — "focused subtitle text input 부재". The surface
        // must therefore be completely transparent to the accessibility tree:
        // it is not an element itself and vends no descendants (the collection
        // view and its cells never enter the AX hierarchy). Note the edit-mode
        // even-odd exposure mask is a Core Animation mask — it has NO effect
        // on accessibility, so AX transparency must not be conditioned on it.
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        collectionView.isAccessibilityElement = false
        collectionView.accessibilityElementsHidden = true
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
            .sink { [weak self] transaction in
                // The bus publisher is @MainActor. Consuming it directly keeps
                // a boundary transaction in the same display turn; an extra
                // main-queue hop measured 25-36 ms normally and 181 ms once on
                // the physical iPad even though this apply work stayed <1 ms.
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
        rowPresentation: @escaping
            SubtitleEditorScrubTranscriptRowPresentationProvider,
        rowReuseToken: SubtitleEditorScrubTranscriptRowReuseTokenProvider? = nil,
        rowHeightProvider: ((SubtitleSegment) -> CGFloat)? = nil
    ) {
        let sourceChanged = self.sourceName != sourceName
        let previousLayoutKey = self.layoutKey
        let layoutChanged = previousLayoutKey != layoutKey
        self.sourceName = sourceName
        rowPresentationProvider = rowPresentation
        rowReuseTokenProvider = rowReuseToken
        self.rowHeightProvider = rowHeightProvider
        canonicalPanelBackground = panelBackground
        if !isWholeSegmentMovePresentationActive {
            backgroundColor = panelBackground
            collectionView.backgroundColor = panelBackground
        }

        if sourceChanged || layoutChanged {
            pendingHandoffHide?.cancel()
            pendingHandoffHide = nil
            self.layoutKey = layoutKey
            if !sourceChanged, clipEditTopology != nil {
                // Layout/style reconciliation may prepare the session rows
                // again, but must not restore the saved document over them.
                clipEditPresentationsByID = Dictionary(uniqueKeysWithValues:
                    clipEditRowsByID.values.map { subtitle in
                        var row = rowPresentation(subtitle)
                        row.isGap = subtitle.isGap
                        row.panelBackgroundColor = panelBackground
                        return (subtitle.id, row)
                    })
                installPresentationRows(
                    presentations.indices.compactMap { idx in
                        rowID(at: idx).flatMap { clipEditPresentationsByID[$0] }
                    },
                    panelBackground: panelBackground,
                    focusedID: activeSubtitleID
                )
            } else {
                clearClipEditPresentation()
                let reusesRows = !sourceChanged
                    && previousLayoutKey.map { $0.sharesRowReuseScope(with: layoutKey) } == true
                    && canonicalPresentationsLayoutKey.map {
                        $0.sharesRowReuseScope(with: layoutKey)
                    } == true
                    && installIncrementalPresentations(subtitles: subtitles)
                if !reusesRows {
                    installFullPresentations(
                        subtitles: subtitles,
                        recordsStaticRebuild: true
                    )
                }
            }
            if sourceChanged {
                isScrubDriveActive = false
                isPlaybackDriveActive = false
            }
            // Promotion: the surface rests visible — a layout rebuild must not
            // flash it out. Legacy keeps the transient alpha lifecycle.
            alpha = SubtitleEditorScrubSurfacePromotionPolicy
                .surfaceRestsVisible(isPromoted: isPromoted) ? 1 : 0
        }
    }

    func configureMoveModeColors(
        panelBackground: UIColor,
        rowFill: UIColor
    ) {
        moveModePanelBackground = panelBackground
        moveModeRowFill = rowFill
    }

    func setSubtitlePresentationCoordinator(
        _ coordinator: SubtitleTimelineCommittedPresentationCoordinator?
    ) {
        guard subtitlePresentationCoordinator !== coordinator else { return }
        subtitlePresentationCoordinator?.unregister(self)
        subtitlePresentationCoordinator = coordinator
        coordinator?.register(self)
    }

    private static let maximumReconfiguredRowCount = 64

    private static func indexByID(of subtitles: [SubtitleSegment]) -> [UUID: Int] {
        var result: [UUID: Int] = [:]
        result.reserveCapacity(subtitles.count)
        for (offset, subtitle) in subtitles.enumerated() where result[subtitle.id] == nil {
            result[subtitle.id] = offset
        }
        return result
    }

    private func installFullPresentations(
        subtitles: [SubtitleSegment],
        recordsStaticRebuild: Bool
    ) {
        guard let rowPresentationProvider else { return }
        if recordsStaticRebuild {
            packetRebuildCount += 1
            Self.staticSurfaceLedger.recordRebuild(role: "subtitle_editor")
        }
        if let rowHeightProvider {
            let precomputedHeights = subtitles.map { max(1, rowHeightProvider($0)) }
            let lazySlots: [SubtitleEditorScrubTranscriptRowPresentation?] =
                Array(repeating: nil, count: subtitles.count)
            canonicalSubtitles = subtitles
            canonicalPresentations = lazySlots
            canonicalReuseTokens = Array(repeating: nil, count: subtitles.count)
            providerPanelBackgroundColor = nil
            canonicalIndexByID = Self.indexByID(of: subtitles)
            canonicalPresentationsLayoutKey = layoutKey
            isWholeSegmentMovePresentationActive = false
            installPresentationRows(
                lazySlots,
                backingSubtitles: subtitles,
                precomputedRowHeights: precomputedHeights,
                panelBackground: canonicalPanelBackground,
                focusedID: nil,
                precomputedIndexByID: canonicalIndexByID,
                mirrorsCanonicalRows: true
            )
            return
        }
        let builtPresentations = subtitles.map { subtitle in
            var presentation = rowPresentationProvider(subtitle)
            presentation.isGap = subtitle.isGap
            return presentation
        }
        canonicalSubtitles = subtitles
        canonicalPresentations = builtPresentations.map { Optional($0) }
        canonicalReuseTokens = rowReuseTokenProvider.map { subtitles.map($0) }
            ?? Array(repeating: nil, count: subtitles.count)
        providerPanelBackgroundColor = builtPresentations.first?.panelBackgroundColor
        canonicalIndexByID = Self.indexByID(of: subtitles)
        canonicalPresentationsLayoutKey = layoutKey
        isWholeSegmentMovePresentationActive = false
        installPresentationRows(
            builtPresentations.map { Optional($0) },
            backingSubtitles: subtitles,
            panelBackground: canonicalPanelBackground,
            focusedID: nil,
            mirrorsCanonicalRows: true
        )
    }

    /// Segment equality minus `index`: an insert/remove renumbers every later
    /// row, and no row packet reads the stored index (the alternate fill uses
    /// the viewport display index, carried by the reuse token).
    private static func rowPresentationInputsEqual(
        _ lhs: SubtitleSegment,
        _ rhs: SubtitleSegment
    ) -> Bool {
        lhs.id == rhs.id
            && lhs.start == rhs.start
            && lhs.end == rhs.end
            && lhs.text == rhs.text
            && lhs.speaker == rhs.speaker
            && lhs.speakerLineAssignments == rhs.speakerLineAssignments
            && lhs.speakerAvatarLinePerformances == rhs.speakerAvatarLinePerformances
            && lhs.isGap == rhs.isGap
            && lhs.source == rhs.source
    }

    /// Document or per-row visual-state change under an unchanged reuse scope:
    /// rebuild only rows whose segment or reuse token moved. Returns false
    /// (caller does the full install) whenever reuse cannot be proven.
    private func installIncrementalPresentations(
        subtitles: [SubtitleSegment]
    ) -> Bool {
        guard let rowPresentationProvider,
              let rowReuseTokenProvider,
              providerPanelBackgroundColor != nil || rowHeightProvider != nil,
              canonicalPresentations.count == canonicalSubtitles.count,
              canonicalReuseTokens.count == canonicalSubtitles.count else {
            return false
        }
        let nextIndexByID = Self.indexByID(of: subtitles)
        guard nextIndexByID.count == subtitles.count else { return false }
        var builtPresentations: [SubtitleEditorScrubTranscriptRowPresentation?] = []
        var builtTokens: [SubtitleEditorScrubTranscriptRowReuseToken?] = []
        var builtHeights: [CGFloat]? = rowHeightProvider != nil ? [] : nil
        var changedRowIndices: [Int] = []
        builtPresentations.reserveCapacity(subtitles.count)
        builtTokens.reserveCapacity(subtitles.count)
        builtHeights?.reserveCapacity(subtitles.count)
        var keepsRowOrder = subtitles.count == canonicalSubtitles.count
        var keepsRowHeights = keepsRowOrder
        for (offset, subtitle) in subtitles.enumerated() {
            let previousIndex = canonicalIndexByID[subtitle.id]
            if previousIndex != offset {
                keepsRowOrder = false
            }
            // Lazy fast path: unmaterialized off-screen rows skip both
            // `rowReuseTokenProvider` and `rowPresentationProvider` completely.
            if let rowHeightProvider,
               let previousIndex,
               canonicalPresentations[previousIndex] == nil {
                let nextHeight = max(1, rowHeightProvider(subtitle))
                if !rowHeights.indices.contains(previousIndex)
                    || rowHeights[previousIndex] != nextHeight {
                    keepsRowHeights = false
                }
                builtPresentations.append(nil)
                builtTokens.append(nil)
                builtHeights?.append(nextHeight)
                continue
            }
            let token = rowReuseTokenProvider(subtitle)
            if let previousIndex,
               var presentation = canonicalPresentations[previousIndex],
               let previousToken = canonicalReuseTokens[previousIndex],
               previousToken.matchesIgnoringParity(token),
               previousToken.displayIndexIsOdd == token.displayIndexIsOdd
                || presentation.parityRowOverlayColors != nil,
               Self.rowPresentationInputsEqual(canonicalSubtitles[previousIndex], subtitle) {
                var repaints = false
                if let providerPanelBackgroundColor,
                   presentation.panelBackgroundColor != providerPanelBackgroundColor {
                    presentation.panelBackgroundColor = providerPanelBackgroundColor
                    repaints = true
                }
                if previousToken.displayIndexIsOdd != token.displayIndexIsOdd,
                   let parityColors = presentation.parityRowOverlayColors {
                    let parityColor = token.displayIndexIsOdd
                        ? parityColors.odd : parityColors.even
                    if presentation.rowOverlayColor != parityColor {
                        presentation.rowOverlayColor = parityColor
                        repaints = true
                    }
                }
                if repaints {
                    changedRowIndices.append(offset)
                }
                builtPresentations.append(presentation)
                builtHeights?.append(max(1, presentation.rowHeight))
            } else {
                var presentation = rowPresentationProvider(subtitle)
                presentation.isGap = subtitle.isGap
                if let previousIndex,
                   let previousPresentation = canonicalPresentations[previousIndex],
                   presentation.rowHeight != previousPresentation.rowHeight {
                    keepsRowHeights = false
                } else if rowHeightProvider != nil, previousIndex == nil {
                    keepsRowHeights = false
                }
                changedRowIndices.append(offset)
                builtPresentations.append(presentation)
                builtHeights?.append(max(1, presentation.rowHeight))
            }
            builtTokens.append(token)
        }
        let presentationsMatchedCanonicalOrder = presentationsMirrorCanonicalRows
        canonicalSubtitles = subtitles
        canonicalPresentations = builtPresentations
        canonicalReuseTokens = builtTokens
        canonicalIndexByID = nextIndexByID
        canonicalPresentationsLayoutKey = layoutKey
        isWholeSegmentMovePresentationActive = false
        let preservesRowOrder = presentationsMatchedCanonicalOrder && keepsRowOrder
        installPresentationRows(
            builtPresentations,
            backingSubtitles: subtitles,
            precomputedRowHeights: builtHeights,
            panelBackground: canonicalPanelBackground,
            focusedID: nil,
            preservesRowOrder: preservesRowOrder,
            // Beyond a screenful of changed rows a single reload is cheaper
            // than per-item reconfiguration.
            reconfiguredRowIndices: preservesRowOrder && keepsRowHeights
                && changedRowIndices.count <= Self.maximumReconfiguredRowCount
                ? changedRowIndices : nil,
            precomputedIndexByID: nextIndexByID,
            mirrorsCanonicalRows: true
        )
        return true
    }

    private func installPresentationRows(
        _ nextPresentations: [SubtitleEditorScrubTranscriptRowPresentation?],
        backingSubtitles: [SubtitleSegment] = [],
        precomputedRowHeights: [CGFloat]? = nil,
        panelBackground: UIColor,
        focusedID: UUID?,
        revealsFocusedRow: Bool = false,
        preservesRowOrder: Bool = false,
        reconfiguredRowIndices: [Int]? = nil,
        precomputedIndexByID: [UUID: Int]? = nil,
        mirrorsCanonicalRows: Bool = false
    ) {
        let preservedOffset = collectionView.contentOffset.y
        // Must be set BEFORE `reloadData()` / `layoutIfNeeded()` so lazy cells
        // materialized inside that synchronous layout pass populate
        // `canonicalPresentations` and `canonicalReuseTokens`.
        presentationsMirrorCanonicalRows = mirrorsCanonicalRows
        // Callers pass these only when the incoming rows keep the current
        // UUID order (and, for metrics, every row height). Revalidate counts so
        // a stale flag can never keep an index or layout for different rows.
        let keepsIndexByID = preservesRowOrder
            && presentations.count == nextPresentations.count
            && indexByID.count == nextPresentations.count
        let keepsRowMetrics = keepsIndexByID
            && reconfiguredRowIndices != nil
            && rowHeights.count == nextPresentations.count
            && rowMidpointOffsets.count == nextPresentations.count
        presentations = nextPresentations
        presentationSubtitles = backingSubtitles
        if !keepsRowMetrics {
            if let precomputedRowHeights,
               precomputedRowHeights.count == presentations.count {
                rowHeights = precomputedRowHeights.map { max(1, $0) }
            } else {
                rowHeights = presentations.enumerated().map { idx, presentation in
                    if let presentation {
                        return max(1, presentation.rowHeight)
                    }
                    if let rowHeightProvider, backingSubtitles.indices.contains(idx) {
                        return max(1, rowHeightProvider(backingSubtitles[idx]))
                    }
                    return SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
                }
            }
            var accumulatedHeight: CGFloat = 0
            rowMidpointOffsets = rowHeights.map { rowHeight in
                let midpoint = accumulatedHeight + rowHeight / 2
                accumulatedHeight += rowHeight
                return midpoint
            }
            rowHeightSum = accumulatedHeight
        }
        if !keepsIndexByID {
            // Canonical rows already carry this exact UUID -> row map; a count
            // match proves the IDs are unique and cover every row.
            if let precomputedIndexByID,
               precomputedIndexByID.count == presentations.count {
                indexByID = precomputedIndexByID
            } else {
                var builtIndex: [UUID: Int] = [:]
                builtIndex.reserveCapacity(presentations.count)
                for offset in presentations.indices {
                    if let id = rowID(at: offset) {
                        builtIndex[id] = offset
                    }
                }
                indexByID = builtIndex
            }
        }
        let previousActiveSubtitleID = activeSubtitleID
        activeSubtitleID = focusedID
        backgroundColor = panelBackground
        collectionView.backgroundColor = panelBackground
        UIView.performWithoutAnimation {
            if keepsRowMetrics, var reconfiguredRowIndices {
                // A focus move must also repaint the row that loses focus,
                // which a full reload used to reset implicitly.
                if previousActiveSubtitleID != focusedID {
                    for id in [previousActiveSubtitleID, focusedID] {
                        if let id, let index = indexByID[id] {
                            reconfiguredRowIndices.append(index)
                        }
                    }
                }
                // Same rows, order and heights: the flow layout is still exact,
                // so re-ask only the changed rows (mounted or prefetched) instead
                // of reloading and re-laying out the whole collection.
                let indexPaths = Set(reconfiguredRowIndices)
                    .filter { presentations.indices.contains($0) }
                    .map { IndexPath(item: $0, section: 0) }
                if !indexPaths.isEmpty {
                    collectionView.reconfigureItems(at: indexPaths)
                }
            } else {
                collectionView.reloadData()
                flowLayout.invalidateLayout()
                collectionView.layoutIfNeeded()
            }
            let maximumOffset = max(
                0,
                collectionView.contentSize.height - collectionView.bounds.height
            )
            collectionView.setContentOffset(
                CGPoint(x: 0, y: min(max(0, preservedOffset), maximumOffset)),
                animated: false
            )
            if revealsFocusedRow,
               let focusedID,
               let focusedIndex = indexByID[focusedID],
               let attributes = flowLayout.layoutAttributesForItem(
                   at: IndexPath(item: focusedIndex, section: 0)
               ) {
                let visibleBounds = CGRect(
                    origin: collectionView.contentOffset,
                    size: collectionView.bounds.size
                )
                var revealedOffset = collectionView.contentOffset.y
                if attributes.frame.minY < visibleBounds.minY {
                    revealedOffset = attributes.frame.minY
                } else if attributes.frame.maxY > visibleBounds.maxY {
                    revealedOffset = attributes.frame.maxY
                        - collectionView.bounds.height
                }
                collectionView.setContentOffset(
                    CGPoint(
                        x: 0,
                        y: min(max(0, revealedOffset), maximumOffset)
                    ),
                    animated: false
                )
                // The move owner must expose and paint the moving UUID before
                // this input callback returns. Setting the offset alone does
                // not make UICollectionView realize the newly admitted cell
                // until a later layout pass, which left the editor highlight
                // one row behind the timeline move block.
                collectionView.layoutIfNeeded()
            }
        }
        updateVisibleFocusChrome(previousIndex: nil, nextIndex: focusedID.flatMap { indexByID[$0] })
        updateExposureMask()
        setNeedsLayout()
    }

    var subtitlePresentationConsumerDiagnosticRole: String {
        "subtitle_editor_transcript_host"
    }

    func setSubtitlePresentationActive(_ isActive: Bool) {
        subtitlePresentationIsActive = isActive
    }

    func applyCommittedSubtitlePresentation(
        _ packet: SubtitleTimelineCommittedPresentationPacket
    ) -> SubtitleTimelineCommittedPresentationReceipt {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let targetSnapshot = packet.effectiveTimelineLaneSnapshot
        let targetRevision = packet.effectiveTimelineLaneRevision
        guard subtitlePresentationIsActive,
              let rowPresentationProvider else {
            return SubtitleTimelineCommittedPresentationReceipt(
                applied: false,
                revision: targetRevision,
                elapsedMilliseconds: 0,
                visibleNodeCount: collectionView.visibleCells.count
            )
        }
        let fps = FrameClockSync.normalizeFPS(targetSnapshot.fps)
        let nextSubtitles: [SubtitleSegment]
        let nextPresentations: [SubtitleEditorScrubTranscriptRowPresentation?]
        let nextTokens: [SubtitleEditorScrubTranscriptRowReuseToken?]
        var nextHeights: [CGFloat]? = rowHeightProvider != nil ? [] : nil
        var preservesCanonicalOrder = false
        var reconfiguredCanonicalRowIndices: [Int]?
        let presentationsMatchedCanonicalOrder = presentationsMirrorCanonicalRows
        if clipEditTopology == nil {
            // One ordered pass in snapshot order over the canonical rows it
            // still contains. A row whose relocated timing is unchanged is the
            // identical value, so its packet is reused instead of rebuilt;
            // rebuilding all ~2,000 packets was the whole commit budget.
            let reusesPackets = canonicalPresentationsLayoutKey == layoutKey
                && canonicalPresentations.count == canonicalSubtitles.count
            var keepsCanonicalOrder = true
            var keepsRowHeights = reusesPackets
            var changedRowIndices: [Int] = []
            var subtitlesInOrder: [SubtitleSegment] = []
            var presentationsInOrder: [SubtitleEditorScrubTranscriptRowPresentation?] = []
            var tokensInOrder: [SubtitleEditorScrubTranscriptRowReuseToken?] = []
            subtitlesInOrder.reserveCapacity(canonicalSubtitles.count)
            presentationsInOrder.reserveCapacity(canonicalSubtitles.count)
            tokensInOrder.reserveCapacity(canonicalSubtitles.count)
            nextHeights?.reserveCapacity(canonicalSubtitles.count)
            let tokensMirrorCanonicalRows = canonicalReuseTokens.count == canonicalSubtitles.count
            for snapshot in targetSnapshot.segments {
                guard let index = canonicalIndexByID[snapshot.id] else { continue }
                if index != subtitlesInOrder.count {
                    keepsCanonicalOrder = false
                }
                let segment = canonicalSubtitles[index]
                let start = SubtitleTimeEditing.signedTime(for: snapshot.startFrame, fps: fps)
                let end = SubtitleTimeEditing.signedTime(for: snapshot.endFrame, fps: fps)
                if reusesPackets, segment.start == start, segment.end == end {
                    if var presentation = canonicalPresentations[index] {
                        if presentation.panelBackgroundColor != canonicalPanelBackground {
                            presentation.panelBackgroundColor = canonicalPanelBackground
                            changedRowIndices.append(subtitlesInOrder.count)
                        }
                        presentationsInOrder.append(presentation)
                        nextHeights?.append(max(1, presentation.rowHeight))
                    } else {
                        presentationsInOrder.append(nil)
                        let fallbackHeight = rowHeights.indices.contains(index)
                            ? rowHeights[index]
                            : SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
                        nextHeights?.append(max(1, rowHeightProvider?(segment) ?? fallbackHeight))
                    }
                    subtitlesInOrder.append(segment)
                    tokensInOrder.append(
                        tokensMirrorCanonicalRows ? canonicalReuseTokens[index] : nil
                    )
                    continue
                }
                let relocated = segment.relocatingForClipReorder(
                    id: segment.id,
                    index: segment.index,
                    start: start,
                    end: end
                )
                if let rowHeightProvider, canonicalPresentations[index] == nil {
                    subtitlesInOrder.append(relocated)
                    presentationsInOrder.append(nil)
                    tokensInOrder.append(nil)
                    let h = max(1, rowHeightProvider(relocated))
                    if keepsRowHeights, rowHeights.indices.contains(index), h != rowHeights[index] {
                        keepsRowHeights = false
                    }
                    nextHeights?.append(h)
                    continue
                }
                var presentation = rowPresentationProvider(relocated)
                presentation.isGap = relocated.isGap
                presentation.panelBackgroundColor = canonicalPanelBackground
                if keepsRowHeights,
                   let previous = canonicalPresentations[index],
                   presentation.rowHeight != previous.rowHeight {
                    keepsRowHeights = false
                }
                changedRowIndices.append(subtitlesInOrder.count)
                subtitlesInOrder.append(relocated)
                presentationsInOrder.append(presentation)
                nextHeights?.append(max(1, presentation.rowHeight))
                tokensInOrder.append(nil)
            }
            nextSubtitles = subtitlesInOrder
            nextPresentations = presentationsInOrder
            nextTokens = tokensInOrder
            preservesCanonicalOrder = keepsCanonicalOrder
                && subtitlesInOrder.count == canonicalSubtitles.count
            // Beyond a screenful of changed rows a single reload is cheaper
            // than per-item reconfiguration.
            if preservesCanonicalOrder, keepsRowHeights,
               changedRowIndices.count <= Self.maximumReconfiguredRowCount {
                reconfiguredCanonicalRowIndices = changedRowIndices
            }
        } else {
            // The packet already owns the display order. Walk it once instead
            // of indexing it twice and sorting the same IDs again.
            nextSubtitles = targetSnapshot.segments.compactMap { snapshot -> SubtitleSegment? in
                guard let segment = clipEditRowsByID[snapshot.id] else { return nil }
                return segment.relocatingForClipReorder(
                    id: segment.id,
                    index: segment.index,
                    start: SubtitleTimeEditing.signedTime(for: snapshot.startFrame, fps: fps),
                    end: SubtitleTimeEditing.signedTime(for: snapshot.endFrame, fps: fps)
                )
            }
            nextPresentations = nextSubtitles.map { subtitle in
                var presentation = rowPresentationProvider(subtitle)
                presentation.isGap = subtitle.isGap
                presentation.panelBackgroundColor = canonicalPanelBackground
                return Optional(presentation)
            }
            nextHeights = nil
            nextTokens = Array(repeating: nil, count: nextSubtitles.count)
        }
        canonicalSubtitles = nextSubtitles
        canonicalPresentations = nextPresentations
        canonicalReuseTokens = nextTokens
        if !preservesCanonicalOrder {
            canonicalIndexByID = Self.indexByID(of: nextSubtitles)
        }
        canonicalPresentationsLayoutKey = layoutKey
        clearClipEditPresentation()
        lastLivePresentationGeneration = 0
        isWholeSegmentMovePresentationActive = false
        installPresentationRows(
            nextPresentations,
            backingSubtitles: nextSubtitles,
            precomputedRowHeights: nextHeights,
            panelBackground: canonicalPanelBackground,
            focusedID: packet.selectedSegmentID,
            preservesRowOrder: presentationsMatchedCanonicalOrder
                && preservesCanonicalOrder,
            reconfiguredRowIndices: presentationsMatchedCanonicalOrder
                ? reconfiguredCanonicalRowIndices : nil,
            precomputedIndexByID: canonicalIndexByID,
            mirrorsCanonicalRows: true
        )
        return SubtitleTimelineCommittedPresentationReceipt(
            applied: true,
            revision: targetRevision,
            elapsedMilliseconds: max(
                0,
                ProcessInfo.processInfo.systemUptime - startedAt
            ) * 1_000,
            visibleNodeCount: collectionView.visibleCells.count
        )
    }

    func applyLiveSubtitlePresentation(
        _ packet: SubtitleTimelineLivePresentationPacket
    ) -> SubtitleTimelineLivePresentationReceipt {
        let startedAt = ProcessInfo.processInfo.systemUptime
        guard subtitlePresentationIsActive,
              packet.generation >= lastLivePresentationGeneration else {
            return SubtitleTimelineLivePresentationReceipt(
                applied: false,
                generation: packet.generation,
                elapsedMilliseconds: 0,
                visibleNodeCount: collectionView.visibleCells.count
            )
        }
        lastLivePresentationGeneration = packet.generation
        if packet.phase == .cancelled {
            clearClipEditPresentation()
            isWholeSegmentMovePresentationActive = false
            installPresentationRows(
                canonicalPresentations,
                backingSubtitles: canonicalSubtitles,
                panelBackground: canonicalPanelBackground,
                focusedID: packet.selectedSegmentID,
                mirrorsCanonicalRows: true
            )
        } else if packet.clipEditTopology != nil {
            let applied = applyClipEditPresentation(packet)
            return .init(applied: applied, generation: packet.generation,
                         elapsedMilliseconds: (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000,
                         visibleNodeCount: collectionView.visibleCells.count)
        } else if packet.visualKind.isWholeSegmentMove {
            isWholeSegmentMovePresentationActive = true
            applyWholeSegmentMovePresentation(packet)
        }
        return SubtitleTimelineLivePresentationReceipt(
            applied: true,
            generation: packet.generation,
            elapsedMilliseconds: max(
                0,
                ProcessInfo.processInfo.systemUptime - startedAt
            ) * 1_000,
            visibleNodeCount: collectionView.visibleCells.count
        )
    }

    private func clearClipEditPresentation() {
        clipEditTopology = nil
        clipEditRowsByID.removeAll(keepingCapacity: true)
        clipEditPresentationsByID.removeAll(keepingCapacity: true)
        clipEditRangesByID.removeAll(keepingCapacity: true)
    }

    private func applyClipEditPresentation(_ packet: SubtitleTimelineLivePresentationPacket) -> Bool {
        guard let topology = packet.clipEditTopology, let rowPresentationProvider,
              packet.orderedFrameRangeTopologyID == topology.id,
              packet.orderedFrameRangeSegmentIDs.count == topology.subtitles.count,
              packet.orderedFrameRanges.count == topology.subtitles.count,
              packet.presentationOrderRowOffsets.count == topology.subtitles.count,
              Set(packet.presentationOrderRowOffsets) == Set(topology.subtitles.indices),
              packet.orderedFrameRangeSegmentIDs == topology.snapshot.segments.map(\.id) else {
            return false
        }
        if clipEditTopology?.id != topology.id {
            guard Set(topology.subtitles.map(\.id)).count == topology.subtitles.count else { return false }
            clipEditTopology = topology
            clipEditRowsByID = Dictionary(uniqueKeysWithValues: topology.subtitles.map { ($0.id, $0) })
            clipEditPresentationsByID = Dictionary(uniqueKeysWithValues: topology.subtitles.map { subtitle in
                var row = rowPresentationProvider(subtitle)
                row.isGap = subtitle.isGap
                row.panelBackgroundColor = canonicalPanelBackground
                return (subtitle.id, row)
            })
            clipEditRangesByID = [:]
            installPresentationRows(
                topology.subtitles.compactMap { clipEditPresentationsByID[$0.id] },
                panelBackground: canonicalPanelBackground, focusedID: packet.selectedSegmentID
            )
        }
        for (offset, id) in packet.orderedFrameRangeSegmentIDs.enumerated() {
            let range = packet.orderedFrameRanges[offset]
            guard clipEditRangesByID[id] != range, let original = clipEditRowsByID[id] else { continue }
            let subtitle = original.relocatingForClipReorder(
                id: id, index: original.index,
                start: SubtitleTimeEditing.signedTime(for: range.startFrame, fps: topology.snapshot.fps),
                end: SubtitleTimeEditing.signedTime(for: range.endFrame, fps: topology.snapshot.fps)
            )
            var row = rowPresentationProvider(subtitle)
            row.isGap = subtitle.isGap
            row.panelBackgroundColor = canonicalPanelBackground
            clipEditRowsByID[id] = subtitle
            clipEditPresentationsByID[id] = row
            clipEditRangesByID[id] = range
        }
        let orderedIDs = packet.presentationOrderRowOffsets.map { packet.orderedFrameRangeSegmentIDs[$0] }
        let previousIndices = indexByID
        presentationsMirrorCanonicalRows = false
        var moves: [(Int, Int)] = []
        var height: CGFloat = 0
        for (index, id) in orderedIDs.enumerated() {
            guard let row = clipEditPresentationsByID[id], let oldIndex = previousIndices[id] else { return false }
            if oldIndex != index { moves.append((oldIndex, index)) }
            presentations[index] = row
            rowHeights[index] = max(1, row.rowHeight)
            rowMidpointOffsets[index] = height + rowHeights[index] / 2
            height += rowHeights[index]
            indexByID[id] = index
        }
        rowHeightSum = height
        activeSubtitleID = packet.selectedSegmentID
        UIView.performWithoutAnimation {
            if !moves.isEmpty {
                collectionView.performBatchUpdates {
                    for (from, to) in moves {
                        collectionView.moveItem(at: IndexPath(item: from, section: 0),
                                                to: IndexPath(item: to, section: 0))
                    }
                }
                flowLayout.invalidateLayout()
                collectionView.layoutIfNeeded()
            }
            for case let cell as SubtitleEditorScrubTranscriptCell in collectionView.visibleCells {
                guard let index = collectionView.indexPath(for: cell)?.item,
                      let row = resolvedPresentation(at: index) else { continue }
                cell.configure(presentation: row, selected: row.id == activeSubtitleID,
                               synchronizedTextState: synchronizedTextState)
            }
        }
        updateExposureMask()
        return true
    }

    private func applyWholeSegmentMovePresentation(
        _ packet: SubtitleTimelineLivePresentationPacket
    ) {
        guard let rowPresentationProvider else { return }
        let fps = FrameClockSync.normalizeFPS(
            layoutKey?.visualState.timelineMarkersFPS ?? FrameClockSync.defaultFPS
        )
        let movedSubtitles = canonicalSubtitles.map { segment in
            guard let range = packet.frameRanges[segment.id] else { return segment }
            return segment.relocatingForClipReorder(
                id: segment.id,
                index: segment.index,
                start: SubtitleTimeEditing.signedTime(for: range.startFrame, fps: fps),
                end: SubtitleTimeEditing.signedTime(for: range.endFrame, fps: fps)
            )
        }.sorted { lhs, rhs in
            let lhsRange = FrameClockSync.segmentFrameRange(for: lhs, fps: fps)
            let rhsRange = FrameClockSync.segmentFrameRange(for: rhs, fps: fps)
            if lhsRange.lowerBound != rhsRange.lowerBound {
                return lhsRange.lowerBound < rhsRange.lowerBound
            }
            if lhsRange.upperBound != rhsRange.upperBound {
                return lhsRange.upperBound < rhsRange.upperBound
            }
            return lhs.index < rhs.index
        }
        var canonicalByID: [UUID: SubtitleEditorScrubTranscriptRowPresentation] = [:]
        canonicalByID.reserveCapacity(canonicalPresentations.count)
        for case let presentation? in canonicalPresentations {
            canonicalByID[presentation.id] = presentation
        }
        let livePresentations = movedSubtitles.map { subtitle ->
            SubtitleEditorScrubTranscriptRowPresentation? in
            if packet.frameRanges[subtitle.id] != nil {
                var presentation = rowPresentationProvider(subtitle)
                presentation.isGap = subtitle.isGap
                presentation.panelBackgroundColor = moveModePanelBackground
                presentation.rowOverlayColor = subtitle.id == packet.movingSegmentID
                    ? moveModeRowFill
                    : nil
                return presentation
            } else if var canonical = canonicalByID[subtitle.id] {
                canonical.panelBackgroundColor = moveModePanelBackground
                canonical.rowOverlayColor = subtitle.id == packet.movingSegmentID
                    ? moveModeRowFill
                    : nil
                return canonical
            } else if rowHeightProvider != nil {
                return nil
            } else {
                var presentation = rowPresentationProvider(subtitle)
                presentation.isGap = subtitle.isGap
                presentation.panelBackgroundColor = moveModePanelBackground
                presentation.rowOverlayColor = subtitle.id == packet.movingSegmentID
                    ? moveModeRowFill
                    : nil
                return presentation
            }
        }
        installPresentationRows(
            livePresentations,
            backingSubtitles: movedSubtitles,
            panelBackground: moveModePanelBackground,
            focusedID: packet.movingSegmentID,
            revealsFocusedRow: true
        )
    }

    /// Equality-guarded promotion update: at rest this is comparisons only.
    func configurePromotion(
        _ state: SubtitleEditorScrubTranscriptPromotionState,
        scrollDriver: SubtitleEditorScrollDriver?
    ) {
        let didEndPlaybackDrive = isPlaybackDriveActive
            && !state.isPlaybackFollowActive
        if didEndPlaybackDrive {
            isPlaybackDriveActive = false
            isScrubDriveActive = false
            collectionView.layer.removeAllAnimations()
        }
        isPromoted = state.isPromoted
        usesEditModeRowPresentation = state.usesEditModeRowPresentation
        guard isPromoted else {
            isPlaybackDriveActive = false
            isScrubDriveActive = false
            if layer.mask != nil { layer.mask = nil }
            return
        }
        if alpha != 1 {
            alpha = 1
        }
        if SubtitleEditorScrubSurfacePromotionPolicy.mirrorsShippingScroll(
            isPromoted: isPromoted
        ), mirrorScrollDriver !== scrollDriver {
            mirrorScrollDriver = scrollDriver
            scrollDriver?.onScrollOffsetChangedForScrubMirror = { [weak self] offsetY in
                self?.applyMirroredContentOffset(offsetY)
            }
            if let offsetY = scrollDriver?.currentContentOffsetY {
                applyMirroredContentOffset(offsetY)
            }
        }
        if didEndPlaybackDrive,
           let offsetY = scrollDriver?.currentContentOffsetY {
            applyMirroredContentOffset(offsetY)
        }
        // During playback drive the transcript follows the bus itself; the
        // panel no longer re-renders per boundary (PLB928R249), so its mirrored
        // row can be one boundary old and must not pull the focus back.
        if !isScrubDriveActive, !isPlaybackDriveActive,
           activeSubtitleID != state.mirroredActiveSubtitleID {
            applyMirroredSelection(state.mirroredActiveSubtitleID)
        }
        let exposureChanged = exposedRowID != state.exposedRowID
            || abs(exposedRowExtensionHeight - state.exposedRowExtensionHeight) > 0.5
        exposedRowID = state.exposedRowID
        exposedRowExtensionHeight = state.exposedRowExtensionHeight
        if exposureChanged {
            updateExposureMask()
        }
    }

    /// At rest the shipping list is the scroll authority; the retained
    /// transcript translates to the identical offset inside the same KVO turn.
    /// During normal playback, an active finger/trackpad/scrollbar gesture also
    /// wins over playback follow so the visible rows and scrollbar cannot split
    /// into two different positions.
    private func applyMirroredContentOffset(_ offsetY: CGFloat) {
        let manualPlaybackOverride = isPlaybackDriveActive
            && (mirrorScrollDriver?.isManualScrollActive ?? false)
        guard isPromoted,
              !isScrubDriveActive || manualPlaybackOverride else { return }
        let contentHeight = flowLayout.sectionInset.top
            + rowHeightSum
            + flowLayout.sectionInset.bottom
        let maximumOffsetY = max(0, contentHeight - collectionView.bounds.height)
        let targetY = min(max(0, offsetY), maximumOffsetY)
        if abs(collectionView.contentOffset.y - targetY) > 0.01 {
            UIView.performWithoutAnimation {
                collectionView.setContentOffset(
                    CGPoint(x: 0, y: targetY),
                    animated: false
                )
            }
        }
        updateExposureMask()
    }

    /// Selection chrome mirror for the resting surface. Positioning stays with
    /// the shipping list — only the painted focus row moves here.
    private func applyMirroredSelection(_ nextID: UUID?) {
        let previousIndex = activeSubtitleID.flatMap { indexByID[$0] }
        let nextIndex = nextID.flatMap { indexByID[$0] }
        activeSubtitleID = nextID
        updateVisibleFocusChrome(
            previousIndex: previousIndex,
            nextIndex: nextIndex
        )
        updateExposureMask()
    }

    /// Only the old/new visible cells can change at one boundary. An offscreen
    /// destination receives the same focus truth from `activeSubtitleID` when
    /// collection centering materializes it.
    private func updateVisibleFocusChrome(
        previousIndex: Int?,
        nextIndex: Int?
    ) {
        if let previousIndex,
           previousIndex != nextIndex,
           presentations.indices.contains(previousIndex),
           let cell = collectionView.cellForItem(
               at: IndexPath(item: previousIndex, section: 0)
           ) as? SubtitleEditorScrubTranscriptCell {
            cell.setFocusChrome(false)
        }
        if let nextIndex,
           presentations.indices.contains(nextIndex),
           let cell = collectionView.cellForItem(
               at: IndexPath(item: nextIndex, section: 0)
           ) as? SubtitleEditorScrubTranscriptCell {
            cell.setFocusChrome(true)
        }
    }

    /// The transparent window this surface currently opens onto the live
    /// shipping row (edit mode), in host coordinates. `nil` when the surface
    /// owns every row. One resolution feeds both the mask and the gap-add hit
    /// test, so what the finger reaches can never disagree with what the eye
    /// sees through the window.
    private func exposureWindowRect() -> CGRect? {
        guard SubtitleEditorScrubSurfacePromotionPolicy.exposesLiveFocusRow(
            isPromoted: isPromoted,
            usesEditModeRowPresentation: usesEditModeRowPresentation
        ),
        let exposedRowID,
        let index = indexByID[exposedRowID],
        rowHeights.indices.contains(index),
        bounds.width > 0,
        bounds.height > 0 else {
            return nil
        }
        let rowMinY = flowLayout.sectionInset.top
            + rowMidpointOffsets[index]
            - rowHeights[index] / 2
            - collectionView.contentOffset.y
        return CGRect(
            x: 0,
            y: rowMinY,
            width: bounds.width,
            height: rowHeights[index] + max(0, exposedRowExtensionHeight)
        )
    }

    /// Even-odd mask that windows the live shipping focus row (edit mode).
    /// O(1): two rects from the precomputed row offsets.
    private func updateExposureMask() {
        guard let windowRect = exposureWindowRect() else {
            if layer.mask != nil {
                layer.mask = nil
            }
            return
        }
        let path = UIBezierPath(rect: bounds)
        path.append(UIBezierPath(rect: windowRect))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        exposureMaskLayer.frame = bounds
        exposureMaskLayer.fillRule = .evenOdd
        exposureMaskLayer.path = path.cgPath
        CATransaction.commit()
        if layer.mask !== exposureMaskLayer {
            layer.mask = exposureMaskLayer
        }
    }

    // MARK: - Silence "+" ownership (owner 2026-08-05 defect #5)

    /// Rows are stacked in one column, so the row under a point is a binary
    /// search over the precomputed midpoints — no layout query, no O(n) scan,
    /// safe to run from `hitTest`.
    private func rowIndex(atContentY contentY: CGFloat) -> Int? {
        guard !rowMidpointOffsets.isEmpty,
              rowHeights.count == rowMidpointOffsets.count else { return nil }
        var low = 0
        var high = rowMidpointOffsets.count - 1
        while low <= high {
            let middle = (low + high) / 2
            let center = rowMidpointOffsets[middle]
            let half = rowHeights[middle] / 2
            if contentY < center - half {
                high = middle - 1
            } else if contentY > center + half {
                low = middle + 1
            } else {
                return middle
            }
        }
        return nil
    }

    /// The painted silence "+" under `point`, or `nil` when this surface must
    /// stand aside. Resolved from THIS surface's own row geometry — the same
    /// offsets the cell drew with — so a move, a scroll mirror, a re-promotion
    /// or a changed exposure window moves the glyph and its touch target
    /// together by construction.
    func gapAddHitTarget(at point: CGPoint) -> GapAddHitTarget? {
        gapAddHitTarget(at: point, reportingMissAs: nil)
    }

    private func gapAddHitTarget(
        at point: CGPoint,
        reportingMissAs missReason: String?
    ) -> GapAddHitTarget? {
        guard isPromoted,
              alpha > 0,
              bounds.width > 0,
              bounds.contains(point) else {
            return nil
        }
        let contentY = point.y
            + collectionView.contentOffset.y
            - flowLayout.sectionInset.top
        guard let index = rowIndex(atContentY: contentY),
              let presentation = resolvedPresentation(at: index),
              presentation.gapPrimaryActionText != nil,
              presentation.gapActionIsEnabled else {
            return nil
        }
        let rowRect = CGRect(
            x: 0,
            y: flowLayout.sectionInset.top
                + rowMidpointOffsets[index]
                - rowHeights[index] / 2
                - collectionView.contentOffset.y,
            width: bounds.width,
            height: rowHeights[index]
        )
        let slot = SubtitleEditorSilenceAddControlSlot.paintedGlyphAndHitTarget(
            inRow: rowRect
        )
        guard slot.hitTarget.contains(point) else {
            if let missReason {
                noteDeclinedGapAddTouch(
                    at: point,
                    rowIndex: index,
                    hitTarget: slot.hitTarget,
                    reason: missReason
                )
            }
            return nil
        }
        // The promoted host keeps this shared action rectangle even when edit
        // mode exposes the live focus row through its visual mask. That row can
        // be read-only at the current zoom; this host still routes the visible
        // "+" through the canonical add callback. Every other point in the
        // exposed row continues to pass through unchanged.
        return GapAddHitTarget(
            index: index,
            id: presentation.id,
            hitTarget: slot.hitTarget,
            paintedGlyph: slot.glyph
        )
    }

    /// Owner-requested arbitration record: a touch that landed on a silence
    /// row near the painted "+" and was NOT taken by it. Bounded — only inside
    /// the diagnostic band, and at most one record per
    /// `gapAddDeclineLogMinimumInterval`.
    private func noteDeclinedGapAddTouch(
        at point: CGPoint,
        rowIndex: Int,
        hitTarget: CGRect,
        reason: String
    ) {
        guard hitTarget.insetBy(
            dx: -Self.gapAddMissDiagnosticMargin,
            dy: -Self.gapAddMissDiagnosticMargin
        ).contains(point) else {
            return
        }
        let now = CACurrentMediaTime()
        guard now - lastDeclinedGapAddLogTime
                >= Self.gapAddDeclineLogMinimumInterval else {
            return
        }
        lastDeclinedGapAddLogTime = now
        AutomationLogger.shared.log(
            "silence_add_tap_missed",
            fields: [
                "surface": .string("retained_transcript"),
                "consumed_by": .string(reason),
                "row_index": .int(rowIndex),
                "local_x": .double(Double(point.x)),
                "local_y": .double(Double(point.y)),
                "target_min_x": .double(Double(hitTarget.minX)),
                "target_max_x": .double(Double(hitTarget.maxX)),
                "target_min_y": .double(Double(hitTarget.minY)),
                "target_max_y": .double(Double(hitTarget.maxY)),
                "dx_from_target_center": .double(
                    Double(point.x - hitTarget.midX)
                ),
                "dy_from_target_center": .double(
                    Double(point.y - hitTarget.midY)
                ),
                "uses_edit_mode_row_presentation": .bool(
                    usesEditModeRowPresentation
                ),
                "has_exposure_window": .bool(exposureWindowRect() != nil),
                "content_offset_y": .double(
                    Double(collectionView.contentOffset.y)
                )
            ]
        )
    }

    /// Visual-only for every point except a painted silence "+". Returning
    /// `nil` here is what keeps the shipping list reachable: UIKit continues
    /// the search into the SwiftUI hierarchy underneath exactly as it did when
    /// this whole view was non-interactive.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // Only a real finger arms the arbitration record; pointer hover and
        // internal probes must not write diagnostics.
        let missReason = event?.type == .touches ? "row_chrome" : nil
        guard gapAddHitTarget(at: point, reportingMissAs: missReason) != nil else {
            return nil
        }
        return self
    }

    @objc private func handleGapAddTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended,
              let target = gapAddHitTarget(at: recognizer.location(in: self)) else {
            return
        }
        // One gesture owns the commit; raw touch-up is deliberately not a
        // second route. Publish through the canonical callback in this turn.
        performGapAdd(target)
    }

    /// Test seam for the same commit used by the tap recognizer.
    func performGapAdd(_ target: GapAddHitTarget) {
        AutomationLogger.shared.log(
            "silence_add_tap_consumed",
            fields: [
                "surface": .string("retained_transcript"),
                "row_index": .int(target.index),
                "segment_id": .string(target.id.uuidString),
                "target_center_x": .double(Double(target.hitTarget.midX)),
                "target_center_y": .double(Double(target.hitTarget.midY)),
                "painted_glyph_center_x": .double(
                    Double(target.paintedGlyph.midX)
                ),
                "painted_glyph_center_y": .double(
                    Double(target.paintedGlyph.midY)
                ),
                "uses_edit_mode_row_presentation": .bool(
                    usesEditModeRowPresentation
                )
            ]
        )
        onGapAddTapped?(target.id)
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
           let index = indexByID[activeSubtitleID],
           isScrubDriveActive || !isPromoted {
            // Legacy (and a live scrub drive) re-centers on geometry change.
            // A promoted resting surface keeps the shipping list's mirrored
            // offset instead of yanking the viewport back to the focus row.
            centerRow(at: index)
        } else if isPromoted,
                  let offsetY = mirrorScrollDriver?.currentContentOffsetY {
            applyMirroredContentOffset(offsetY)
        }
        updateExposureMask()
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
        guard let presentation = resolvedPresentation(at: indexPath.item) else {
            return cell
        }
        cell.configure(
            presentation: presentation,
            selected: presentation.id == activeSubtitleID,
            synchronizedTextState: synchronizedTextState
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
        guard transaction.sourceName == sourceName else {
            return
        }
        if transaction.presentationSource == .playback {
            guard SubtitleEditorScrubSurfacePromotionPolicy
                .consumesPlaybackTransactions(
                    isPromoted: isPromoted,
                    usesEditModeRowPresentation: usesEditModeRowPresentation
                ) else {
                return
            }
            isPlaybackDriveActive = true
            isScrubDriveActive = true
            pendingHandoffHide?.cancel()
            pendingHandoffHide = nil
            if mirrorScrollDriver?.isManualScrollActive == true {
                // The shipping list receives the user's pan/trackpad/scrollbar
                // movement first. Keep playback selection current, but never
                // recenter over that same input callback. KVO mirrors the exact
                // offset above; the next playback boundary after the gesture
                // settles resumes normal retained follow.
                applyMirroredSelection(
                    transaction.activeSubtitleID
                        ?? transaction.activeSubtitleSegment?.id
                )
                if let offsetY = mirrorScrollDriver?.currentContentOffsetY {
                    applyMirroredContentOffset(offsetY)
                }
                AutomationLogger.shared.log(
                    "subtitle_editor_playback_manual_scroll_applied",
                    fields: [
                        "project_frame": .int(transaction.currentFrame),
                        "active_subtitle_id": .string(
                            transaction.activeSubtitleID?.uuidString ?? ""
                        ),
                        "retained_offset_y": .double(
                            Double(collectionView.contentOffset.y)
                        ),
                        "shipping_offset_y": .double(
                            Double(
                                mirrorScrollDriver?.currentContentOffsetY ?? 0
                            )
                        ),
                        "manual_scroll_won": .bool(true),
                        "surface": .string("retained_transcript")
                    ]
                )
                return
            }
            // SwiftUI may publish the mirrored selection before this queued
            // main-thread sink runs. Force the retained offset even when that
            // earlier comparison already installed the same row id.
            MainActorStallProbe.shared.beginScope(
                "subtitle_editor_playback_retained_follow"
            )
            let followStarted = ProcessInfo.processInfo.systemUptime
            let queueWaitMilliseconds = max(
                0,
                (followStarted - transaction.publishedUptime) * 1_000
            )
            applyFocusedRow(from: transaction, forceCenter: true)
            lastFocusedRowTotalMilliseconds = max(
                0,
                (ProcessInfo.processInfo.systemUptime - followStarted) * 1_000
            )
            MainActorStallProbe.shared.endScope(
                "subtitle_editor_playback_retained_follow"
            )
            AutomationLogger.shared.log(
                "subtitle_editor_playback_retained_follow_applied",
                fields: [
                    "project_frame": .int(transaction.currentFrame),
                    "active_subtitle_id": .string(
                        transaction.activeSubtitleID?.uuidString ?? ""
                    ),
                    "retained_offset_y": .double(
                        Double(collectionView.contentOffset.y)
                    ),
                    "retained_follow_apply_ms": .double(
                        lastFocusedRowTotalMilliseconds
                    ),
                    "retained_follow_queue_wait_ms": .double(
                        queueWaitMilliseconds
                    ),
                    "retained_follow_selection_ms": .double(
                        lastFocusedRowSelectionMilliseconds
                    ),
                    "retained_follow_center_offset_ms": .double(
                        lastFocusedRowCenterOffsetMilliseconds
                    ),
                    "retained_follow_exposure_mask_ms": .double(
                        lastFocusedRowExposureMaskMilliseconds
                    ),
                    "shipping_list_frozen": .bool(true),
                    "surface": .string("retained_transcript")
                ]
            )
            return
        }
        guard transaction.presentationSource.isTimelineScrub else { return }
        // Promotion: the edit-mode transcript is mirror-driven — the shipping
        // list center-follows every boundary and its scroll KVO moves this
        // surface in the same turn. Consuming the bus here too would race it.
        guard SubtitleEditorScrubSurfacePromotionPolicy.consumesScrubTransactions(
            usesEditModeRowPresentation: usesEditModeRowPresentation
        ) || !isPromoted else {
            return
        }
        #if DEBUG
        guard !ActiveSubtitleVisualTransactionDebugPolicy.skips(
            .subtitleEditor,
            transaction: transaction
        ) else { return }
        #endif
        if transaction.isFinal {
            isScrubDriveActive = false
            isPlaybackDriveActive = false
            collectionView.layer.removeAllAnimations()
            applyFocusedRow(from: transaction)
            if SubtitleEditorScrubSurfacePromotionPolicy.hidesAfterFinalScrubHandoff(
                isPromoted: isPromoted
            ) {
                // Legacy transition: the final root selection is published
                // immediately before this leaf event, but SwiftUI positions the
                // shipping list on the next update turn. Retain the identical
                // transcript briefly so the handoff cannot flash the pre-scrub
                // scroll position, then stand down.
                scheduleHideAfterFinalSelectionHandoff()
            }
            return
        }
        isPlaybackDriveActive = false
        isScrubDriveActive = true
        pendingHandoffHide?.cancel()
        pendingHandoffHide = nil
        applyFocusedRow(from: transaction)
    }

    /// Applies both intermediate and release-frame focus through one path.
    /// Release can land on a different subtitle from the last sampled move, so
    /// skipping the final transaction leaves the old row centered until the
    /// retained transcript disappears.
    private func applyFocusedRow(
        from transaction: PlaybackActiveSubtitleVisualTransaction,
        forceCenter: Bool = false
    ) {
        let recordsBoundaryDiagnostics =
            transaction.presentationSource == .playback
        if recordsBoundaryDiagnostics {
            lastFocusedRowSelectionMilliseconds = 0
            lastFocusedRowCenterOffsetMilliseconds = 0
            lastFocusedRowExposureMaskMilliseconds = 0
        }
        guard let nextID = transaction.activeSubtitleID
                ?? transaction.activeSubtitleSegment?.id else {
            let previousIndex = activeSubtitleID.flatMap { indexByID[$0] }
            activeSubtitleID = nil
            updateVisibleFocusChrome(
                previousIndex: previousIndex,
                nextIndex: nil
            )
            if alpha == 0 {
                alpha = 1
            }
            return
        }
        guard let nextIndex = indexByID[nextID] else {
            return
        }

        if activeSubtitleID == nextID {
            if forceCenter {
                centerRow(
                    at: nextIndex,
                    recordsBoundaryDiagnostics: recordsBoundaryDiagnostics
                )
            }
            let wasVisible = alpha > 0
            if !wasVisible {
                centerRow(
                    at: nextIndex,
                    recordsBoundaryDiagnostics: recordsBoundaryDiagnostics
                )
                alpha = 1
                logPresentationGeometry(focusedIndex: nextIndex)
            }
            return
        }

        let previousID = activeSubtitleID
        let previousIndex = previousID.flatMap { indexByID[$0] } ?? nextIndex
        activeSubtitleID = nextID
        if recordsBoundaryDiagnostics {
            let selectionStarted = ProcessInfo.processInfo.systemUptime
            MainActorStallProbe.measure("subtitle_editor_retained_selection") {
                updateVisibleFocusChrome(
                    previousIndex: previousIndex,
                    nextIndex: nextIndex
                )
            }
            lastFocusedRowSelectionMilliseconds = max(
                0,
                (ProcessInfo.processInfo.systemUptime - selectionStarted) * 1_000
            )
        } else {
            updateVisibleFocusChrome(
                previousIndex: previousIndex,
                nextIndex: nextIndex
            )
        }
        let wasVisible = alpha > 0
        centerRow(
            at: nextIndex,
            recordsBoundaryDiagnostics: recordsBoundaryDiagnostics
        )
        if !wasVisible {
            alpha = 1
            logPresentationGeometry(focusedIndex: nextIndex)
        }
        // The legacy overlay anchor
        // ("overlay.subtitle_editor.timeline_scrub_transcript" + the live
        // subtitle text as accessibilityValue) is intentionally NOT stamped
        // here any more. No XCUI test or log-analysis script ever consumed it,
        // and on the promoted always-on surface the stamp was permanent after
        // the first scrub — an identified, valued, opaque full-panel node
        // sitting over the shipping list, the exact shape that intermittently
        // evicts covered elements from the physical-iPad AX query tree.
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
            self.updateVisibleFocusChrome(
                previousIndex: previousIndex,
                nextIndex: nil
            )
            self.pendingHandoffHide = nil
        }
        pendingHandoffHide = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now()
                + SubtitleEditorScrubTranscriptFollowPolicy.finalHandoffDelay,
            execute: workItem
        )
    }

    private func centerRow(
        at index: Int,
        recordsBoundaryDiagnostics: Bool = false
    ) {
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
            viewportHeight: collectionView.bounds.height,
            displayScale: window?.screen.scale ?? traitCollection.displayScale
        )
        let target = CGPoint(x: 0, y: targetY)
        // Timeline input is authoritative for the same display frame. A
        // cosmetic scroll animation leaves the focused row between positions
        // for several display frames and compounds when 240 Hz samples cross
        // consecutive subtitle boundaries. Translate the retained transcript
        // immediately; surrounding rows move as one continuous list.
        if recordsBoundaryDiagnostics {
            let offsetStarted = ProcessInfo.processInfo.systemUptime
            MainActorStallProbe.measure("subtitle_editor_retained_center_offset") {
                if abs(collectionView.contentOffset.y - targetY) > 0.01 {
                    collectionView.setContentOffset(target, animated: false)
                }
            }
            lastFocusedRowCenterOffsetMilliseconds = max(
                0,
                (ProcessInfo.processInfo.systemUptime - offsetStarted) * 1_000
            )
            let maskStarted = ProcessInfo.processInfo.systemUptime
            MainActorStallProbe.measure("subtitle_editor_retained_exposure_mask") {
                updateExposureMaskIfNeeded()
            }
            lastFocusedRowExposureMaskMilliseconds = max(
                0,
                (ProcessInfo.processInfo.systemUptime - maskStarted) * 1_000
            )
        } else {
            if abs(collectionView.contentOffset.y - targetY) > 0.01 {
                collectionView.setContentOffset(target, animated: false)
            }
            updateExposureMaskIfNeeded()
        }
    }

    private func updateExposureMaskIfNeeded() {
        if usesEditModeRowPresentation || layer.mask != nil {
            updateExposureMask()
        }
    }
}
