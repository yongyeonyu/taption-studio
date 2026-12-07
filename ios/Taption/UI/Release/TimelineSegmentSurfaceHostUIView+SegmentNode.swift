import Combine
import SwiftUI
import TaptionCoreEngine
import UIKit

/// The retained per-segment layer node of the segment surface. It lives beside
/// the host so the host file keeps only the surface, reconcile and gesture
/// wiring; the node owns one segment's block, handles and text layers.
extension TimelineSegmentSurfaceHostUIView {
    final class SegmentNode {
        struct TextLayerDiagnosticState {
            let segmentID: UUID?
            let expectsText: Bool
            let presentsText: Bool
            let rootHidden: Bool
            let rootWidth: CGFloat
            let resolvedCharacterCount: Int
            let displayLineCount: Int
            let visibleLineCount: Int
            let nonemptyVisibleLineCount: Int
            let configurationGeneration: Int
            let appliedTextLayoutGeneration: Int?
            let wrappedLinesGeneration: Int?
            let reason: String

            var isMissingExpectedText: Bool {
                expectsText && !presentsText
            }

            var compactValue: String {
                [
                    "id=\(segmentID?.uuidString ?? "none")",
                    "expects=\(expectsText ? 1 : 0)",
                    "presents=\(presentsText ? 1 : 0)",
                    "hidden=\(rootHidden ? 1 : 0)",
                    "width=\(String(format: "%.2f", rootWidth))",
                    "chars=\(resolvedCharacterCount)",
                    "displayLines=\(displayLineCount)",
                    "visibleLines=\(visibleLineCount)",
                    "nonemptyLines=\(nonemptyVisibleLineCount)",
                    "configGen=\(configurationGeneration)",
                    "appliedTextGen=\(appliedTextLayoutGeneration.map(String.init) ?? "nil")",
                    "wrappedTextGen=\(wrappedLinesGeneration.map(String.init) ?? "nil")",
                    "reason=\(reason)"
                ].joined(separator: ";")
            }
        }

        struct WholeMoveLayerDiagnosticState {
            let isVisible: Bool
            let liveVisualKind:
                SubtitleTimelineLivePresentationPacket.VisualKind
            let usesLiveMoveStyle: Bool
            let hidesCanonicalBodyOutline: Bool
            let bodyOutlineOpacity: Float
            let rootBorderWidth: CGFloat
            let previewOutlineVisible: Bool
            let previewOutlineIsRed: Bool
            let presentedTextUsesMoveColor: Bool
            let visibleArrowCount: Int
            let visibleDiamondCount: Int
            /// Presented text lines that can paint outside this node's own
            /// replacement block: either the line frame already extends past
            /// the node bounds, or the line is not containment-configured
            /// while the node carries the live-move style. Counting is pure
            /// layer-property arithmetic; it never measures glyphs.
            let uncontainedTextLineCount: Int
            /// Per-line paint accounting for the replacement.
            ///
            /// `presentedTextUsesMoveColor` collapses every line into one bit,
            /// which cannot answer the owner's actual report ("line 2 is still
            /// gray"): it says a line is wrong without saying which, and it
            /// cannot separate "the retained node painted the canonical colour"
            /// from "another surface painted over the node". These two counters
            /// name the failing lines and their applied colour, so the next
            /// device log either convicts this node or exonerates it and points
            /// at a surface above it.
            let moveTextLineCount: Int
            let otherTextLineCount: Int
            /// Bounded, line-ordered `index:RRGGBBAA` for lines that are NOT
            /// the configured move ink. Empty in the healthy pass; capped at
            /// four entries.
            let otherTextLineDigest: String
            let frame: CGRect

            var hasVisibleCanonicalOutline: Bool {
                isVisible && bodyOutlineOpacity > 0.001
            }

            var hasNonMoveReplacementTextLine: Bool {
                isVisible && usesLiveMoveStyle && otherTextLineCount > 0
            }

            var hasUncontainedTextLine: Bool {
                isVisible && uncontainedTextLineCount > 0
            }

            var hasExclusiveReplacementStyle: Bool {
                isVisible
                    && liveVisualKind == .segmentReorder
                    && usesLiveMoveStyle
                    && hidesCanonicalBodyOutline
                    && bodyOutlineOpacity <= 0.001
                    && rootBorderWidth <= 0.001
                    && previewOutlineVisible
                    && previewOutlineIsRed
                    && presentedTextUsesMoveColor
                    && visibleArrowCount == 0
                    && visibleDiamondCount == 0
            }

            var compactValue: String {
                [
                    "visible=\(isVisible ? 1 : 0)",
                    "kind=\(liveVisualKind.rawValue)",
                    "move=\(usesLiveMoveStyle ? 1 : 0)",
                    "hideBody=\(hidesCanonicalBodyOutline ? 1 : 0)",
                    "bodyOpacity=\(String(format: "%.3f", bodyOutlineOpacity))",
                    "border=\(String(format: "%.3f", rootBorderWidth))",
                    "preview=\(previewOutlineVisible ? 1 : 0)",
                    "red=\(previewOutlineIsRed ? 1 : 0)",
                    "moveInk=\(presentedTextUsesMoveColor ? 1 : 0)",
                    "line_paint=\(moveTextLineCount)/\(otherTextLineCount)",
                    "line_other=\(otherTextLineDigest)",
                    "arrows=\(visibleArrowCount)",
                    "diamonds=\(visibleDiamondCount)",
                    "uncontained=\(uncontainedTextLineCount)",
                    "rect=\(String(format: "%.1f/%.1f/%.1f/%.1f", frame.minX, frame.minY, frame.width, frame.height))"
                ].joined(separator: ";")
            }
        }

        /// Style the line layers are (re)built with. Captured at configure
        /// cadence so growing a line layer mid-gesture never has to look
        /// anything up.
        private struct LineTextStyle {
            let font: UIFont
            let fontSize: CGFloat
            let foregroundColor: CGColor
            let contentsScale: CGFloat
            let alignment: CATextLayerAlignmentMode

            func replacingForegroundColor(_ color: CGColor, font: UIFont? = nil) -> Self {
                Self(
                    font: font ?? self.font,
                    fontSize: fontSize,
                    foregroundColor: color,
                    contentsScale: contentsScale,
                    alignment: alignment
                )
            }
        }

        let rootLayer = CALayer()
        /// Fixed diamond chrome is a host-level sibling of the subtitle body.
        /// This keeps inactive handles above moving/overwrite previews without
        /// lifting the whole segment body in front of them.
        private let diamondChromeRootLayer = CALayer()
        /// Line 0. Also the gap block's centered "+" affordance, whose
        /// presentation is unchanged: it is already identical in both surfaces.
        private let textLayer = CATextLayer()
        /// Lines 1...n-1 for a wrapped subtitle. Grown lazily and only for
        /// blocks wide enough to render text at all, so the common one-line
        /// block pays exactly the pre-existing Core Animation write set.
        private var overflowLineLayers: [CATextLayer] = []
        private let startArrowLayer = CAShapeLayer()
        private let endArrowLayer = CAShapeLayer()
        private let startGuideLayer = CAShapeLayer()
        private let endGuideLayer = CAShapeLayer()
        /// The intermediate dense-LOD primitive.  It is retained beside the
        /// normal body outline so crossing a zoom threshold never reconstructs
        /// a SwiftUI subtree or discards the segment's hit geometry.
        private let densityFillLayer = CALayer()
        private let bodyOutlineLayer = CAShapeLayer()
        /// SEGPRO1205: leading speaker-colour stripe of an idle subtitle.
        private let speakerStripeLayer = CALayer()
        private var speakerColor: CGColor?
        private let startTopDiamondLayer = CAShapeLayer()
        private let startBottomDiamondLayer = CAShapeLayer()
        private let endTopDiamondLayer = CAShapeLayer()
        private let endBottomDiamondLayer = CAShapeLayer()
        private let livePreviewOutlineLayer = CAShapeLayer()
        private let livePreviewStartBoundaryLayer = CAShapeLayer()
        private let livePreviewEndBoundaryLayer = CAShapeLayer()
        private var segmentID: UUID?

        var presentedSegmentID: UUID? { segmentID }
        private var documentVersion: UInt64?
        private var presentedSegment:
            TimelineSnapshot.Segment?
        private var configurationGeneration = -1
        private var highlightConfigurationGeneration = -1
        private var isGap = false
        /// SOLGAP1127: the last applied sole-gap placement of the "+".
        private var appliedIsSoleSilenceRow = false
        private var hasText = false
        private var isHighlighted = false
        private var resolvedText = ""
        private var lineTextStyle: LineTextStyle?
        private var configuredLiveEditPreviewColor =
            UIColor.systemRed.cgColor
        private var configuredSubtitleMoveFillColor = UIColor.black.cgColor
        private var configuredSubtitleMoveTextColor = UIColor.white.cgColor
        /// Wrapped lines currently presented. Frozen for the whole gesture:
        /// see `wrappedLinesGeneration`.
        private var displayLines: [String] = []
        /// Text-layout generation this node has already reacted to. Kept in
        /// step on every apply so an unchanged projection can still take the
        /// cheap early-out.
        private var appliedTextLayoutGeneration: Int?
        /// Text-layout generation `displayLines` was actually produced for.
        /// CoreText line breaking runs only when this is stale, i.e. once per
        /// gesture begin / gesture commit / document change — never per input.
        private var wrappedLinesGeneration: Int?
        private var presentsTextLines = false
        /// Last geometry actually written to Core Animation, in the exact
        /// pixel-aligned form `apply` computes. `nil` means "this node's layer
        /// geometry is unknown" (fresh, recycled or reconfigured), which forces
        /// the full write set.
        ///
        /// D-1: the visible cost of this surface is proportional to the number
        /// of on-screen nodes because every node rewrote up to twelve CA
        /// properties per input. Only `rootLayer.position` actually changes
        /// while the timeline translates at a fixed zoom; bounds, arrow and
        /// text geometry are functions of the segment's *size*, which changes
        /// only on zoom, configuration or content changes. Skipping a write
        /// whose value is already current cannot change presented pixels.
        private var appliedRect: CGRect?
        /// Whether this node's fixed vector boundary arrows belong to the
        /// current presentation. Shipping keeps them on in every phase; the
        /// cached bit still permits the A/B fallback and exact write skipping.
        private var appliedBoundaryArrowVisibility:
            SubtitleSegmentArrowSideVisibility?
        private var appliedBoundaryHandlePathPlacement:
            SubtitleSegmentArrowPlacement?
        private var appliedShowsStartDiamond: Bool?
        private var appliedShowsEndDiamond: Bool?
        private var appliedOwnsStartSeam: Bool?
        private var appliedOwnsEndSeam: Bool?
        private var appliedDiamondIsSelected: Bool?
        private var appliedDiamondIsMergePreview: Bool?
        private var appliedLiveVisualKind:
            SubtitleTimelineLivePresentationPacket.VisualKind?
        private var appliedLiveMoveStyle = false
        /// Line style actually written to the layer pool, plus the pool and
        /// presented-line counts it was written for. `assertLineTextStyleIfNeeded`
        /// compares these instead of trusting writer ordering.
        private var appliedLineStyleIsLiveMove: Bool?
        private var appliedLineStyleForegroundColor: CGColor?
        private var appliedLineStyleOpacity: Float?
        private var appliedStyledLineLayerCount: Int?
        private var appliedPresentedLineCount: Int?
        private var appliedHidesCanonicalBodyOutline = false
        /// Stroke width the body-outline path was built for. The path is inset
        /// by half of it, so a width change invalidates the geometry.
        private var appliedBodyOutlineLineWidth: CGFloat?
        private var appliedVisualLOD: SegmentTimelineSubtitleVisualLODStyle?
        /// Body/text emphasis is live interaction state, independent from
        /// geometry, arrow and handle chrome. Keeping it on the retained node
        /// lets overwrite sweeps dim only crossed canonical captions.
        private var appliedBodyContentOpacity: Float?
        var visibilityGeneration = -1

        init(parentLayer: CALayer) {
            rootLayer.anchorPoint = .zero
            // Attached diamonds and their guide lines straddle the subtitle
            // block. The host view remains clipped; the node itself must not
            // clip fixed-size boundary chrome to its fill bounds.
            rootLayer.masksToBounds = false
            rootLayer.isHidden = true
            rootLayer.actions = Self.disabledActions
            diamondChromeRootLayer.anchorPoint = .zero
            diamondChromeRootLayer.masksToBounds = false
            diamondChromeRootLayer.isHidden = true
            diamondChromeRootLayer.zPosition =
                SubtitleSegmentVisualContract.inactiveHandleZ
            diamondChromeRootLayer.actions = Self.disabledActions
            rootLayer.addSublayer(densityFillLayer)
            rootLayer.addSublayer(speakerStripeLayer)
            rootLayer.addSublayer(bodyOutlineLayer)
            rootLayer.addSublayer(livePreviewOutlineLayer)
            rootLayer.addSublayer(livePreviewStartBoundaryLayer)
            rootLayer.addSublayer(livePreviewEndBoundaryLayer)
            rootLayer.addSublayer(textLayer)
            rootLayer.addSublayer(startArrowLayer)
            rootLayer.addSublayer(endArrowLayer)
            rootLayer.addSublayer(startGuideLayer)
            rootLayer.addSublayer(endGuideLayer)
            for diamondLayer in [
                startTopDiamondLayer,
                startBottomDiamondLayer,
                endTopDiamondLayer,
                endBottomDiamondLayer
            ] {
                diamondChromeRootLayer.addSublayer(diamondLayer)
            }
            parentLayer.addSublayer(rootLayer)
            parentLayer.addSublayer(diamondChromeRootLayer)

            Self.prepareLineLayer(textLayer)
            for arrowLayer in [startArrowLayer, endArrowLayer] {
                arrowLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
                arrowLayer.lineJoin = .round
                arrowLayer.lineCap = .round
                arrowLayer.actions = Self.disabledActions
                arrowLayer.setAffineTransform(.identity)
            }
            for guideLayer in [startGuideLayer, endGuideLayer] {
                guideLayer.fillColor = nil
                guideLayer.lineWidth = 0.7
                guideLayer.lineCap = .round
                guideLayer.lineDashPattern = SubtitleSegmentVisualContract
                    .diamondGuideLayerDashPattern
                guideLayer.actions = Self.disabledActions
            }
            for previewLayer in [
                livePreviewOutlineLayer,
                livePreviewStartBoundaryLayer,
                livePreviewEndBoundaryLayer
            ] {
                previewLayer.fillColor = nil
                previewLayer.lineJoin = .miter
                previewLayer.lineCap = .butt
                previewLayer.isHidden = true
                previewLayer.actions = Self.disabledActions
            }
            bodyOutlineLayer.fillColor = nil
            bodyOutlineLayer.lineJoin = .miter
            bodyOutlineLayer.lineCap = .butt
            bodyOutlineLayer.actions = Self.disabledActions
            densityFillLayer.anchorPoint = .zero
            densityFillLayer.isHidden = true
            densityFillLayer.actions = Self.disabledActions
            speakerStripeLayer.anchorPoint = .zero
            speakerStripeLayer.isHidden = true
            speakerStripeLayer.actions = Self.disabledActions
            for diamondLayer in [
                startTopDiamondLayer,
                startBottomDiamondLayer,
                endTopDiamondLayer,
                endBottomDiamondLayer
            ] {
                diamondLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
                diamondLayer.lineJoin = .round
                diamondLayer.actions = Self.disabledActions
            }
            textLayer.setAffineTransform(.identity)
        }

        /// One text-bearing node, regardless of how many wrapped lines it
        /// presents. The diagnostic counts nodes, not glyph runs.
        var fixedTextNodeCount: Int {
            presentsTextLines && !rootLayer.isHidden ? 1 : 0
        }

        var textLayerDiagnosticState: TextLayerDiagnosticState {
            let allLineLayers = (0...overflowLineLayers.count).map {
                lineLayer(at: $0)
            }
            let visibleLineLayers = allLineLayers.filter { !$0.isHidden }
            let nonemptyVisibleLineCount = visibleLineLayers.reduce(into: 0) {
                count, layer in
                if let string = layer.string as? String, !string.isEmpty {
                    count += 1
                }
            }
            let rootWidth = appliedRect?.width ?? rootLayer.bounds.width
            let widthAllowsText = isGap
                || SubtitleSegmentBlockTextLayoutPolicy.rendersText(
                    segmentWidth: rootWidth
                )
            let expectsText = hasText && widthAllowsText && !rootLayer.isHidden
            let presentsText = presentsTextLines
                && !rootLayer.isHidden
                && nonemptyVisibleLineCount > 0
            let reason: String
            if rootLayer.isHidden {
                reason = "node_hidden"
            } else if !hasText {
                reason = "source_text_empty"
            } else if !widthAllowsText {
                reason = "below_legibility_width"
            } else if displayLines.isEmpty {
                reason = "display_lines_empty"
            } else if visibleLineLayers.isEmpty {
                reason = "all_line_layers_hidden"
            } else if nonemptyVisibleLineCount == 0 {
                reason = "visible_line_strings_empty"
            } else if !presentsTextLines {
                reason = "presentation_flag_false"
            } else {
                reason = "presented"
            }
            return TextLayerDiagnosticState(
                segmentID: segmentID,
                expectsText: expectsText,
                presentsText: presentsText,
                rootHidden: rootLayer.isHidden,
                rootWidth: rootWidth,
                resolvedCharacterCount: resolvedText.count,
                displayLineCount: displayLines.count,
                visibleLineCount: visibleLineLayers.count,
                nonemptyVisibleLineCount: nonemptyVisibleLineCount,
                configurationGeneration: configurationGeneration,
                appliedTextLayoutGeneration: appliedTextLayoutGeneration,
                wrappedLinesGeneration: wrappedLinesGeneration,
                reason: reason
            )
        }

        var fixedArrowNodeCount: Int {
            guard !rootLayer.isHidden else { return 0 }
            return (startArrowLayer.isHidden ? 0 : 1)
                + (endArrowLayer.isHidden ? 0 : 1)
        }

        var fixedDiamondNodeCount: Int {
            guard !diamondChromeRootLayer.isHidden else { return 0 }
            return [
                startTopDiamondLayer,
                startBottomDiamondLayer,
                endTopDiamondLayer,
                endBottomDiamondLayer
            ].reduce(0) { $0 + ($1.isHidden ? 0 : 1) }
        }

        var wholeMoveLayerDiagnosticState: WholeMoveLayerDiagnosticState {
            let presentedLines = (0...overflowLineLayers.count).map {
                lineLayer(at: $0)
            }.filter {
                !$0.isHidden && $0.string != nil
            }
            func usesSharpMoveColor(_ layer: CATextLayer) -> Bool {
                layer.foregroundColor == configuredSubtitleMoveTextColor
                    && layer.opacity
                        == SubtitleSegmentVisualContract.sharpSegmentOpacity
            }
            let presentedTextUsesMoveColor = presentedLines.isEmpty
                || presentedLines.allSatisfy(usesSharpMoveColor)
            var moveTextLineCount = 0
            var otherTextLineCount = 0
            var otherTextLineEntries: [String] = []
            for (index, layer) in presentedLines.enumerated() {
                if usesSharpMoveColor(layer) {
                    moveTextLineCount += 1
                    continue
                }
                otherTextLineCount += 1
                guard otherTextLineEntries.count < 4 else { continue }
                otherTextLineEntries.append(
                    "\(index):\(Self.hexDigest(layer.foregroundColor))"
                        + "@\(String(format: "%.2f", layer.opacity))"
                )
            }
            let nodeWidth = rootLayer.bounds.width
            let uncontainedTextLineCount = presentedLines.reduce(into: 0) {
                count, layer in
                let extendsPastNodeBounds =
                    layer.position.x + layer.bounds.width > nodeWidth + 0.5
                let paintsUnbounded = !layer.masksToBounds
                    && layer.truncationMode == .none
                    && !layer.isWrapped
                if extendsPastNodeBounds
                    || (appliedLiveMoveStyle && paintsUnbounded) {
                    count += 1
                }
            }
            return WholeMoveLayerDiagnosticState(
                isVisible: !rootLayer.isHidden,
                liveVisualKind: appliedLiveVisualKind ?? .none,
                usesLiveMoveStyle: appliedLiveMoveStyle,
                hidesCanonicalBodyOutline:
                    appliedHidesCanonicalBodyOutline,
                bodyOutlineOpacity: bodyOutlineLayer.opacity,
                rootBorderWidth: rootLayer.borderWidth,
                previewOutlineVisible: !livePreviewOutlineLayer.isHidden,
                previewOutlineIsRed:
                    livePreviewOutlineLayer.strokeColor
                        == configuredLiveEditPreviewColor,
                presentedTextUsesMoveColor: presentedTextUsesMoveColor,
                visibleArrowCount: fixedArrowNodeCount,
                visibleDiamondCount: fixedDiamondNodeCount,
                uncontainedTextLineCount: uncontainedTextLineCount,
                moveTextLineCount: moveTextLineCount,
                otherTextLineCount: otherTextLineCount,
                otherTextLineDigest:
                    otherTextLineEntries.joined(separator: ","),
                frame: rootLayer.frame
            )
        }

        /// Compact `RRGGBBAA` for a diagnostic colour. Unconvertible colours
        /// report their component count instead of allocating a description.
        private static func hexDigest(_ color: CGColor?) -> String {
            guard let color,
                  let components = color.components,
                  components.count >= 3 else {
                return "none"
            }
            let byte: (CGFloat) -> Int = { Int((max(0, min(1, $0)) * 255).rounded()) }
            return String(
                format: "%02X%02X%02X%02X",
                byte(components[0]),
                byte(components[1]),
                byte(components[2]),
                byte(components.count >= 4 ? components[3] : 1)
            )
        }

        /// Every line layer shares one identity-transform, top-leading
        /// configuration. `.center` alignment no longer exists on this surface.
        ///
        /// This is the canonical (settled) containment state: one pre-wrapped
        /// line per layer, drawn whole. `applyLineTextStyle` is the only place
        /// that may tighten it, and only for a live whole-move replacement.
        private static func prepareLineLayer(_ layer: CATextLayer) {
            layer.anchorPoint = .zero
            layer.alignmentMode = .left
            layer.truncationMode = .none
            layer.masksToBounds = false
            layer.isWrapped = false
            layer.actions = disabledActions
            layer.setAffineTransform(.identity)
        }

        #if DEBUG
        var isHighlightedForTesting: Bool {
            !rootLayer.isHidden && isHighlighted
        }

        var livePreviewVisualKindForTesting:
            SubtitleTimelineLivePresentationPacket.VisualKind {
            rootLayer.isHidden ? .none : (appliedLiveVisualKind ?? .none)
        }

        var diamondSelectionStateForTesting: (
            isSelected: Bool,
            zPosition: CGFloat,
            visibleDiamondCount: Int
        ) {
            (
                isSelected: appliedDiamondIsSelected == true,
                zPosition: fixedDiamondNodeCount > 0
                    ? diamondChromeRootLayer.zPosition
                    : rootLayer.zPosition,
                visibleDiamondCount: fixedDiamondNodeCount
            )
        }

        var livePreviewStyleForTesting: (
            kind: SubtitleTimelineLivePresentationPacket.VisualKind,
            dashPattern: [Double],
            shadowOpacity: Float,
            hasPinnedShadowPath: Bool,
            strokeColor: CGColor?
        ) {
            (
                kind: livePreviewVisualKindForTesting,
                dashPattern: livePreviewOutlineLayer.lineDashPattern?
                    .map(\.doubleValue) ?? [],
                shadowOpacity: livePreviewOutlineLayer.shadowOpacity,
                hasPinnedShadowPath: livePreviewOutlineLayer.shadowPath != nil,
                strokeColor: livePreviewOutlineLayer.strokeColor
            )
        }

        var bodyFillColorForTesting: CGColor? {
            rootLayer.backgroundColor
        }

        /// The font and frames the line-zero glyph (the gap "+") is drawn with.
        var lineTextFontForTesting: (font: UIFont, rootFrame: CGRect, textFrame: CGRect)? {
            guard !rootLayer.isHidden, let font = lineTextStyle?.font else { return nil }
            return (font: font, rootFrame: rootLayer.frame, textFrame: textLayer.frame)
        }

        var bodyTextOpacityForTesting: (
            bodyFill: CGFloat,
            bodyOutline: Float,
            text: Float
        ) {
            (
                bodyFill: rootLayer.backgroundColor?.alpha ?? 0,
                bodyOutline: bodyOutlineLayer.opacity,
                text: textLayer.opacity
            )
        }

        var visualLODForTesting: SegmentTimelineSubtitleVisualLODStyle? {
            rootLayer.isHidden ? nil : appliedVisualLOD
        }

        var bodyOutlineDashPatternForTesting: [NSNumber]? {
            bodyOutlineLayer.lineDashPattern
        }

        var speakerStripeForTesting: (isHidden: Bool, color: CGColor?) {
            (
                isHidden: speakerStripeLayer.isHidden,
                color: speakerStripeLayer.backgroundColor
            )
        }

        var arrowStrokeColorsForTesting: (start: CGColor?, end: CGColor?) {
            (start: startArrowLayer.strokeColor, end: endArrowLayer.strokeColor)
        }

        var bodyOutlineStyleForTesting: (
            lineWidth: CGFloat,
            opacity: Float,
            strokeColor: CGColor?
        ) {
            (
                lineWidth: bodyOutlineLayer.lineWidth,
                opacity: bodyOutlineLayer.opacity,
                strokeColor: bodyOutlineLayer.strokeColor
            )
        }

        /// Effective painted extent of the body outline, in points, measured
        /// from the body primitive's own edges.
        ///
        /// `strokeCenterInset` is where the centre line sits and
        /// `paintedOutsideExtent` is how much of the stroke falls outside the
        /// block. Two owners agree on border thickness only when both the
        /// width and this pair agree; comparing `lineWidth` alone hides an
        /// inset that was never derived from it.
        var bodyOutlineGeometryForTesting: (
            lineWidth: CGFloat,
            strokeCenterInset: CGFloat,
            paintedOutsideExtent: CGFloat,
            paintedInsideExtent: CGFloat
        )? {
            guard let path = bodyOutlineLayer.path, !path.isEmpty else {
                return nil
            }
            guard let appliedRect, let appliedVisualLOD else { return nil }
            let bodyRect = Self.bodyPrimitiveRect(
                size: appliedRect.size,
                visualLOD: appliedVisualLOD
            )
            let lineWidth = bodyOutlineLayer.lineWidth
            // The seam verticals run the block's full height, so the path's
            // bounding box is pinned to the block edge and says nothing about
            // the horizontal edges. Take the lowest point strictly below the
            // top edge instead: that is the top border's own centre line.
            var topEdgeY: CGFloat?
            path.applyWithBlock { element in
                switch element.pointee.type {
                case .moveToPoint, .addLineToPoint:
                    let y = element.pointee.points[0].y
                    guard y > bodyRect.minY + 0.0001 else { return }
                    topEdgeY = min(topEdgeY ?? y, y)
                default:
                    break
                }
            }
            guard let topEdgeY else { return nil }
            let strokeCenterInset = topEdgeY - bodyRect.minY
            let paintedOutsideExtent = max(0, lineWidth / 2 - strokeCenterInset)
            return (
                lineWidth: lineWidth,
                strokeCenterInset: strokeCenterInset,
                paintedOutsideExtent: paintedOutsideExtent,
                paintedInsideExtent: lineWidth - paintedOutsideExtent
            )
        }

        var usesExclusiveReorderPresentationForTesting: Bool {
            guard appliedLiveMoveStyle,
                  let backgroundColor = rootLayer.backgroundColor,
                  let previewOutlineColor = livePreviewOutlineLayer.strokeColor,
                  let foregroundColor = textLayer.foregroundColor,
                  allPresentedTextLinesUseLiveMoveStyleForTesting else {
                return false
            }
            // Compare against the configured destructive theme token. Every
            // palette resolves its own red RGBA values.
            return backgroundColor == configuredSubtitleMoveFillColor
                && foregroundColor == configuredSubtitleMoveTextColor
                && previewOutlineColor == configuredLiveEditPreviewColor
                && bodyOutlineLayer.opacity == 0
                && !livePreviewOutlineLayer.isHidden
                && livePreviewStartBoundaryLayer.isHidden
                && livePreviewEndBoundaryLayer.isHidden
                && fixedArrowNodeCount == 0
        }

        private var allPresentedTextLinesUseLiveMoveStyleForTesting: Bool {
            let presentedLines = (0...overflowLineLayers.count).map {
                lineLayer(at: $0)
            }.filter {
                !$0.isHidden && $0.string != nil
            }
            guard !presentedLines.isEmpty else { return false }
            return presentedLines.allSatisfy {
                $0.foregroundColor == configuredSubtitleMoveTextColor
                    && $0.opacity
                        == SubtitleSegmentVisualContract.sharpSegmentOpacity
            }
        }

        var visibleWidthForTesting: CGFloat {
            rootLayer.isHidden ? 0 : rootLayer.bounds.width
        }

        var fontSizeForTesting: CGFloat {
            textLayer.fontSize
        }

        var fixedChromeUsesIdentityTransformsForTesting: Bool {
            textLayer.affineTransform().isIdentity
                && overflowLineLayers.allSatisfy {
                    $0.affineTransform().isIdentity
                }
                && startArrowLayer.affineTransform().isIdentity
                && endArrowLayer.affineTransform().isIdentity
                && startTopDiamondLayer.affineTransform().isIdentity
                && startBottomDiamondLayer.affineTransform().isIdentity
                && endTopDiamondLayer.affineTransform().isIdentity
                && endBottomDiamondLayer.affineTransform().isIdentity
        }

        /// Frames of the presented subtitle text lines, in line order, in the
        /// node's own coordinate space. Empty when this block presents no text.
        var presentedTextLineFramesForTesting: [CGRect] {
            guard presentsTextLines, !rootLayer.isHidden else { return [] }
            return (0...overflowLineLayers.count).compactMap { index in
                let layer = lineLayer(at: index)
                guard !layer.isHidden else { return nil }
                return CGRect(
                    origin: layer.position,
                    size: layer.bounds.size
                )
            }
        }

        var presentedTextLinesForTesting: [String] {
            guard presentsTextLines, !rootLayer.isHidden else { return [] }
            return (0...overflowLineLayers.count).compactMap { index in
                let layer = lineLayer(at: index)
                guard !layer.isHidden else { return nil }
                return layer.string as? String
            }
        }

        /// Per-line containment of the presented lines, in line order: whether
        /// the line clips its own box, whether it ellipsizes an over-wide
        /// string, and whether that box stays inside the node's block.
        var presentedTextLineContainmentForTesting: [(
            clipsToBounds: Bool,
            truncatesTail: Bool,
            withinNodeBounds: Bool
        )] {
            guard presentsTextLines, !rootLayer.isHidden else { return [] }
            return (0...overflowLineLayers.count).compactMap { index in
                let layer = lineLayer(at: index)
                guard !layer.isHidden, layer.string != nil else { return nil }
                return (
                    clipsToBounds: layer.masksToBounds,
                    truncatesTail: layer.truncationMode == .end,
                    withinNodeBounds: layer.position.x >= -0.01
                        && layer.position.x + layer.bounds.width
                            <= rootLayer.bounds.width + 0.01
                )
            }
        }

        var uncontainedTextLineCountForTesting: Int {
            wholeMoveLayerDiagnosticState.uncontainedTextLineCount
        }

        var textAlignmentModesForTesting: [CATextLayerAlignmentMode] {
            (0...overflowLineLayers.count).map { lineLayer(at: $0).alignmentMode }
        }

        /// Per-line foreground colour and opacity of every presented line, in
        /// line order. A whole-move replacement must report the identical pair
        /// for line 0 and every overflow line.
        var presentedTextLineStylesForTesting: [(color: CGColor?, opacity: Float)] {
            guard presentsTextLines, !rootLayer.isHidden else { return [] }
            return (0...overflowLineLayers.count).compactMap { index in
                let layer = lineLayer(at: index)
                guard !layer.isHidden, layer.string != nil else { return nil }
                return (color: layer.foregroundColor, opacity: layer.opacity)
            }
        }

        var arrowFillColorsForTesting: (start: CGColor?, end: CGColor?) {
            (startArrowLayer.fillColor, endArrowLayer.fillColor)
        }

        var boundaryArrowVisibilityForTesting:
            SubtitleSegmentArrowSideVisibility {
            SubtitleSegmentArrowSideVisibility(
                showsStartArrow:
                    !rootLayer.isHidden && !startArrowLayer.isHidden,
                showsEndArrow:
                    !rootLayer.isHidden && !endArrowLayer.isHidden
            )
        }

        /// Whether every presented line composites ABOVE the body chrome that
        /// can darken it — specifically `livePreviewOutlineLayer`, which casts a
        /// filled black shadow over its own body rect during a whole-segment
        /// move.
        ///
        /// This is the dimension `presentedTextLineStylesForTesting` cannot
        /// report: a line can hold `UIColor.white` at opacity 1 and still be
        /// presented gray because a sibling layer's shadow is composited over
        /// it. Line 0 and every overflow line must share one z-band.
        var presentedTextLinesClearBodyChromeForTesting: Bool {
            guard presentsTextLines, !rootLayer.isHidden else { return true }
            guard let sublayers = rootLayer.sublayers else { return true }
            func stackIndex(of layer: CALayer) -> Int? {
                sublayers.firstIndex { $0 === layer }
            }
            let chromeIndices = [
                densityFillLayer,
                bodyOutlineLayer,
                livePreviewOutlineLayer
            ].compactMap(stackIndex(of:))
            guard let highestChromeIndex = chromeIndices.max() else {
                return true
            }
            return (0...overflowLineLayers.count).allSatisfy { index in
                let layer = lineLayer(at: index)
                guard !layer.isHidden, layer.string != nil else { return true }
                guard let position = stackIndex(of: layer) else { return false }
                return position > highestChromeIndex
            }
        }

        /// Core Animation write accounting for the D-1 node-count cost curve.
        /// Debug-only: the shipped path must never pay for its own telemetry.
        nonisolated(unsafe) static var positionWriteCount: UInt64 = 0
        nonisolated(unsafe) static var resizeWriteCount: UInt64 = 0
        nonisolated(unsafe) static var skippedApplyCount: UInt64 = 0
        /// Restores the pre-D-1 behaviour (every visible node rewrites its full
        /// property set on every input) so the cost curve has a baseline arm.
        nonisolated(unsafe) static var forcesFullWriteSetForTesting = false

        static func resetWriteCountsForTesting() {
            positionWriteCount = 0
            resizeWriteCount = 0
            skippedApplyCount = 0
        }

        /// Exact presented geometry of this node and its fixed chrome. Any
        /// write-skipping optimization must leave this digest identical to the
        /// digest a freshly materialized node produces for the same projection.
        var geometryDigestForTesting: String {
            func format(_ value: CGFloat) -> String {
                String(format: "%.4f", Double(value))
            }
            func layerDigest(_ layer: CALayer) -> String {
                "\(layer.isHidden ? 1 : 0)"
                    + ":\(format(layer.position.x))"
                    + ",\(format(layer.position.y))"
                    + ":\(format(layer.bounds.width))"
                    + ",\(format(layer.bounds.height))"
            }
            // Recycled nodes can retain a larger hidden line-layer pool than
            // a freshly allocated node. Hidden pool capacity is not presented
            // geometry, so compare only layers that can contribute pixels.
            let lineDigests = (0...overflowLineLayers.count)
                .map { lineLayer(at: $0) }
                .filter { !$0.isHidden }
                .map { layerDigest($0) }
                .joined(separator: ";")
            return "root=\(layerDigest(rootLayer))"
                + "|diamondRoot=\(layerDigest(diamondChromeRootLayer))"
                + "|border=\(format(rootLayer.borderWidth))"
                + "|text=\(lineDigests)"
                + "|start=\(layerDigest(startArrowLayer))"
                + "|end=\(layerDigest(endArrowLayer))"
                + "|startTopDiamond=\(layerDigest(startTopDiamondLayer))"
                + "|startBottomDiamond=\(layerDigest(startBottomDiamondLayer))"
                + "|endTopDiamond=\(layerDigest(endTopDiamondLayer))"
                + "|endBottomDiamond=\(layerDigest(endBottomDiamondLayer))"
        }
        #endif

        func configureIfNeeded(
            segment: TimelineSnapshot.Segment,
            documentVersion: UInt64,
            config: TimelineSegmentSurfaceLayerConfig,
            configurationGeneration: Int
        ) {
            // A revision is not itself visible content. Timing-only commits
            // used to make all ~644 visible nodes rebuild text and arrow paths
            // merely because `documentVersion` changed, producing the measured
            // 5-8.5 ms commit samples. Reconfigure only when this node's actual
            // segment/config changed; still adopt the revision for diagnostics.
            let needsConfiguration = segmentID != segment.id
                || self.configurationGeneration != configurationGeneration
                || presentedSegment != segment
            guard needsConfiguration else {
                self.documentVersion = documentVersion
                return
            }
            segmentID = segment.id
            presentedSegment = segment
            self.documentVersion = documentVersion
            self.configurationGeneration = configurationGeneration
            configuredLiveEditPreviewColor =
                config.liveEditPreviewColor.cgColor
            configuredSubtitleMoveFillColor =
                config.subtitleMoveFillColor.cgColor
            configuredSubtitleMoveTextColor =
                config.subtitleMoveTextColor.cgColor
            isGap = segment.isGap
            speakerColor = segment.isGap
                ? nil
                : SubtitleSegmentVisualContract.speakerColor(
                    hex: segment.speakerColorHex
                )
            speakerStripeLayer.backgroundColor = speakerColor
            applyHighlight(
                false,
                config: config,
                configurationGeneration: configurationGeneration,
                bodyContentOpacity:
                    SubtitleSegmentVisualContract.sharpSegmentOpacity,
                visualLOD: SegmentTimelineSubtitleVisualLODStyle(
                    mode: .box,
                    lineThickness: 1 / max(1, config.displayScale)
                )
            )

            let resolvedText = segment.isGap ? "+" : segment.text
            self.resolvedText = resolvedText
            hasText = !resolvedText.isEmpty
            let foregroundColor: CGColor
            switch segment.textTone {
            case .normal:
                foregroundColor = segment.isGap
                    ? config.gapInactiveTextColor.cgColor
                    : config.textColor.cgColor
            case .warning:
                foregroundColor = config.warningTextColor.cgColor
            case .recognizedVoice:
                foregroundColor = config.recognizedVoiceTextColor.cgColor
            }
            lineTextStyle = LineTextStyle(
                font: UIFont.systemFont(
                    ofSize: config.fontSize,
                    // Settled gaps start inactive; `applyHighlight` swaps the
                    // shared non-colour weight cue with the active colour.
                    weight: segment.isGap
                        ? TimelineSilenceAddGlyphCuePolicy
                            .weight(isActive: false).uiFontWeight
                        : .medium
                ),
                fontSize: segment.isGap
                    ? max(config.fontSize, 28)
                    : config.fontSize,
                foregroundColor: foregroundColor,
                contentsScale: max(1, config.displayScale),
                // Gap "+" keeps the centered affordance it already shares with
                // the settled page. Subtitle text is leading-aligned, always.
                alignment: segment.isGap ? .center : .left
            )
            // A gap's single "+" is its own line set; subtitle lines are
            // resolved from the block width at the next text-layout generation.
            displayLines = segment.isGap ? [resolvedText] : []
            wrappedLinesGeneration = nil
            appliedTextLayoutGeneration = nil
            applyLineTextStyle()
            syncLineLayerStrings()

            for arrowLayer in [startArrowLayer, endArrowLayer] {
                arrowLayer.lineWidth =
                    SubtitleSegmentVisualContract.boundaryHandleStrokeWidth
                arrowLayer.contentsScale = max(1, config.displayScale)
            }
            applyBoundaryHandlePaint(config: config)
            appliedBoundaryHandlePathPlacement = nil
            applyBoundaryHandlePaths(placement: .interior, config: config)
            for guideLayer in [startGuideLayer, endGuideLayer] {
                guideLayer.strokeColor = config.diamondGuideColor.cgColor
                guideLayer.contentsScale = max(1, config.displayScale)
            }
            for previewLayer in [
                livePreviewOutlineLayer,
                livePreviewStartBoundaryLayer,
                livePreviewEndBoundaryLayer
            ] {
                previewLayer.contentsScale = max(1, config.displayScale)
            }
            bodyOutlineLayer.contentsScale = max(1, config.displayScale)
            let diamondBounds = CGRect(
                x: 0,
                y: 0,
                width: config.diamondSize,
                height: config.diamondSize
            )
            let diamondPath = Self.diamondPath(in: diamondBounds)
            for diamondLayer in [
                startTopDiamondLayer,
                startBottomDiamondLayer,
                endTopDiamondLayer,
                endBottomDiamondLayer
            ] {
                diamondLayer.bounds = diamondBounds
                diamondLayer.path = diamondPath
                diamondLayer.strokeColor = config.diamondStrokeColor.cgColor
                diamondLayer.shadowPath = diamondPath
                diamondLayer.shadowOffset = .zero
                diamondLayer.contentsScale = max(1, config.displayScale)
            }
            // Text presence, font metrics and arrow sizes just changed, so the
            // size-derived child geometry is no longer valid for the currently
            // applied rect. The next `apply` must write the full set.
            appliedRect = nil
            appliedBodyOutlineLineWidth = nil
            appliedBoundaryArrowVisibility = nil
            appliedShowsStartDiamond = nil
            appliedShowsEndDiamond = nil
            appliedOwnsStartSeam = nil
            appliedOwnsEndSeam = nil
            appliedDiamondIsSelected = nil
            appliedDiamondIsMergePreview = nil
            appliedLiveVisualKind = nil
            appliedLiveMoveStyle = false
        }

        /// Grows the line-layer pool to `count` layers, styling each new one.
        /// Only ever called from the text-layout generation path.
        ///
        /// IMPORTANT!! Every line must be inserted into LINE 0's z-band, i.e.
        /// directly above `textLayer` and therefore above the body chrome.
        /// `insertSublayer(at: 0)` put lines 1..n at the BOTTOM of the node,
        /// below `livePreviewOutlineLayer` — which during a whole-segment move
        /// carries a FILLED black drop shadow (`segmentMoveShadowOpacity` 0.58,
        /// radius 6, offset dy 4, `shadowPath` = the body rect). Line 0 was
        /// added above that layer and stayed #FFFFFF, while every following
        /// line was composited under the shadow at 255 x (1 - 0.58) = #6C6C6C.
        ///
        /// That is the gray second row the owner reported four times. The text
        /// colour was never wrong, which is why neither
        /// `presentedTextLineStylesForTesting` nor the device-side
        /// `subtitle_whole_move_retained_layer_audit` (`line_paint_other = 0`,
        /// `line_paint_white = 3`) could see it: both read the CATextLayer's
        /// own `foregroundColor`/`opacity`, and occlusion by a sibling layer's
        /// shadow is invisible to that pair.
        private func growLineLayers(to count: Int) {
            guard count > overflowLineLayers.count + 1 else { return }
            while overflowLineLayers.count + 1 < count {
                let layer = CATextLayer()
                Self.prepareLineLayer(layer)
                rootLayer.insertSublayer(
                    layer,
                    above: overflowLineLayers.last ?? textLayer
                )
                overflowLineLayers.append(layer)
            }
            applyLineTextStyle()
        }

        private func lineLayer(at index: Int) -> CATextLayer {
            index == 0 ? textLayer : overflowLineLayers[index - 1]
        }

        /// Whether the presented lines must contain themselves inside this
        /// node's own block for this pass.
        ///
        /// `displayLines` are resolved at text-layout generations and stay
        /// frozen for the whole gesture, while a whole-move packet keeps
        /// rewriting this node's frame range — so a line wrapped for the OLD
        /// width is presented at the NEW width. Device log 2026-08-04
        /// `subtitle_whole_move_retained_layer_audit`: replacement D4151BAE
        /// reported `width=55.50, chars=22, displayLines=1`, i.e. one line
        /// holding 22 characters inside a 55.5 pt block. With the canonical
        /// `isWrapped = false` + `truncationMode = .none` line layer that
        /// single line paints horizontally outside its black replacement
        /// block.
        ///
        /// Re-wrapping on the live width would put CoreText line breaking in
        /// the 4.167 ms input path for every affected replacement, which is
        /// exactly what the wrap freeze exists to avoid. The moving node
        /// instead clips and ellipsizes its own lines: two layer properties
        /// per line, no relayout, and no change to the canonical presentation,
        /// which is restored through this same style path on release/cancel.
        private var containsTextLinesInsideBlock: Bool {
            appliedLiveMoveStyle && !isGap
        }

        /// Height of a clipped live-move line box. The shared line advance is
        /// `fontSize + 3`, which is tighter than the system font's
        /// ascent + descent (~1.19x the point size) above ~16 pt, so clipping
        /// at the bare advance could cut a descender. The extra slack only
        /// overlaps the next line's own box, which draws its own single line.
        private static func containmentLineHeight(
            advance: CGFloat,
            fontSize: CGFloat
        ) -> CGFloat {
            max(advance, ceil(fontSize * 1.3))
        }

        private func applyLineTextStyle() {
            guard let lineTextStyle else { return }
            let containsTextLines = containsTextLinesInsideBlock
            let bodyContentOpacity = appliedBodyContentOpacity
                ?? SubtitleSegmentVisualContract.sharpSegmentOpacity
            // A whole-segment reorder owns every line of its replacement, not
            // just line zero. Force both foreground and opacity here because
            // line layers can be lazily grown after the live packet was
            // received; allowing the normal style to win for a new overflow
            // line is how canonical source text leaked below an otherwise themed
            // moving caption.
            let resolvedForegroundColor = appliedLiveMoveStyle
                ? configuredSubtitleMoveTextColor
                : lineTextStyle.foregroundColor
            let resolvedOpacity: Float = appliedLiveMoveStyle
                ? SubtitleSegmentVisualContract.sharpSegmentOpacity
                : bodyContentOpacity
            for index in 0...overflowLineLayers.count {
                let layer = lineLayer(at: index)
                layer.font = lineTextStyle.font
                layer.fontSize = lineTextStyle.fontSize
                layer.foregroundColor = resolvedForegroundColor
                layer.contentsScale = lineTextStyle.contentsScale
                layer.alignmentMode = lineTextStyle.alignment
                layer.opacity = resolvedOpacity
                layer.masksToBounds = containsTextLines
                layer.truncationMode = containsTextLines ? .end : .none
            }
            appliedLineStyleIsLiveMove = appliedLiveMoveStyle
            appliedLineStyleForegroundColor = resolvedForegroundColor
            appliedLineStyleOpacity = resolvedOpacity
            appliedStyledLineLayerCount = overflowLineLayers.count + 1
        }

        /// Fail-closed re-assertion of the line style.
        ///
        /// Every writer above styles the layer pool it can see at the moment it
        /// runs, so a layer that is grown, un-hidden or newly filled *later in
        /// the same pass* — which is exactly what happens when a whole-move
        /// replacement changes its presented line count — could keep the style
        /// of the previous presentation. Line 0 is written on every pass and
        /// the overflow lines are not, so that hole is only ever visible below
        /// the first line: the canonical gray tail under a white moving
        /// caption. This makes the node's final state a function of its current
        /// presentation rather than of the order the writers happened to run
        /// in. It compares four scalars and does nothing in the common pass.
        private func assertLineTextStyleIfNeeded(presentedLineCount: Int) {
            guard lineTextStyle != nil else { return }
            let resolvedForegroundColor = appliedLiveMoveStyle
                ? configuredSubtitleMoveTextColor
                : lineTextStyle?.foregroundColor
            let resolvedOpacity: Float = appliedLiveMoveStyle
                ? SubtitleSegmentVisualContract.sharpSegmentOpacity
                : (appliedBodyContentOpacity
                    ?? SubtitleSegmentVisualContract.sharpSegmentOpacity)
            guard appliedLineStyleIsLiveMove != appliedLiveMoveStyle
                    || appliedLineStyleForegroundColor
                        != resolvedForegroundColor
                    || appliedLineStyleOpacity != resolvedOpacity
                    || appliedStyledLineLayerCount
                        != overflowLineLayers.count + 1
                    || appliedPresentedLineCount != presentedLineCount else {
                return
            }
            appliedPresentedLineCount = presentedLineCount
            applyLineTextStyle()
        }

        private func syncLineLayerStrings() {
            growLineLayers(to: displayLines.count)
            for index in 0...overflowLineLayers.count {
                let layer = lineLayer(at: index)
                layer.string = index < displayLines.count
                    ? displayLines[index]
                    : nil
            }
        }

        private func hideLineLayers(from index: Int) {
            guard index <= overflowLineLayers.count else { return }
            for hiddenIndex in index...overflowLineLayers.count {
                lineLayer(at: hiddenIndex).isHidden = true
            }
        }

        func apply(
            screenRect: CGRect,
            visualLODRenderWidth: CGFloat? = nil,
            config: TimelineSegmentSurfaceLayerConfig,
            isHighlighted: Bool,
            boundaryArrowVisibility: SubtitleSegmentArrowSideVisibility,
            showsStartDiamond: Bool,
            showsEndDiamond: Bool,
            ownsStartSeam: Bool,
            ownsEndSeam: Bool,
            diamondIsSelected: Bool,
            diamondIsMergePreview: Bool,
            liveVisualKind: SubtitleTimelineLivePresentationPacket.VisualKind,
            isLiveMoveSegment: Bool = false,
            hidesCanonicalBodyOutline: Bool = false,
            bodyContentOpacity: Float,
            configurationGeneration: Int,
            textLayoutGeneration: Int,
            isSoleSilenceRow: Bool = false
        ) {
            let scale = max(1, config.displayScale)
            let alignedRect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                screenRect,
                displayScale: scale
            )
            // A whole-move replacement inherits the already-presented
            // vertical pixel row. During the gesture only its X geometry may
            // change, preventing a one-device-pixel lift and release drop.
            let rect: CGRect
            if isLiveMoveSegment, let appliedRect {
                rect = CGRect(
                    x: alignedRect.minX,
                    y: appliedRect.minY,
                    width: alignedRect.width,
                    height: appliedRect.height
                )
            } else {
                rect = alignedRect
            }
            // Whole-segment moves are an explicit black/red replacement, and
            // gaps retain their centered affordance, so neither may collapse
            // into a dense primitive. Every ordinary segment shares the same
            // continuous policy as the static cache.
            let visualLOD = (isGap || isLiveMoveSegment)
                ? SegmentTimelineSubtitleVisualLODStyle(
                    mode: .box,
                    lineThickness: 1 / scale
                )
                : SegmentTimelineSubtitleVisualLODPolicy.style(
                    renderWidth: visualLODRenderWidth ?? rect.width,
                    displayScale: scale,
                    segmentHeight: rect.height
                )
            let visualLODChanged = appliedVisualLOD != visualLOD
            // Entering or leaving the live-move replacement changes the text
            // containment box, so this pass must write line geometry even when
            // the projected rect happens to be unchanged.
            let liveMoveStyleChanged = appliedLiveMoveStyle != isLiveMoveSegment
            let bodyContentPresentationChanged =
                appliedBodyContentOpacity != bodyContentOpacity
                || liveMoveStyleChanged
                || appliedHidesCanonicalBodyOutline
                    != hidesCanonicalBodyOutline
                || visualLODChanged
            applyHighlight(
                isHighlighted,
                config: config,
                configurationGeneration: configurationGeneration,
                bodyContentOpacity: bodyContentOpacity,
                liveMoveStyle: isLiveMoveSegment,
                hidesCanonicalBodyOutline: hidesCanonicalBodyOutline,
                visualLOD: visualLOD
            )
            let wasHidden = rootLayer.isHidden
            // A hidden node's children may have been left at another node's
            // geometry by an earlier document change, so re-entry always takes
            // the full write set.
            #if DEBUG
            // A/B seam: the pre-optimization write set is reproducible in the
            // same process, so the node-count cost curve is measured before and
            // after in one run instead of across two builds.
            let previousRect =
                (wasHidden || Self.forcesFullWriteSetForTesting)
                ? nil
                : appliedRect
            #else
            let previousRect = wasHidden ? nil : appliedRect
            #endif
            let arrowPresentationChanged =
                appliedBoundaryArrowVisibility != boundaryArrowVisibility
            let diamondPresentationChanged =
                appliedShowsStartDiamond != showsStartDiamond
                || appliedShowsEndDiamond != showsEndDiamond
                || appliedDiamondIsSelected != diamondIsSelected
                || appliedDiamondIsMergePreview != diamondIsMergePreview
                || appliedLiveVisualKind != liveVisualKind
            let seamPresentationChanged =
                appliedOwnsStartSeam != ownsStartSeam
                || appliedOwnsEndSeam != ownsEndSeam
            // `applyHighlight` above has already written the target stroke
            // width, and the outline path is inset by half of it. Selection or
            // playhead emphasis can change that width with an unchanged rect,
            // arrow, diamond and seam set, so the path has to be rebuilt for
            // the new inset or an emphasized border keeps the inactive one.
            let outlineStrokeWidthChanged =
                appliedBodyOutlineLineWidth != bodyOutlineLayer.lineWidth
            if let previousRect,
               previousRect == rect,
               appliedTextLayoutGeneration == textLayoutGeneration,
               appliedIsSoleSilenceRow == isSoleSilenceRow,
               !arrowPresentationChanged,
               !diamondPresentationChanged,
               !seamPresentationChanged,
               !outlineStrokeWidthChanged,
               !bodyContentPresentationChanged {
                #if DEBUG
                Self.skippedApplyCount &+= 1
                #endif
                return
            }
            let resizes = previousRect?.size != rect.size
                || appliedTextLayoutGeneration != textLayoutGeneration
                || appliedIsSoleSilenceRow != isSoleSilenceRow
                || arrowPresentationChanged
                || diamondPresentationChanged
                || seamPresentationChanged
                || outlineStrokeWidthChanged
                || visualLODChanged
                || liveMoveStyleChanged
            appliedTextLayoutGeneration = textLayoutGeneration
            appliedIsSoleSilenceRow = isSoleSilenceRow
            appliedRect = rect
            appliedBoundaryArrowVisibility = boundaryArrowVisibility
            appliedShowsStartDiamond = showsStartDiamond
            appliedShowsEndDiamond = showsEndDiamond
            appliedOwnsStartSeam = ownsStartSeam
            appliedOwnsEndSeam = ownsEndSeam
            appliedDiamondIsSelected = diamondIsSelected
            appliedDiamondIsMergePreview = diamondIsMergePreview
            appliedLiveVisualKind = liveVisualKind
            let targetZPosition = Self.zPosition(
                diamondIsSelected: diamondIsSelected,
                liveVisualKind: liveVisualKind
            )
            if rootLayer.zPosition != targetZPosition {
                rootLayer.zPosition = targetZPosition
            }
            // Diamonds are always in front of every body, including this
            // node's own lifted whole-move replacement.
            let targetDiamondZPosition = SubtitleSegmentVisualContract
                .diamondChromeZ(isLiveMoveParticipant: isLiveMoveSegment)
            if diamondChromeRootLayer.zPosition != targetDiamondZPosition {
                diamondChromeRootLayer.zPosition = targetDiamondZPosition
            }
            if wasHidden {
                rootLayer.isHidden = false
            }
            rootLayer.position = rect.origin
            diamondChromeRootLayer.position = rect.origin
            #if DEBUG
            Self.positionWriteCount &+= 1
            #endif
            guard resizes else {
                // Translation-only input: every remaining property below is a
                // pure function of `rect.size` and `config`, both unchanged.
                return
            }
            #if DEBUG
            Self.resizeWriteCount &+= 1
            #endif
            rootLayer.bounds = CGRect(
                origin: .zero,
                size: rect.size
            )
            diamondChromeRootLayer.bounds = CGRect(
                origin: .zero,
                size: rect.size
            )
            let localBodyRect = Self.bodyPrimitiveRect(
                size: rect.size,
                visualLOD: visualLOD
            )
            densityFillLayer.frame = localBodyRect
            speakerStripeLayer.frame = CGRect(
                x: 0,
                y: 0,
                width: SubtitleSegmentVisualContract.speakerStripeWidth,
                height: rect.height
            )
            applySpeakerStripeVisibility(segmentWidth: rect.width)
            applyBodyOutline(
                rect: localBodyRect,
                ownsStartSeam: ownsStartSeam,
                ownsEndSeam: ownsEndSeam
            )

            let arrowsFit =
                SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                    segmentWidth: rect.width,
                    arrowWidth: config.arrowWidth,
                    arrowInteriorInset: config.arrowInset
                )
            let placementIsRenderable =
                arrowsFit || boundaryArrowVisibility.usesExteriorPlacement
            let showsStartArrow =
                placementIsRenderable
                    && boundaryArrowVisibility.showsStartArrow
            let showsEndArrow =
                placementIsRenderable
                    && boundaryArrowVisibility.showsEndArrow
            startArrowLayer.isHidden = !showsStartArrow
            endArrowLayer.isHidden = !showsEndArrow
            startArrowLayer.opacity = Float(
                max(0, min(1, boundaryArrowVisibility.startOpacity))
            )
            endArrowLayer.opacity = Float(
                max(0, min(1, boundaryArrowVisibility.endOpacity))
            )
            if showsStartArrow || showsEndArrow {
                let arrowBounds = CGRect(
                    x: 0,
                    y: 0,
                    width: config.arrowWidth,
                    height: config.arrowHeight
                )
                startArrowLayer.bounds = arrowBounds
                endArrowLayer.bounds = arrowBounds
                applyBoundaryHandlePaths(
                    placement: boundaryArrowVisibility.placement,
                    config: config
                )
                let centerOffset = SubtitleSegmentArrowVisibilityPolicy
                    .arrowCenterOffsetFromBoundary(
                        placement: boundaryArrowVisibility.placement,
                        arrowWidth: config.arrowWidth,
                        arrowInteriorInset: config.arrowInset
                    )
                startArrowLayer.position = CGPoint(
                    x: centerOffset,
                    y: rect.height / 2
                )
                endArrowLayer.position = CGPoint(
                    x: rect.width - centerOffset,
                    y: rect.height / 2
                )
            }

            // Diamonds share the whole-pair zoom threshold with the subtitle
            // boundary handles. A selected micro segment still has exterior
            // arrows, so it also keeps its diamonds. Neighbour-specific hiding
            // of one facing arrow is intentionally irrelevant: that shared
            // boundary still needs its diamond.
            let showsBoundaryHandlesAtCurrentZoom =
                SubtitleSegmentArrowVisibilityPolicy.resolvedArrowPlacement(
                    segmentWidth: rect.width,
                    arrowWidth: config.arrowWidth,
                    arrowInteriorInset: config.arrowInset,
                    isSelected: diamondIsSelected
                ) != nil

            applyDiamonds(
                showsStart:
                    showsStartDiamond
                    && !isGap
                    && showsBoundaryHandlesAtCurrentZoom,
                showsEnd:
                    showsEndDiamond
                    && !isGap
                    && showsBoundaryHandlesAtCurrentZoom,
                isSelected: diamondIsSelected,
                isMergePreview: diamondIsMergePreview,
                rect: rect,
                config: config
            )
            applyLivePreviewChrome(
                kind: liveVisualKind,
                rect: rect,
                config: config
            )

            if isGap {
                // The gap "+" is the same affordance in the settled page and
                // in this scene.
                let textInset: CGFloat = 8
                let textHeight = min(
                    rect.height,
                    ceil(max(config.fontSize, 28) * 1.35)
                )
                presentsTextLines = hasText
                textLayer.isHidden = !hasText
                // SOLGAP1127: the sole whole-timeline gap centres its "+" a
                // fixed distance after its start (the lane's hit target uses
                // the same `SoleSilenceRowAddPolicy` offset); every other gap
                // keeps the full-width centred layer.
                let fullTextWidth = max(0, rect.width - textInset * 2)
                let textWidth: CGFloat
                let textX: CGFloat
                if isSoleSilenceRow {
                    textWidth = min(
                        fullTextWidth,
                        TimelineSubtitleSegmentTouchSelectionPolicy
                            .gapAddHitTargetPreferredWidth
                    )
                    let centerX = SoleSilenceRowAddPolicy.glyphCenterOffset(
                        blockWidth: rect.width,
                        isSoleSilenceRow: true
                    )
                    textX = max(textInset, centerX - textWidth / 2)
                } else {
                    textWidth = fullTextWidth
                    textX = textInset
                }
                textLayer.position = CGPoint(
                    x: textX,
                    y: max(0, (rect.height - textHeight) / 2)
                )
                textLayer.bounds = CGRect(
                    x: 0,
                    y: 0,
                    width: textWidth,
                    height: textHeight
                )
                hideLineLayers(from: 1)
                assertLineTextStyleIfNeeded(presentedLineCount: hasText ? 1 : 0)
            } else {
                // IMPORTANT!! One presentation for every zoom, identical to the
                // settled page: top-aligned at `topInset`, leading-aligned at
                // the safe-area inset, one layer per wrapped line at the shared
                // line advance, and no text at all below the legibility width.
                // The previous centered single line is what made subtitle text
                // jump the instant a pinch replaced the settled page.
                let rendersText = hasText
                    && SubtitleSegmentBlockTextLayoutPolicy.rendersText(
                        segmentWidth: rect.width
                    )
                if rendersText, wrappedLinesGeneration != textLayoutGeneration {
                    // Settled-cadence only: gesture begin, gesture commit,
                    // document/config change, or the first input at which this
                    // block becomes wide enough to show text.
                    wrappedLinesGeneration = textLayoutGeneration
                    displayLines = SubtitleSegmentBlockTextLayoutPolicy
                        .displayLines(
                            text: resolvedText,
                            segmentWidth: rect.width,
                            arrowInset: config.arrowInset,
                            arrowWidth: config.arrowWidth,
                            fontSize: config.fontSize
                        )
                    syncLineLayerStrings()
                }
                let lineCount = rendersText ? displayLines.count : 0
                presentsTextLines = lineCount > 0
                let containsTextLines = containsTextLinesInsideBlock
                for index in 0..<lineCount {
                    let frame = SubtitleSegmentBlockTextLayoutPolicy.lineFrame(
                        index: index,
                        segmentWidth: rect.width,
                        fontSize: config.fontSize,
                        arrowInset: config.arrowInset,
                        arrowWidth: config.arrowWidth
                    )
                    let layer = lineLayer(at: index)
                    layer.isHidden = false
                    layer.position = frame.origin
                    // Canonical box, or the live-move containment box: same
                    // glyph origin (lines are leading-aligned from a zero
                    // anchor point), extended to the block's own trailing edge
                    // so `truncationMode = .end` and `masksToBounds` bound the
                    // frozen line to the replacement block instead of to the
                    // much narrower safe-area box.
                    layer.bounds = containsTextLines
                        ? CGRect(
                            origin: .zero,
                            size: CGSize(
                                width: max(
                                    frame.width,
                                    rect.width - frame.minX
                                ),
                                height: Self.containmentLineHeight(
                                    advance: frame.height,
                                    fontSize: config.fontSize
                                )
                            )
                        )
                        : CGRect(origin: .zero, size: frame.size)
                }
                hideLineLayers(from: lineCount)
                assertLineTextStyleIfNeeded(presentedLineCount: lineCount)
            }
            // IMPORTANT!! Root bounds change with the new time projection.
            // Text, arrows and diamonds remain fixed-size children: their
            // glyph, stroke and physical size never inherit the zoom ratio.
        }

        private func applyDiamonds(
            showsStart: Bool,
            showsEnd: Bool,
            isSelected: Bool,
            isMergePreview: Bool,
            rect: CGRect,
            config: TimelineSegmentSurfaceLayerConfig
        ) {
            startGuideLayer.isHidden = !showsStart
            endGuideLayer.isHidden = !showsEnd
            diamondChromeRootLayer.isHidden = !(showsStart || showsEnd)
            for layer in [startTopDiamondLayer, startBottomDiamondLayer] {
                layer.isHidden = !showsStart
            }
            for layer in [endTopDiamondLayer, endBottomDiamondLayer] {
                layer.isHidden = !showsEnd
            }
            guard showsStart || showsEnd else { return }

            // Match `SubtitleBoundaryHandleVisualState.resolve` exactly:
            // selection owns the fill/0.7 opacity when selection and merge
            // overlap, while merge still owns scale and shadow emphasis.
            let fillColor = isSelected
                ? config.diamondSelectedFillColor
                : (isMergePreview
                    ? config.diamondMergeFillColor
                    : config.diamondIdleFillColor)
            let scale: CGFloat = isMergePreview ? 1.36 : 1
            let baseShadowOpacity = isMergePreview
                ? SubtitleSegmentVisualContract.mergeDiamondShadowOpacity
                : (isSelected
                    ? SubtitleSegmentVisualContract.selectedDiamondShadowOpacity
                    : 0)
            let shadowOpacity = config.diamondShadowsEnabled
                ? baseShadowOpacity
                    * max(0, config.diamondShadowOpacityMultiplier)
                : 0
            for layer in [
                startTopDiamondLayer,
                startBottomDiamondLayer,
                endTopDiamondLayer,
                endBottomDiamondLayer
            ] {
                layer.fillColor = fillColor.cgColor
                layer.lineWidth = SubtitleSegmentVisualContract
                    .diamondOutlineWidth(
                        isHighlighted: isSelected || isMergePreview
                    )
                layer.opacity = isSelected
                    ? SubtitleSegmentVisualContract.selectedDiamondOpacity
                    : SubtitleSegmentVisualContract.sharpSegmentOpacity
                layer.shadowColor = fillColor.cgColor
                layer.shadowOpacity = Float(min(1, shadowOpacity))
                layer.shadowRadius = isMergePreview
                    ? 8
                    : (isSelected ? 3 : 0)
                layer.setAffineTransform(
                    CGAffineTransform(scaleX: scale, y: scale)
                )
            }
            let guidePathStart = CGMutablePath()
            guidePathStart.move(to: CGPoint(x: 0, y: -config.topY))
            guidePathStart.addLine(
                to: CGPoint(x: 0, y: config.surfaceHeight - config.topY)
            )
            startGuideLayer.path = guidePathStart
            let guidePathEnd = CGMutablePath()
            guidePathEnd.move(to: CGPoint(x: rect.width, y: -config.topY))
            guidePathEnd.addLine(
                to: CGPoint(
                    x: rect.width,
                    y: config.surfaceHeight - config.topY
                )
            )
            endGuideLayer.path = guidePathEnd
            startTopDiamondLayer.position = CGPoint(x: 0, y: 0)
            startBottomDiamondLayer.position = CGPoint(x: 0, y: rect.height)
            endTopDiamondLayer.position = CGPoint(x: rect.width, y: 0)
            endBottomDiamondLayer.position = CGPoint(
                x: rect.width,
                y: rect.height
            )
        }

        /// The body outline is centred at
        /// `SubtitleSegmentVisualContract.outlineStrokeInset(lineWidth:)`, so
        /// the whole stroke lands inside the block for every width.
        ///
        /// This used to inset by a fixed `0.5` regardless of
        /// `bodyOutlineLayer.lineWidth`. That is the correct half-inset for the
        /// 1 pt inactive width only: at the 2 pt emphasized width the stroke
        /// ran from `-0.5` to `1.5`, painting 1.5 pt on the block and half a
        /// point outside it, over the neighbouring block or the lane
        /// background. Every other owner of the same outline — the SwiftUI
        /// chrome overlay and the localized playback highlight — insets by
        /// `lineWidth / 2`, so the identical segment state reported a different
        /// on-block thickness depending on which surface painted it, and an
        /// edit-mode selection (which is what promotes the width to 2 pt) never
        /// reached its nominal border.
        private func applyBodyOutline(
            rect: CGRect,
            ownsStartSeam: Bool,
            ownsEndSeam: Bool
        ) {
            let width = max(1, rect.width)
            let height = max(1, rect.height)
            let minX = rect.minX
            let minY = rect.minY
            let inset = SubtitleSegmentVisualContract.outlineStrokeInset(
                lineWidth: bodyOutlineLayer.lineWidth
            )
            let path = CGMutablePath()
            path.move(to: CGPoint(x: minX, y: minY + inset))
            path.addLine(to: CGPoint(x: minX + width, y: minY + inset))
            path.move(to: CGPoint(x: minX, y: minY + max(inset, height - inset)))
            path.addLine(
                to: CGPoint(
                    x: minX + width,
                    y: minY + max(inset, height - inset)
                )
            )
            if ownsStartSeam {
                path.move(to: CGPoint(x: minX + inset, y: minY))
                path.addLine(to: CGPoint(x: minX + inset, y: minY + height))
            }
            if ownsEndSeam {
                let x = minX + max(inset, width - inset)
                path.move(to: CGPoint(x: x, y: minY))
                path.addLine(to: CGPoint(x: x, y: minY + height))
            }
            bodyOutlineLayer.path = path
            appliedBodyOutlineLineWidth = bodyOutlineLayer.lineWidth
        }

        private static func bodyPrimitiveRect(
            size: CGSize,
            visualLOD: SegmentTimelineSubtitleVisualLODStyle
        ) -> CGRect {
            let resolvedSize = CGSize(
                width: max(1, size.width),
                height: max(1, size.height)
            )
            guard visualLOD.mode == .line else {
                return CGRect(origin: .zero, size: resolvedSize)
            }
            let thickness = min(resolvedSize.height, max(0.5, visualLOD.lineThickness))
            return CGRect(
                x: 0,
                y: (resolvedSize.height - thickness) / 2,
                width: resolvedSize.width,
                height: thickness
            )
        }

        private static func zPosition(
            diamondIsSelected: Bool,
            liveVisualKind: SubtitleTimelineLivePresentationPacket.VisualKind
        ) -> CGFloat {
            if liveVisualKind.isWholeSegmentMove {
                return SubtitleSegmentVisualContract.movingSegmentZ
            }
            // Selected bodies remain below the host-level active-handle chrome.
            // The selected diamonds themselves are rendered by that dedicated
            // retained owner at `activeHandleZ`.
            if diamondIsSelected {
                return SubtitleSegmentVisualContract.selectedSegmentZ
            }
            return SubtitleSegmentVisualContract.normalSegmentZ
        }

        private func applyLivePreviewChrome(
            kind: SubtitleTimelineLivePresentationPacket.VisualKind,
            rect: CGRect,
            config: TimelineSegmentSurfaceLayerConfig
        ) {
            let isVisible = kind != .none
            let showsExtendedBoundaryLines = isVisible && kind != .segmentReorder
            livePreviewOutlineLayer.isHidden = !isVisible
            livePreviewStartBoundaryLayer.isHidden = !showsExtendedBoundaryLines
            livePreviewEndBoundaryLayer.isHidden = !showsExtendedBoundaryLines
            guard isVisible else { return }

            let color = config.liveEditPreviewColor.cgColor
            let localBounds = CGRect(origin: .zero, size: rect.size)
            livePreviewOutlineLayer.path = CGPath(
                rect: localBounds.insetBy(dx: 1, dy: 1),
                transform: nil
            )
            livePreviewOutlineLayer.strokeColor = color
            livePreviewOutlineLayer.lineWidth = kind == .boundaryTrim ? 2.3 : 2
            livePreviewOutlineLayer.lineDashPattern = kind == .boundaryTrim
                ? SubtitleSegmentVisualContract.boundaryLayerDashPattern
                : nil

            let startPath = CGMutablePath()
            startPath.move(to: CGPoint(x: 0.5, y: -4))
            startPath.addLine(to: CGPoint(x: 0.5, y: rect.height + 4))
            livePreviewStartBoundaryLayer.path = startPath
            let endPath = CGMutablePath()
            let endX = max(0.5, rect.width - 0.5)
            endPath.move(to: CGPoint(x: endX, y: -4))
            endPath.addLine(to: CGPoint(x: endX, y: rect.height + 4))
            livePreviewEndBoundaryLayer.path = endPath
            for boundaryLayer in [
                livePreviewStartBoundaryLayer,
                livePreviewEndBoundaryLayer
            ] {
                boundaryLayer.strokeColor = color
                boundaryLayer.lineWidth = kind == .boundaryTrim ? 2.3 : 2
                boundaryLayer.lineDashPattern = kind == .boundaryTrim
                    ? SubtitleSegmentVisualContract.boundaryLayerDashPattern
                    : nil
            }

            if kind.isWholeSegmentMove {
                livePreviewOutlineLayer.shadowColor = UIColor.black.cgColor
                livePreviewOutlineLayer.shadowOpacity =
                    SubtitleSegmentVisualContract.segmentMoveShadowOpacity
                livePreviewOutlineLayer.shadowRadius = 6
                livePreviewOutlineLayer.shadowOffset = CGSize(width: 0, height: 4)
                // The outline moves on every input sample. Pinning the shadow
                // geometry avoids Core Animation deriving an alpha mask at the
                // 240-Hz interaction cadence.
                livePreviewOutlineLayer.shadowPath = livePreviewOutlineLayer.path
            } else {
                livePreviewOutlineLayer.shadowOpacity = 0
                livePreviewOutlineLayer.shadowRadius = 0
                livePreviewOutlineLayer.shadowOffset = .zero
                livePreviewOutlineLayer.shadowPath = nil
            }
        }

        private func applyHighlight(
            _ highlighted: Bool,
            config: TimelineSegmentSurfaceLayerConfig,
            configurationGeneration: Int,
            bodyContentOpacity: Float,
            liveMoveStyle: Bool = false,
            hidesCanonicalBodyOutline: Bool = false,
            visualLOD: SegmentTimelineSubtitleVisualLODStyle
        ) {
            guard highlighted != isHighlighted
                    || highlightConfigurationGeneration
                        != configurationGeneration
                    || appliedBodyContentOpacity != bodyContentOpacity
                    || appliedLiveMoveStyle != liveMoveStyle
                    || appliedHidesCanonicalBodyOutline
                        != hidesCanonicalBodyOutline
                    || appliedVisualLOD != visualLOD else {
                return
            }
            isHighlighted = highlighted
            highlightConfigurationGeneration = configurationGeneration
            appliedLiveMoveStyle = liveMoveStyle
            appliedHidesCanonicalBodyOutline =
                hidesCanonicalBodyOutline
            appliedVisualLOD = visualLOD
            let clampedBodyContentOpacity = max(
                0,
                min(SubtitleSegmentVisualContract.sharpSegmentOpacity, bodyContentOpacity)
            )
            appliedBodyContentOpacity = clampedBodyContentOpacity
            let fillColor = if liveMoveStyle {
                config.subtitleMoveFillColor
            } else {
                isGap
                    ? (highlighted
                        ? config.selectedGapFillColor
                        : config.gapFillColor)
                    : (highlighted
                        ? config.selectedFillColor
                        : config.subtitleFillColor)
            }
            let resolvedFillColor = fillColor.withAlphaComponent(
                fillColor.cgColor.alpha * CGFloat(clampedBodyContentOpacity)
            )
            let usesDenseLine = visualLOD.mode == .line
            rootLayer.backgroundColor = usesDenseLine
                ? UIColor.clear.cgColor
                : resolvedFillColor.cgColor
            densityFillLayer.isHidden = !usesDenseLine
            densityFillLayer.backgroundColor =
                (highlighted || liveMoveStyle ? nil : speakerColor)?
                    .copy(alpha: CGFloat(clampedBodyContentOpacity))
                ?? resolvedFillColor.cgColor
            let strokeColor = highlighted
                ? config.selectedStrokeColor
                : isGap
                    ? config.gapInactiveStrokeColor
                    : config.inactiveStrokeColor
            rootLayer.borderColor = strokeColor.withAlphaComponent(
                strokeColor.cgColor.alpha * CGFloat(clampedBodyContentOpacity)
            ).cgColor
            rootLayer.borderWidth = 0
            bodyOutlineLayer.strokeColor = strokeColor.cgColor
            // SEGPRO1205: an idle silence reads as an empty slot, so its
            // outline is dashed; the selected one keeps the solid emphasis.
            bodyOutlineLayer.lineDashPattern = SubtitleSegmentVisualContract
                .usesSilenceDashedOutline(
                    isGap: isGap,
                    isHighlighted: highlighted,
                    isLiveMove: liveMoveStyle
                )
                ? SubtitleSegmentVisualContract.silenceOutlineLayerDashPattern
                : nil
            bodyOutlineLayer.lineWidth = usesDenseLine
                ? min(visualLOD.lineThickness, 1 / max(1, config.displayScale))
                : SubtitleSegmentVisualContract.segmentOutlineWidth(
                    isEmphasized: highlighted
                )
            // Reorder-affected canonical nodes relinquish their body outline.
            // Only the selected moving node receives the red live-preview
            // outline, avoiding both doubled edges and red crossed neighbours.
            bodyOutlineLayer.opacity = hidesCanonicalBodyOutline
                ? 0
                : clampedBodyContentOpacity
            for index in 0...overflowLineLayers.count {
                lineLayer(at: index).opacity = clampedBodyContentOpacity
            }
            if isGap, let lineTextStyle {
                // WCAG 1.4.1: the active "+" also changes weight, from the
                // same policy the SwiftUI tile reads (UXD015H cue 3).
                self.lineTextStyle = lineTextStyle.replacingForegroundColor(
                    liveMoveStyle
                        ? config.subtitleMoveTextColor.cgColor
                        : highlighted
                        ? config.gapTextColor.cgColor
                        : config.gapInactiveTextColor.cgColor,
                    font: UIFont.systemFont(
                        ofSize: config.fontSize,
                        weight: TimelineSilenceAddGlyphCuePolicy
                            .weight(isActive: highlighted).uiFontWeight
                    )
                )
            }
            applyBoundaryHandlePaint(config: config)
            // Selection and playhead emphasis toggle with an unchanged rect,
            // so the stripe follows the highlight here as well as on resize.
            applySpeakerStripeVisibility(
                segmentWidth: appliedRect?.width ?? 0
            )
            applyLineTextStyle()
        }

        private func applySpeakerStripeVisibility(segmentWidth: CGFloat) {
            speakerStripeLayer.isHidden = !SubtitleSegmentVisualContract
                .showsSpeakerStripe(
                    hasSpeakerColor: speakerColor != nil,
                    isGap: isGap,
                    isHighlighted: isHighlighted,
                    isLiveMove: appliedLiveMoveStyle,
                    usesDenseLine: appliedVisualLOD?.mode == .line,
                    segmentWidth: segmentWidth
                )
        }

        /// SEGPRO1205 (owner 2026-12-05, "시안 B"): a boundary handle is
        /// painted only on the highlighted segment. The layers stay mounted
        /// and positioned for every width-eligible segment, so visibility,
        /// placement and the page's hit targets are unchanged; an idle
        /// segment simply paints nothing there.
        private func applyBoundaryHandlePaint(
            config: TimelineSegmentSurfaceLayerConfig
        ) {
            let paints = SubtitleSegmentVisualContract.paintsBoundaryHandle(
                isHighlighted: isHighlighted,
                isLiveMove: appliedLiveMoveStyle
            )
            let arrowFillColor = isHighlighted
                ? config.arrowFillColor
                : config.arrowIdleFillColor
            let fill = paints ? arrowFillColor.cgColor : UIColor.clear.cgColor
            let stroke = paints
                ? config.arrowStrokeColor.cgColor
                : UIColor.clear.cgColor
            for arrowLayer in [startArrowLayer, endArrowLayer] {
                arrowLayer.fillColor = fill
                arrowLayer.strokeColor = stroke
            }
        }

        /// The handle hugs its own boundary: an interior handle sits on the
        /// boundary side of its box, an exterior one (selected micro segment)
        /// is mirrored so it still touches the boundary from outside.
        private func applyBoundaryHandlePaths(
            placement: SubtitleSegmentArrowPlacement,
            config: TimelineSegmentSurfaceLayerConfig
        ) {
            guard appliedBoundaryHandlePathPlacement != placement else {
                return
            }
            appliedBoundaryHandlePathPlacement = placement
            let interior = placement == .interior
            startArrowLayer.path = Self.arrowPath(
                edge: .start,
                hugsMinX: interior,
                width: config.arrowWidth,
                height: config.arrowHeight
            )
            endArrowLayer.path = Self.arrowPath(
                edge: .end,
                hugsMinX: !interior,
                width: config.arrowWidth,
                height: config.arrowHeight
            )
        }

        func hide() {
            rootLayer.isHidden = true
            diamondChromeRootLayer.isHidden = true
        }

        func removeFromParentLayer() {
            rootLayer.removeFromSuperlayer()
            diamondChromeRootLayer.removeFromSuperlayer()
        }

        private static let disabledActions: [String: CAAction] = [
            "position": NSNull(),
            "bounds": NSNull(),
            "hidden": NSNull(),
            "path": NSNull(),
            "transform": NSNull(),
            "backgroundColor": NSNull(),
            "borderColor": NSNull(),
            "borderWidth": NSNull(),
            "string": NSNull(),
            "contents": NSNull(),
            "foregroundColor": NSNull()
        ]

        private static func arrowPath(
            edge: SubtitleBoundaryEdge,
            hugsMinX: Bool,
            width: CGFloat,
            height: CGFloat
        ) -> CGPath {
            SubtitleSegmentVisualContract.boundaryHandlePath(
                edge: edge,
                hugsMinX: hugsMinX,
                in: CGRect(x: 0, y: 0, width: width, height: height)
            )
        }

        private static func diamondPath(in rect: CGRect) -> CGPath {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            path.closeSubpath()
            // Match `DesktopLikeDiamondView`'s fixed black minus mark without
            // adding another retained layer per handle.
            path.move(to: CGPoint(x: rect.midX - 4, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX + 4, y: rect.midY))
            return path
        }
    }
}
