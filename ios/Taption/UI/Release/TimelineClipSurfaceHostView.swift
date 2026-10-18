import Combine
import SwiftUI
import TaptionCoreEngine
import UIKit

/// A semantic timeline marker anchored to the clip-lane bottom edge by the
/// retained clip surface. Keeping this value in the same immutable config as
/// the clip chrome makes the marker consume the exact same frame projection
/// during playback, pan and pinch.
struct TimelineClipSurfaceMidlineMarker: Equatable {
    let id: String
    let frame: Int
    let color: UIColor
    /// Drives the non-colour kind cue (`TimelineMarkerKindCuePolicy`).
    var contentKind: TimelineMarkerContentKind = .unannotated

    static func == (
        lhs: TimelineClipSurfaceMidlineMarker,
        rhs: TimelineClipSurfaceMidlineMarker
    ) -> Bool {
        lhs.id == rhs.id
            && lhs.frame == rhs.frame
            && lhs.color.isEqual(rhs.color)
            && lhs.contentKind == rhs.contentKind
    }
}

struct TimelineClipSurfaceLayerConfig: Equatable {
    let topY: CGFloat
    let height: CGFloat
    let regularFillColor: UIColor
    let selectedFillColor: UIColor
    let regularStrokeColor: UIColor
    let selectedStrokeColor: UIColor
    let textColor: UIColor
    let arrowFillColor: UIColor
    let arrowStrokeColor: UIColor
    let deleteFillColor: UIColor
    let deleteStrokeColor: UIColor
    let fontSize: CGFloat
    let arrowWidth: CGFloat
    let arrowHeight: CGFloat
    let arrowInset: CGFloat
    let displayScale: CGFloat
    let isPlaying: Bool
    /// Dynamic trim-preview arrows are drawn in the waveform plane, so the
    /// retained clip node must not paint a duplicate canonical pair.
    let hidesTrimArrowsDuringPreview: Bool
    /// The SwiftUI drag layer owns this clip's transient move preview. Hiding
    /// its canonical retained node prevents a stale border/title at the source.
    let suppressedClipID: String?
    /// Only seams that actually own a square/dissolve handle need the larger
    /// clearance. Every other clip arrow uses the subtitle arrow's 3pt inset.
    let protectedLeadingClipIDs: Set<String>
    let protectedTrailingClipIDs: Set<String>
    /// Marker pins are passive chrome. They stay behind clip borders and trim
    /// controls, but above the waveform and attach to the clip lane's bottom
    /// edge at the exact frame X.
    let midlineMarkers: [TimelineClipSurfaceMidlineMarker]
}

struct TimelineClipSurfaceHostView: UIViewRepresentable {
    let renderClock: TimelineRenderClock
    let config: TimelineClipSurfaceLayerConfig
    let initialSnapshot: TimelineSnapshot
    let initialFrameInput: TimelineFrameInput
    var presentationCoordinator: SubtitleTimelineCommittedPresentationCoordinator? = nil

    func makeUIView(context: Context) -> TimelineClipSurfaceHostUIView {
        let view = TimelineClipSurfaceHostUIView()
        view.isUserInteractionEnabled = false
        view.configure(config)
        view.configureMaterializedGeometry(
            contentWidth: initialFrameInput.contentWidth
        )
        view.bind(presentationCoordinator, snapshot: initialSnapshot, frameInput: initialFrameInput)
        TimelinePinchSurfaceCoordinator.shared.registerGeometrySurface(view)
        // A-2 readout: this surface draws the clip boxes, so contract 1 has to
        // be able to name it. A mounted lane that never records is the defect;
        // a lane that is never mounted must not read as one.
        TimelineRetainedLaneFrameSyncLedger.shared.registerMountedLane(
            role: TimelineClipSurfaceHostUIView.laneRole
        )
        renderClock.setSegmentSurfaceConsumer(
            owner: view,
            role: "clip_surface"
        ) {
            [weak view, weak clock = renderClock] snapshot, frameInput in
            guard let view else { return }
            view.applyRenderClockFrame(snapshot: snapshot, frameInput: frameInput)
            view.recordLaneFrameSample(
                frameInput: frameInput,
                clockInstanceID: clock?.instanceID ?? 0,
                presentationGeneration: clock?.presentationGeneration ?? 0
            )
        }
        renderClock.setMarkerPreviewConsumer(owner: view) { [weak view] update in
            view?.applyMarkerPreview(update)
        }
        view.onDismantle = { [renderClock, weak view] in
            guard let view else { return }
            view.bind(nil)
            TimelinePinchSurfaceCoordinator.shared
                .unregisterGeometrySurface(view)
            TimelineRetainedLaneFrameSyncLedger.shared.unregisterMountedLane(
                role: TimelineClipSurfaceHostUIView.laneRole
            )
            renderClock.removeSegmentSurfaceConsumer(owner: view)
            renderClock.removeMarkerPreviewConsumer(owner: view)
        }
        renderClock.requestSettlingTick()
        return view
    }

    func updateUIView(
        _ view: TimelineClipSurfaceHostUIView,
        context: Context
    ) {
        view.configure(config)
        // The materialized width has to be adopted BEFORE this pass's frame is
        // applied, so the clip edges never render one pass on the outgoing zoom
        // width while the ruler beside them is already on the incoming one.
        view.configureMaterializedGeometry(
            contentWidth: initialFrameInput.contentWidth
        )
        view.bind(presentationCoordinator, snapshot: initialSnapshot, frameInput: initialFrameInput)
        renderClock.requestSettlingTick()
    }

    static func dismantleUIView(
        _ view: TimelineClipSurfaceHostUIView,
        coordinator: ()
    ) {
        view.onDismantle?()
    }
}

@MainActor
final class TimelineClipSurfaceHostUIView: UIView,
    TimelinePinchGeometrySurfaceParticipant, SubtitleTimelineCommittedPresentationConsumer {
    /// A compact retained marker pin. The root is inserted before clip nodes,
    /// which deliberately keeps it under clip borders, filename glyphs and
    /// trim controls while preserving its visibility above the waveform lane.
    private final class MidlineMarkerNode {
        let rootLayer = CALayer()
        private let poleLayer = CAShapeLayer()
        private let pennantLayer = CAShapeLayer()
        private let memoDotLayer = CAShapeLayer()
        private var markerID = ""
        private var contentKind: TimelineMarkerContentKind = .unannotated
        private var configurationGeneration = -1
        var visibilityGeneration = -1

        init(parentLayer: CALayer) {
            rootLayer.anchorPoint = .zero
            rootLayer.masksToBounds = false
            rootLayer.isHidden = true
            rootLayer.actions = Self.disabledActions
            // Clip nodes use `addSublayer`, so inserting this at zero gives
            // the marker stable behind-clip ordering even as nodes are pooled.
            parentLayer.insertSublayer(rootLayer, at: 0)

            for layer in [poleLayer, pennantLayer, memoDotLayer] {
                layer.anchorPoint = .zero
                layer.actions = Self.disabledActions
                layer.setAffineTransform(.identity)
                rootLayer.addSublayer(layer)
            }
            poleLayer.fillColor = nil
            poleLayer.lineCap = .round
            poleLayer.lineJoin = .round
            pennantLayer.lineJoin = .round
        }

        #if DEBUG
        var presentedMarkerIDForTesting: String? {
            rootLayer.isHidden ? nil : markerID
        }

        var centerForTesting: CGPoint? {
            guard !rootLayer.isHidden else { return nil }
            return CGPoint(
                x: rootLayer.frame.midX,
                y: rootLayer.frame.midY
            )
        }

        var bottomAnchorForTesting: CGPoint? {
            guard !rootLayer.isHidden else { return nil }
            return CGPoint(x: rootLayer.frame.midX, y: rootLayer.frame.maxY)
        }

        var isBehindClipChromeForTesting: Bool {
            rootLayer.superlayer?.sublayers?.first === rootLayer
        }

        var kindCueForTesting: (
            kind: TimelineMarkerContentKind,
            pennantPath: CGPath?,
            showsMemoDot: Bool,
            rootBounds: CGRect
        )? {
            guard !rootLayer.isHidden else { return nil }
            return (
                kind: contentKind,
                pennantPath: pennantLayer.path,
                showsMemoDot: !memoDotLayer.isHidden && memoDotLayer.path != nil,
                rootBounds: rootLayer.bounds
            )
        }
        #endif

        func apply(
            marker: TimelineClipSurfaceMidlineMarker,
            screenX: CGFloat,
            bottomY: CGFloat,
            displayScale: CGFloat,
            configurationGeneration: Int
        ) {
            let scale = max(1, displayScale)
            let width: CGFloat = 14
            let height: CGFloat = 16
            let physicalLineWidth = 1 / scale
            markerID = marker.id
            rootLayer.isHidden = false
            rootLayer.position = SegmentTimelineStaticFillRectPolicy
                .pixelAlignedRect(
                    CGRect(
                        x: screenX - width / 2,
                        y: bottomY - height,
                        width: width,
                        height: height
                    ),
                    displayScale: scale
                ).origin
            rootLayer.bounds = CGRect(x: 0, y: 0, width: width, height: height)

            guard self.configurationGeneration != configurationGeneration else {
                return
            }
            self.configurationGeneration = configurationGeneration
            let polePath = CGMutablePath()
            polePath.move(to: CGPoint(x: 4, y: 0))
            polePath.addLine(to: CGPoint(x: 4, y: height))
            poleLayer.path = polePath
            poleLayer.strokeColor = marker.color.cgColor
            poleLayer.lineWidth = physicalLineWidth
            poleLayer.contentsScale = scale

            // WCAG 1.4.1 (UXD015H cue 5): the pennant shape and memo dot carry
            // the marker kind without colour, inside the unchanged 14x16 box.
            contentKind = marker.contentKind
            let pennantRect = CGRect(x: 4, y: 2, width: 8, height: 7)
            pennantLayer.path = TimelineMarkerKindCuePolicy.pennantPath(
                for: marker.contentKind,
                in: pennantRect
            )
            pennantLayer.fillColor = marker.color.withAlphaComponent(0.9).cgColor
            pennantLayer.strokeColor = UIColor.black
                .withAlphaComponent(0.45).cgColor
            pennantLayer.lineWidth = physicalLineWidth
            pennantLayer.contentsScale = scale

            if let dotRect = TimelineMarkerKindCuePolicy.memoDotRect(
                for: marker.contentKind,
                belowPennant: pennantRect,
                diameter: 3
            ) {
                memoDotLayer.path = CGPath(ellipseIn: dotRect, transform: nil)
                memoDotLayer.fillColor = marker.color.withAlphaComponent(0.9).cgColor
                memoDotLayer.strokeColor = UIColor.black
                    .withAlphaComponent(0.45).cgColor
                memoDotLayer.lineWidth = physicalLineWidth
                memoDotLayer.contentsScale = scale
                memoDotLayer.isHidden = false
            } else {
                memoDotLayer.path = nil
                memoDotLayer.isHidden = true
            }
        }

        func hide() {
            rootLayer.isHidden = true
        }

        private static let disabledActions: [String: CAAction] = [
            "position": NSNull(),
            "bounds": NSNull(),
            "hidden": NSNull(),
            "path": NSNull(),
            "strokeColor": NSNull(),
            "fillColor": NSNull(),
            "lineWidth": NSNull()
        ]
    }

    private final class ClipNode {
        let rootLayer = CALayer()
        private let titleLayer = CATextLayer()
        private let leadingArrowLayer = CAShapeLayer()
        private let trailingArrowLayer = CAShapeLayer()
        private let deleteCircleLayer = CAShapeLayer()
        private let deleteXLayer = CAShapeLayer()
        private var clipID = ""
        private var documentVersion: UInt64?
        private var presentedClip: TimelineSnapshot.Clip?
        private var configurationGeneration = -1
        private var selectionConfigurationGeneration = -1
        private var isSelected = false
        private var deletesTrailingBoundary = false
        var visibilityGeneration = -1

        init(parentLayer: CALayer) {
            rootLayer.anchorPoint = .zero
            rootLayer.masksToBounds = false
            rootLayer.isHidden = true
            rootLayer.actions = Self.disabledActions
            parentLayer.addSublayer(rootLayer)

            titleLayer.anchorPoint = .zero
            titleLayer.alignmentMode = .left
            titleLayer.truncationMode = .end
            titleLayer.isWrapped = false
            titleLayer.actions = Self.disabledActions
            titleLayer.setAffineTransform(.identity)
            rootLayer.addSublayer(titleLayer)

            for arrowLayer in [leadingArrowLayer, trailingArrowLayer] {
                arrowLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
                arrowLayer.lineJoin = .round
                arrowLayer.lineCap = .round
                arrowLayer.actions = Self.disabledActions
                arrowLayer.setAffineTransform(.identity)
                rootLayer.addSublayer(arrowLayer)
            }

            deleteCircleLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            deleteCircleLayer.actions = Self.disabledActions
            deleteCircleLayer.setAffineTransform(.identity)
            rootLayer.addSublayer(deleteCircleLayer)
            deleteXLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            deleteXLayer.fillColor = nil
            deleteXLayer.lineCap = .round
            deleteXLayer.actions = Self.disabledActions
            deleteXLayer.setAffineTransform(.identity)
            rootLayer.addSublayer(deleteXLayer)
        }

        var fixedTextNodeCount: Int {
            rootLayer.isHidden || titleLayer.isHidden ? 0 : 1
        }

        var fixedArrowNodeCount: Int {
            guard !rootLayer.isHidden else { return 0 }
            return (leadingArrowLayer.isHidden ? 0 : 1)
                + (trailingArrowLayer.isHidden ? 0 : 1)
        }

        var fixedDeleteNodeCount: Int {
            rootLayer.isHidden || deleteCircleLayer.isHidden ? 0 : 1
        }

        #if DEBUG
        var visibleWidthForTesting: CGFloat {
            rootLayer.isHidden ? 0 : rootLayer.bounds.width
        }

        var fontSizeForTesting: CGFloat {
            titleLayer.fontSize
        }

        var fixedChromeUsesIdentityTransformsForTesting: Bool {
            titleLayer.affineTransform().isIdentity
                && leadingArrowLayer.affineTransform().isIdentity
                && trailingArrowLayer.affineTransform().isIdentity
                && deleteCircleLayer.affineTransform().isIdentity
                && deleteXLayer.affineTransform().isIdentity
        }

        var selectedClipIDForTesting: String? {
            isSelected ? clipID : nil
        }
        #endif

        var presentedClipID: String { clipID }

        func configureIfNeeded(
            clip: TimelineSnapshot.Clip,
            documentVersion: UInt64,
            config: TimelineClipSurfaceLayerConfig,
            configurationGeneration: Int
        ) {
            guard presentedClip != clip
                    || clipID != clip.id
                    || self.documentVersion != documentVersion
                    || self.configurationGeneration
                        != configurationGeneration else {
                return
            }
            clipID = clip.id
            presentedClip = clip
            self.documentVersion = documentVersion
            self.configurationGeneration = configurationGeneration
            deletesTrailingBoundary = clip.deletesTrailingBoundary
            applySelection(
                false,
                config: config,
                configurationGeneration: configurationGeneration
            )

            titleLayer.string = clip.title
            let baseFont = UIFont.systemFont(
                ofSize: config.fontSize,
                weight: .semibold
            )
            titleLayer.font = baseFont.fontDescriptor
                .withDesign(.rounded)
                .map {
                    UIFont(
                        descriptor: $0,
                        size: config.fontSize
                    )
                }
                ?? baseFont
            titleLayer.fontSize = config.fontSize
            titleLayer.foregroundColor = config.textColor.cgColor
            titleLayer.contentsScale = max(1, config.displayScale)

            leadingArrowLayer.path = Self.arrowPath(
                edge: .start,
                width: config.arrowWidth,
                height: config.arrowHeight
            )
            trailingArrowLayer.path = Self.arrowPath(
                edge: .end,
                width: config.arrowWidth,
                height: config.arrowHeight
            )
            for arrowLayer in [leadingArrowLayer, trailingArrowLayer] {
                arrowLayer.fillColor = config.arrowFillColor.cgColor
                arrowLayer.strokeColor = config.arrowStrokeColor.cgColor
                arrowLayer.lineWidth = 1
                arrowLayer.contentsScale = max(1, config.displayScale)
            }

            let deleteDiameter: CGFloat = 15
            deleteCircleLayer.bounds = CGRect(
                x: 0,
                y: 0,
                width: deleteDiameter,
                height: deleteDiameter
            )
            deleteCircleLayer.path = UIBezierPath(
                ovalIn: deleteCircleLayer.bounds
            ).cgPath
            deleteCircleLayer.fillColor = config.deleteFillColor.cgColor
            deleteCircleLayer.strokeColor =
                config.deleteStrokeColor.cgColor
            deleteCircleLayer.lineWidth = 1
            deleteCircleLayer.contentsScale = max(1, config.displayScale)

            let deleteXPath = UIBezierPath()
            deleteXPath.move(to: CGPoint(x: 5, y: 5))
            deleteXPath.addLine(to: CGPoint(x: 10, y: 10))
            deleteXPath.move(to: CGPoint(x: 10, y: 5))
            deleteXPath.addLine(to: CGPoint(x: 5, y: 10))
            deleteXLayer.bounds = CGRect(
                x: 0,
                y: 0,
                width: deleteDiameter,
                height: deleteDiameter
            )
            deleteXLayer.path = deleteXPath.cgPath
            deleteXLayer.strokeColor = UIColor.white.cgColor
            deleteXLayer.lineWidth = 1.8
            deleteXLayer.contentsScale = max(1, config.displayScale)
        }

        func apply(
            screenRect: CGRect,
            config: TimelineClipSurfaceLayerConfig,
            isSelected: Bool,
            showsTrimArrows: Bool,
            leadingArrowInset: CGFloat,
            trailingArrowInset: CGFloat,
            showsDeleteControl: Bool,
            configurationGeneration: Int
        ) {
            applySelection(
                isSelected,
                config: config,
                configurationGeneration: configurationGeneration
            )
            let rect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                screenRect,
                displayScale: max(1, config.displayScale)
            )
            rootLayer.isHidden = false
            rootLayer.position = rect.origin
            rootLayer.bounds = CGRect(origin: .zero, size: rect.size)

            let showsArrows =
                showsTrimArrows
                && isSelected
            leadingArrowLayer.isHidden = !showsArrows
            trailingArrowLayer.isHidden = !showsArrows
            if showsArrows {
                let arrowBounds = CGRect(
                    x: 0,
                    y: 0,
                    width: config.arrowWidth,
                    height: config.arrowHeight
                )
                leadingArrowLayer.bounds = arrowBounds
                trailingArrowLayer.bounds = arrowBounds
                let visualWidth = max(0, rect.width)
                let leadingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
                    edge: .leading,
                    boundaryX: 0,
                    touchTargetSize: SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth,
                    arrowVisibleWidth: config.arrowWidth,
                    visualWidth: visualWidth,
                    protectsSharedTransitionBoundary: leadingArrowInset > config.arrowInset
                )
                let trailingPlacement = NLEClipTrimEndcapPlacementPolicy.placement(
                    edge: .trailing,
                    boundaryX: rect.width,
                    touchTargetSize: SubtitleBoundaryArrowHandleLayoutPolicy.touchTargetWidth,
                    arrowVisibleWidth: config.arrowWidth,
                    visualWidth: visualWidth,
                    protectsSharedTransitionBoundary: trailingArrowInset > config.arrowInset
                )
                leadingArrowLayer.path = Self.arrowPath(
                    edge: leadingPlacement.arrowPlacement == .interior ? .start : .end,
                    width: config.arrowWidth,
                    height: config.arrowHeight
                )
                trailingArrowLayer.path = Self.arrowPath(
                    edge: trailingPlacement.arrowPlacement == .interior ? .end : .start,
                    width: config.arrowWidth,
                    height: config.arrowHeight
                )
                leadingArrowLayer.position = CGPoint(
                    x: leadingPlacement.touchTargetCenterX
                        + leadingPlacement.arrowVisualOffsetX,
                    y: rect.height / 2
                )
                trailingArrowLayer.position = CGPoint(
                    x: trailingPlacement.touchTargetCenterX
                        + trailingPlacement.arrowVisualOffsetX,
                    y: rect.height / 2
                )
            }

            let titleInset: CGFloat = 5
            titleLayer.isHidden = rect.width < 2
            titleLayer.position = CGPoint(x: titleInset, y: 3)
            titleLayer.bounds = CGRect(
                x: 0,
                y: 0,
                width: max(0, rect.width - titleInset * 2),
                height: max(12, ceil(config.fontSize * 1.35))
            )

            let showsDelete =
                showsDeleteControl
                && deletesTrailingBoundary
                && rect.maxX >= -8
            deleteCircleLayer.isHidden = !showsDelete
            deleteXLayer.isHidden = !showsDelete
            if showsDelete {
                let position = CGPoint(x: rect.width, y: 8)
                deleteCircleLayer.position = position
                deleteXLayer.position = position
            }
            // IMPORTANT!! Only the root bounds encode clip duration. Every
            // glyph, arrow and delete mark remains an identity-transform child
            // at a fixed screen-space size.
        }

        private func applySelection(
            _ selected: Bool,
            config: TimelineClipSurfaceLayerConfig,
            configurationGeneration: Int
        ) {
            guard selected != isSelected
                    || selectionConfigurationGeneration
                        != configurationGeneration else {
                return
            }
            isSelected = selected
            selectionConfigurationGeneration = configurationGeneration
            rootLayer.backgroundColor = (
                selected
                    ? config.selectedFillColor
                    : config.regularFillColor
            ).cgColor
            rootLayer.borderColor = (
                selected
                    ? config.selectedStrokeColor
                    : config.regularStrokeColor
            ).cgColor
            rootLayer.borderWidth = selected ? 1.5 : 1
        }

        func hide() {
            rootLayer.isHidden = true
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
            "foregroundColor": NSNull()
        ]

        private static func arrowPath(
            edge: SubtitleBoundaryEdge,
            width: CGFloat,
            height: CGFloat
        ) -> CGPath {
            let rect = CGRect(
                x: 0,
                y: 0,
                width: max(1, width),
                height: max(1, height)
            )
            let centerY = rect.midY
            let headX = edge == .start ? rect.minX : rect.maxX
            let neckX = edge == .start
                ? rect.minX
                    + rect.width
                    * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
                : rect.maxX
                    - rect.width
                    * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
            let tailX = edge == .start ? rect.maxX : rect.minX
            let shaftHalfHeight =
                rect.height
                * SubtitleBoundaryArrowMetrics.shaftHalfHeightRatio
            let points = [
                CGPoint(x: headX, y: centerY),
                CGPoint(x: neckX, y: rect.minY),
                CGPoint(x: neckX, y: centerY - shaftHalfHeight),
                CGPoint(x: tailX, y: centerY - shaftHalfHeight),
                CGPoint(x: tailX, y: centerY + shaftHalfHeight),
                CGPoint(x: neckX, y: centerY + shaftHalfHeight),
                CGPoint(x: neckX, y: rect.maxY)
            ]
            // Owner batch 2026-08-04 #5: soften every angular corner with the
            // same 1.2 pt radius `SubtitleBoundaryArrowShape` already uses, so
            // the retained CAShapeLayer arrows and the SwiftUI fallback stay
            // pixel-identical.
            let cornerRadius: CGFloat = 1.2
            let path = CGMutablePath()
            path.move(
                to: CGPoint(
                    x: (points[points.count - 1].x + points[0].x) / 2,
                    y: (points[points.count - 1].y + points[0].y) / 2
                )
            )
            for index in 0..<points.count {
                path.addArc(
                    tangent1End: points[index],
                    tangent2End: points[(index + 1) % points.count],
                    radius: cornerRadius
                )
            }
            path.closeSubpath()
            return path
        }
    }

    /// Low-zoom clip base: one immutable compound path replaces hundreds of
    /// per-clip layer trees. The path rebuilds only when document geometry or
    /// zoom changes; a touchpad sample updates its position and the one active
    /// clip node only.
    private final class ClipOverviewNode {
        private struct Key: Equatable {
            let documentVersion: UInt64
            let totalFrames: Int
            let pathContentWidth: CGFloat
            let height: CGFloat
            let configurationGeneration: Int
            let suppressedClipID: String?
        }

        let rootLayer = CAShapeLayer()
        private var key: Key?
        private(set) var representedClipCount = 0
        private(set) var rebuildCount = 0

        init(parentLayer: CALayer) {
            rootLayer.anchorPoint = .zero
            rootLayer.isHidden = true
            rootLayer.zPosition = -2
            rootLayer.lineJoin = .miter
            rootLayer.actions = [
                "position": NSNull(),
                "bounds": NSNull(),
                "hidden": NSNull(),
                "path": NSNull(),
                "fillColor": NSNull(),
                "strokeColor": NSNull(),
                "lineWidth": NSNull(),
                "transform": NSNull()
            ]
            parentLayer.addSublayer(rootLayer)
        }

        func apply(
            clips: [TimelineSnapshot.Clip],
            documentVersion: UInt64,
            totalFrames: Int,
            pathContentWidth: CGFloat,
            contentWidth: CGFloat,
            contentOffsetX: CGFloat,
            config: TimelineClipSurfaceLayerConfig,
            configurationGeneration: Int,
            suppressedClipID: String?
        ) {
            let resolvedTotalFrames = max(1, totalFrames)
            let resolvedPathContentWidth = max(1, pathContentWidth)
            let resolvedContentWidth = max(1, contentWidth)
            let resolvedHeight = max(1, config.height)
            let nextKey = Key(
                documentVersion: documentVersion,
                totalFrames: resolvedTotalFrames,
                pathContentWidth: resolvedPathContentWidth,
                height: resolvedHeight,
                configurationGeneration: configurationGeneration,
                suppressedClipID: suppressedClipID
            )
            if key != nextKey {
                key = nextKey
                representedClipCount = clips.reduce(into: 0) { count, clip in
                    if clip.id != suppressedClipID {
                        count += 1
                    }
                }
                rebuildCount &+= 1
                let transform = TimelineFrameXTransform(
                    contentWidth: resolvedPathContentWidth,
                    totalFrames: resolvedTotalFrames
                )
                let minimumWidth = 1 / max(1, config.displayScale)
                let path = CGMutablePath()
                for clip in clips where clip.id != suppressedClipID {
                    let lower = min(clip.startFrame, clip.endFrame)
                    let upper = max(clip.startFrame, clip.endFrame)
                    let minX = transform.contentX(forFrame: lower)
                    let maxX = transform.contentX(forFrame: upper)
                    path.addRect(
                        CGRect(
                            x: minX,
                            y: 0,
                            width: max(minimumWidth, maxX - minX),
                            height: resolvedHeight
                        )
                    )
                }
                rootLayer.path = path
                rootLayer.fillColor = config.regularFillColor.cgColor
                rootLayer.strokeColor = config.regularStrokeColor.cgColor
                rootLayer.lineWidth = minimumWidth
                rootLayer.contentsScale = max(1, config.displayScale)
                rootLayer.bounds = CGRect(
                    x: 0,
                    y: 0,
                    width: resolvedPathContentWidth,
                    height: resolvedHeight
                )
            }
            let presentationScaleX = resolvedContentWidth
                / resolvedPathContentWidth
            rootLayer.setAffineTransform(
                CGAffineTransform(scaleX: presentationScaleX, y: 1)
            )
            rootLayer.position = CGPoint(
                x: contentOffsetX,
                y: config.topY
            )
            rootLayer.isHidden = false
        }

        func hide() {
            rootLayer.isHidden = true
        }
    }

    private var config: TimelineClipSurfaceLayerConfig?
    private var configurationGeneration = 0
    private var lastSnapshot: TimelineSnapshot?
    private var lastFrameInput: TimelineFrameInput?
    private weak var presentationCoordinator: SubtitleTimelineCommittedPresentationCoordinator?
    private var clipEditFrameMap: TimelineClipEditFrameMap?
    private var clipEditCommittedSnapshot: TimelineSnapshot?
    private var clipEditGeneration: UInt64 = 0
    private var committedRevision: Int = -1
    private var visibilityOrderedClips: [TimelineSnapshot.Clip] = []
    private var clipVisibilityIndex = TimelineIntervalIndex<Int>.empty
    private var nodesByClipID: [String: ClipNode] = [:]
    private var reusableNodes: [ClipNode] = []
    private var visibleNodes: [ClipNode] = []
    private var nextVisibleNodes: [ClipNode] = []
    private lazy var overviewNode = ClipOverviewNode(parentLayer: layer)
    /// Already sorted on config adoption. Per-frame work performs one binary
    /// window lookup plus O(visible markers), never scans the full marker list.
    private var visibilityOrderedMidlineMarkers:
        [TimelineClipSurfaceMidlineMarker] = []
    private var midlineMarkersByID:
        [String: TimelineClipSurfaceMidlineMarker] = [:]
    private var activeMarkerPreview: (
        markerID: String,
        frame: Int,
        persistedFrameAtStart: Int,
        awaitsCommittedConfig: Bool
    )?
    private var markerNodesByID: [String: MidlineMarkerNode] = [:]
    private var reusableMarkerNodes: [MidlineMarkerNode] = []
    private var visibleMarkerNodes: [MidlineMarkerNode] = []
    private var nextVisibleMarkerNodes: [MidlineMarkerNode] = []
    /// Midline markers are document data, so their identity set can churn
    /// across project switches.  Keep a small retained pool for the next
    /// config but detach the rest; otherwise removed marker layers accumulate
    /// forever beneath the clip surface.
    private static let maximumReusableClipNodeCount = 64
    private static let maximumReusableMarkerNodeCount = 64
    private var visibilityGeneration = 0
    private var isPinchActive = false
    private var activeBaseContentWidth: CGFloat?
    private var activeScaleX: CGFloat = 1
    private var activeProjectFrame = -1
    /// The content width the SwiftUI clip page was last materialized at.
    ///
    /// IMPORTANT!! This is the exact counterpart of
    /// `TimelineRetainedContentHostingController.contentWidth`. The retained
    /// pages lay their content out at the width the SwiftUI update pass handed
    /// them and translate it by the clock's published offset; this surface used
    /// `frameInput.contentWidth`, whose source ALTERNATES — a render-clock tick
    /// carries the clock's width, and `updateUIView` carries the SwiftUI pass's.
    /// Two writers on one lane's frame-to-X transform is exactly the shape of a
    /// clip lane that sits apart from the ruler it is supposed to share a
    /// transform with. Fail-closed: unset/non-finite falls back to
    /// `frameInput.contentWidth`, the previous behavior.
    private var materializedContentWidth: CGFloat = .nan
    /// The horizontal projection this surface actually applied on its last
    /// render. Recorded into the lane ledger so a divergence from the retained
    /// pages is a field FACT, not an inference: build 666's owner sessions
    /// never once listed this surface in `lane_roles`/`mounted_lane_roles`, so
    /// contract 1 structurally could not see the lane that draws clip boxes.
    private var appliedContentOffsetX: CGFloat = .nan
    nonisolated static let laneRole = "clip_segment_vector_geometry"
    private let budgetAccumulator =
        TimelineVectorSurfaceBudgetAccumulator(
            surfaceRole: TimelineClipSurfaceHostUIView.laneRole
        )
    private(set) var visibleNodeCount = 0
    private(set) var fixedTextNodeCount = 0
    private(set) var fixedArrowNodeCount = 0
    private(set) var fixedDeleteNodeCount = 0
    var onDismantle: (() -> Void)?

    #if DEBUG
    var firstVisibleNodeWidthForTesting: CGFloat {
        visibleNodes.first?.visibleWidthForTesting ?? 0
    }

    var firstVisibleNodeFontSizeForTesting: CGFloat {
        visibleNodes.first?.fontSizeForTesting ?? 0
    }

    var visibleChromeUsesIdentityTransformsForTesting: Bool {
        visibleNodes.allSatisfy {
            $0.fixedChromeUsesIdentityTransformsForTesting
        }
    }

    var selectedVisibleClipIDForTesting: String? {
        visibleNodes.compactMap(\.selectedClipIDForTesting).first
    }

    func visibleWidthForTesting(clipID: String) -> CGFloat? {
        nodesByClipID[clipID]?.visibleWidthForTesting
    }

    var residentNodeCountForTesting: Int {
        nodesByClipID.count + reusableNodes.count
    }

    var activeNodeCountForTesting: Int {
        nodesByClipID.count
    }

    var usesOverviewLODForTesting: Bool {
        !overviewNode.rootLayer.isHidden
    }

    var overviewRepresentedClipCountForTesting: Int {
        overviewNode.representedClipCount
    }

    var overviewRebuildCountForTesting: Int {
        overviewNode.rebuildCount
    }

    var materializedContentWidthForTesting: CGFloat {
        materializedContentWidth
    }

    var activeBaseContentWidthForTesting: CGFloat? {
        activeBaseContentWidth
    }

    var visibleMidlineMarkerIDsForTesting: Set<String> {
        Set(visibleMarkerNodes.compactMap(\.presentedMarkerIDForTesting))
    }

    var trackedMidlineMarkerNodeCountForTesting: Int {
        markerNodesByID.count
    }

    var reusableMidlineMarkerNodeCountForTesting: Int {
        reusableMarkerNodes.count
    }

    func midlineMarkerCenterForTesting(id: String) -> CGPoint? {
        markerNodesByID[id]?.centerForTesting
    }

    func midlineMarkerBottomAnchorForTesting(id: String) -> CGPoint? {
        markerNodesByID[id]?.bottomAnchorForTesting
    }

    func midlineMarkerKindCueForTesting(id: String) -> (
        kind: TimelineMarkerContentKind,
        pennantPath: CGPath?,
        showsMemoDot: Bool,
        rootBounds: CGRect
    )? {
        markerNodesByID[id]?.kindCueForTesting
    }

    var midlineMarkersDrawBehindClipChromeForTesting: Bool {
        guard !visibleMarkerNodes.isEmpty else { return true }
        let sublayers = layer.sublayers ?? []
        let firstClipIndex = sublayers.firstIndex { candidate in
            visibleNodes.contains { $0.rootLayer === candidate }
        }
        guard let firstClipIndex else { return true }
        return visibleMarkerNodes.allSatisfy { marker in
            guard let markerIndex = sublayers.firstIndex(
                where: { $0 === marker.rootLayer }
            ) else {
                return false
            }
            return markerIndex < firstClipIndex
        }
    }

    var activeMarkerPreviewForTesting: (markerID: String, frame: Int)? {
        activeMarkerPreview.map { ($0.markerID, $0.frame) }
    }
    #endif

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = true
        layer.masksToBounds = true
        layer.actions = [
            "position": NSNull(),
            "bounds": NSNull(),
            "hidden": NSNull(),
            "transform": NSNull()
        ]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func configure(_ config: TimelineClipSurfaceLayerConfig) {
        guard config != self.config else { return }
        self.config = config
        configurationGeneration &+= 1
        visibilityOrderedMidlineMarkers = config.midlineMarkers.sorted {
            if $0.frame != $1.frame { return $0.frame < $1.frame }
            return $0.id < $1.id
        }
        midlineMarkersByID = Dictionary(
            uniqueKeysWithValues: visibilityOrderedMidlineMarkers.map {
                ($0.id, $0)
            }
        )
        if let preview = activeMarkerPreview {
            if let committed = midlineMarkersByID[preview.markerID] {
                if preview.awaitsCommittedConfig,
                   committed.frame != preview.persistedFrameAtStart {
                    activeMarkerPreview = nil
                }
            } else {
                activeMarkerPreview = nil
            }
        }
        recycleRemovedMarkerNodes(
            keeping: Set(visibilityOrderedMidlineMarkers.map(\.id))
        )
        visibleMarkerNodes.reserveCapacity(visibilityOrderedMidlineMarkers.count)
        nextVisibleMarkerNodes.reserveCapacity(
            visibilityOrderedMidlineMarkers.count
        )
        renderCurrentGeometryIfNeeded()
    }

    /// Applies the ruler's already-snapped project frame directly to retained
    /// marker geometry. `.committed` latches that frame until the matching
    /// document config arrives, preventing a one-frame jump back to the old X.
    func applyMarkerPreview(_ update: TimelineMarkerPreviewUpdate) {
        let markerID = update.markerID
        switch update {
        case let .changed(markerID, frame):
            guard let persistedMarker = midlineMarkersByID[markerID] else {
                return
            }
            let persistedFrameAtStart =
                activeMarkerPreview?.markerID == markerID
                    ? activeMarkerPreview?.persistedFrameAtStart
                        ?? persistedMarker.frame
                    : persistedMarker.frame
            activeMarkerPreview = (
                markerID: markerID,
                frame: frame,
                persistedFrameAtStart: persistedFrameAtStart,
                awaitsCommittedConfig: false
            )
        case let .committed(markerID, frame):
            guard let persistedMarker = midlineMarkersByID[markerID] else {
                return
            }
            if midlineMarkersByID[markerID]?.frame == frame {
                activeMarkerPreview = nil
            } else {
                activeMarkerPreview = (
                    markerID: markerID,
                    frame: frame,
                    persistedFrameAtStart:
                        activeMarkerPreview?.markerID == markerID
                            ? activeMarkerPreview?.persistedFrameAtStart
                                ?? persistedMarker.frame
                            : persistedMarker.frame,
                    awaitsCommittedConfig: true
                )
            }
        case let .cancelled(markerID):
            guard activeMarkerPreview?.markerID == markerID else { return }
            activeMarkerPreview = nil
        }
        renderMarkerPreviewGeometry(markerID: markerID)
    }

    func seed(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput
    ) {
        if let map = clipEditFrameMap {
            // Clock/SwiftUI may still carry the entry snapshot while the
            // synchronous session map owns geometry. Only commit/cancel can
            // hand that ownership back.
            if clipEditCommittedSnapshot != nil, matchesClipEditDestination(snapshot, map: map) {
                clipEditFrameMap = nil
                clipEditCommittedSnapshot = nil
                lastSnapshot = nil
            } else {
                lastFrameInput = frameInput
                return
            }
        }
        if lastSnapshot?.documentVersion != snapshot.documentVersion {
            let nextVisibilityOrderedClips =
                TimelineClipVectorSurfacePlan.orderedForVisibility(
                    snapshot.clips
                )
            reconcileNodesForDocumentChange(
                nextClips: nextVisibilityOrderedClips
            )
            visibilityOrderedClips = nextVisibilityOrderedClips
            clipVisibilityIndex = TimelineIntervalIndex(
                nextVisibilityOrderedClips.enumerated().map { index, clip in
                    (
                        id: index,
                        start: clip.startFrame,
                        end: clip.endFrame
                    )
                }
            )
        }
        lastSnapshot = snapshot
        lastFrameInput = frameInput
        // Clip nodes mirror subtitle nodes: materialize only the binary-search
        // visibility window. Off-screen clips stay as exact frame data and do
        // not allocate a CALayer tree during project open or a root refresh.
    }

    func bind(_ coordinator: SubtitleTimelineCommittedPresentationCoordinator?,
              snapshot: TimelineSnapshot? = nil, frameInput: TimelineFrameInput? = nil) {
        let changed = presentationCoordinator !== coordinator
        let nextSnapshot = snapshot ?? lastSnapshot
        let nextInput = frameInput ?? lastFrameInput
        if changed {
            presentationCoordinator?.unregister(self)
            presentationCoordinator = coordinator
            clipEditFrameMap = nil
            clipEditCommittedSnapshot = nil
            clipEditGeneration = 0
            committedRevision = -1
            lastSnapshot = nil
            configurationGeneration &+= 1
        }
        if let nextSnapshot, let nextInput {
            applyFrame(snapshot: nextSnapshot, frameInput: nextInput)
        }
        if changed { coordinator?.register(self) }
    }

    func applyCommittedSubtitlePresentation(_ packet: SubtitleTimelineCommittedPresentationPacket)
        -> SubtitleTimelineCommittedPresentationReceipt {
        let started = ProcessInfo.processInfo.systemUptime
        guard packet.revision >= committedRevision else {
            return .init(applied: false, revision: packet.revision,
                         elapsedMilliseconds: 0, visibleNodeCount: visibleNodeCount)
        }
        committedRevision = packet.revision
        if let map = clipEditFrameMap {
            // A subtitle-only commit is not proof that the final clip order
            // has caught up. Keep the preview until every mapped span agrees.
            if matchesClipEditDestination(packet.snapshot, map: map) {
                clipEditCommittedSnapshot = packet.snapshot
            }
        }
        return .init(applied: true, revision: packet.revision,
                     elapsedMilliseconds: (ProcessInfo.processInfo.systemUptime - started) * 1_000,
                     visibleNodeCount: visibleNodeCount)
    }

    private func matchesClipEditDestination(_ snapshot: TimelineSnapshot,
                                            map: TimelineClipEditFrameMap) -> Bool {
        let clips = Dictionary(snapshot.clips.map { ($0.id, $0) },
                               uniquingKeysWith: { first, _ in first })
        return snapshot.totalFrames == map.totalFrames
            && snapshot.clips.count == map.spans.count && map.spans.allSatisfy { span in
            clips[span.clipID]?.startFrame == span.destination.lowerBound
                && clips[span.clipID]?.endFrame == span.destination.upperBound
        }
    }

    func applyLiveSubtitlePresentation(_ packet: SubtitleTimelineLivePresentationPacket)
        -> SubtitleTimelineLivePresentationReceipt {
        let started = ProcessInfo.processInfo.systemUptime
        func receipt(_ applied: Bool) -> SubtitleTimelineLivePresentationReceipt {
            .init(applied: applied, generation: packet.generation,
                  elapsedMilliseconds: (ProcessInfo.processInfo.systemUptime - started) * 1_000,
                  visibleNodeCount: visibleNodeCount)
        }
        guard packet.generation >= clipEditGeneration else { return receipt(false) }
        if packet.phase == .cancelled {
            if clipEditFrameMap != nil,
               let snapshot = clipEditCommittedSnapshot ?? lastSnapshot, let input = lastFrameInput {
                clipEditFrameMap = nil
                clipEditCommittedSnapshot = nil
                lastSnapshot = nil
                configurationGeneration &+= 1
                applyFrame(snapshot: snapshot, frameInput: input)
            }
        } else if let map = packet.clipEditFrameMap, map != clipEditFrameMap {
            guard let snapshot = lastSnapshot,
                  map.sourceTotalFrames == snapshot.totalFrames else { return receipt(false) }
            let sourceByID = Dictionary(snapshot.clips.map { ($0.id, $0) },
                                        uniquingKeysWith: { first, _ in first })
            guard map.spans.allSatisfy({ span in
                sourceByID[span.clipID]?.startFrame == span.source.lowerBound
                    && sourceByID[span.clipID]?.endFrame == span.source.upperBound
            }) else { return receipt(false) }
            let spansByID = Dictionary(uniqueKeysWithValues: map.spans.map { ($0.clipID, $0) })
            let clips = snapshot.clips.compactMap { clip -> TimelineSnapshot.Clip? in
                guard let span = spansByID[clip.id] else { return nil }
                return TimelineSnapshot.Clip(id: clip.id,
                    startFrame: span.destination.lowerBound, endFrame: span.destination.upperBound,
                    title: clip.title, isSelected: clip.isSelected,
                    deletesTrailingBoundary: clip.deletesTrailingBoundary)
            }
            visibilityOrderedClips = TimelineClipVectorSurfacePlan.orderedForVisibility(clips)
            clipVisibilityIndex = TimelineIntervalIndex(visibilityOrderedClips.enumerated().map {
                (id: $0.offset, start: $0.element.startFrame, end: $0.element.endFrame)
            })
            clipEditFrameMap = map
            clipEditCommittedSnapshot = nil
            configurationGeneration &+= 1
            renderCurrentGeometryIfNeeded()
        }
        clipEditGeneration = packet.generation
        return receipt(true)
    }

    func applyRenderClockFrame(snapshot: TimelineSnapshot, frameInput: TimelineFrameInput) {
        // Scheduled clock snapshots may predate a synchronous clip commit.
        // The mounted scene owns clip geometry; the clock owns only its frame.
        applyFrame(snapshot: lastSnapshot ?? snapshot, frameInput: frameInput)
    }

    func applyFrame(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput
    ) {
        seed(snapshot: snapshot, frameInput: frameInput)
        if isPinchActive, frameInput.isPlaying {
            TimelinePinchSurfaceCoordinator.shared
                .applyPlaybackProjectFrame(frameInput.playheadFrame)
            return
        }
        if !isPinchActive {
            renderCurrentGeometryIfNeeded()
        }
    }

    /// Publishes THIS surface's presented (frame, translation) pair into the
    /// same ledger the retained pages record into.
    ///
    /// IMPORTANT!! Recorded from the render-clock consumer only, and only
    /// outside pinch — exactly the arm
    /// `TimelineRetainedContentHostingController.applyLive` records on, so the
    /// two are comparable. `appliedContentOffsetX` is the translation this
    /// surface PUT ON SCREEN, never the input it was handed: recording the
    /// input would make this lane tautologically equal to `waveform_panel` and
    /// prove nothing.
    func recordLaneFrameSample(
        frameInput: TimelineFrameInput,
        clockInstanceID: UInt64,
        presentationGeneration: UInt64
    ) {
        guard !isPinchActive,
              !TimelinePinchSurfaceCoordinator.shared
                .isPinchPresentationActive,
              appliedContentOffsetX.isFinite else {
            return
        }
        TimelineRetainedLaneFrameSyncLedger.shared.record(
            role: Self.laneRole,
            projectFrame: frameInput.playheadFrame,
            contentOffsetX: appliedContentOffsetX,
            isPlaying: frameInput.isPlaying,
            clockInstanceID: clockInstanceID,
            presentationGeneration: presentationGeneration
        )
    }

    var timelinePinchGeometrySurfaceRole: String {
        Self.laneRole
    }

    var timelinePinchVisibleNodeCount: Int {
        visibleNodeCount
    }

    var timelinePinchFixedTextNodeCount: Int {
        fixedTextNodeCount
    }

    var timelinePinchFixedArrowNodeCount: Int {
        fixedArrowNodeCount
    }

    var timelinePinchFixedDeleteNodeCount: Int {
        fixedDeleteNodeCount
    }

    var timelinePinchGeometryProjectFrame: Int {
        activeProjectFrame
    }

    var timelinePinchGeometryScaleX: CGFloat {
        activeScaleX
    }

    func beginTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        if !isPinchActive {
            activeBaseContentWidth = resolvedBaseContentWidth
                ?? lastFrameInput?.contentWidth
        }
        isPinchActive = true
        applyTimelinePinchGeometry(
            scaleX: scaleX,
            projectFrame: projectFrame
        )
    }

    func applyTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        activeScaleX =
            TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        activeProjectFrame = max(0, projectFrame)
        renderCurrentGeometryIfNeeded()
    }

    func finishTimelinePinchGeometry(
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        applyTimelinePinchGeometry(
            scaleX: scaleX,
            projectFrame: projectFrame
        )
    }

    func resetTimelinePinchGeometry() {
        isPinchActive = false
        activeScaleX = 1
        activeProjectFrame = -1
        activeBaseContentWidth = nil
        // IMPORTANT!! Release keeps the already-presented clip base on screen.
        // The settled packet updates the same nodes; no blank/materialization
        // frame is allowed between gestures.
        renderCurrentGeometryIfNeeded()
    }

    /// The width this surface must lay its clip edges out on, so a clip
    /// boundary lands on the same content X as the ruler tick for that frame.
    private var resolvedBaseContentWidth: CGFloat? {
        guard materializedContentWidth.isFinite,
              materializedContentWidth > 0 else {
            return nil
        }
        return materializedContentWidth
    }

    func configureMaterializedGeometry(contentWidth: CGFloat) {
        guard contentWidth.isFinite, contentWidth > 0 else { return }
        guard !materializedContentWidth.isFinite
                || abs(contentWidth - materializedContentWidth) > 0.000_1
        else {
            return
        }
        materializedContentWidth = contentWidth
    }

    private func renderCurrentGeometryIfNeeded() {
        guard let lastSnapshot,
              let lastFrameInput else {
            return
        }
        render(
            snapshot: lastSnapshot,
            frameInput: lastFrameInput,
            scaleX: isPinchActive ? activeScaleX : 1,
            projectFrame: isPinchActive && activeProjectFrame >= 0
                ? activeProjectFrame
                : lastFrameInput.playheadFrame
        )
    }

    /// Marker-only input hot path. A ruler drag must not walk/repaint every
    /// visible clip just to move one passive CALayer; the shared projection is
    /// scalar O(1), with no document, undo, save or SwiftUI publication.
    private func renderMarkerPreviewGeometry(markerID: String) {
        guard let config,
              let snapshot = lastSnapshot,
              let frameInput = lastFrameInput,
              snapshot.totalFrames > 0,
              let marker = midlineMarkersByID[markerID] else {
            return
        }
        let baseContentWidth = activeBaseContentWidth
            ?? resolvedBaseContentWidth
            ?? frameInput.contentWidth
        let scaleX = isPinchActive ? activeScaleX : 1
        let contentWidth = max(
            frameInput.viewportWidth,
            baseContentWidth
                * TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        )
        let projectFrame = isPinchActive && activeProjectFrame >= 0
            ? activeProjectFrame
            : frameInput.playheadFrame
        let totalFrames = clipEditFrameMap?.totalFrames ?? snapshot.totalFrames
        let projection = TimelineSegmentVectorSurfacePlan.projection(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: frameInput.viewportWidth,
            projectFrame: projectFrame,
            topY: config.topY,
            height: config.height,
            sharedContentOffsetX: isPinchActive
                ? nil
                : frameInput.contentOffsetX
        )
        let effectiveFrame = activeMarkerPreview?.markerID == markerID
            ? activeMarkerPreview?.frame ?? marker.frame
            : marker.frame
        let markerFrame = FrameClockSync.clampedFrame(
            effectiveFrame,
            totalFrames: totalFrames
        )
        let existingNode = markerNodesByID[markerID]

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if projection.visibleFrameRange.contains(markerFrame) {
            let node = existingNode ?? markerNode(for: markerID)
            node.apply(
                marker: marker,
                screenX: projection.contentOffsetX
                    + projection.transform.contentX(forFrame: markerFrame),
                bottomY: config.topY + config.height,
                displayScale: config.displayScale,
                configurationGeneration: configurationGeneration
            )
            node.visibilityGeneration = visibilityGeneration
            if !visibleMarkerNodes.contains(where: { $0 === node }) {
                visibleMarkerNodes.append(node)
            }
        } else if let existingNode {
            existingNode.hide()
            visibleMarkerNodes.removeAll { $0 === existingNode }
            nextVisibleMarkerNodes.removeAll { $0 === existingNode }
        }
        CATransaction.commit()
    }

    private func render(
        snapshot: TimelineSnapshot,
        frameInput: TimelineFrameInput,
        scaleX: CGFloat,
        projectFrame: Int
    ) {
        let beginUptime = CACurrentMediaTime()
        let totalFrames = clipEditFrameMap?.totalFrames ?? snapshot.totalFrames
        guard let config,
              totalFrames > 0,
              (!snapshot.clips.isEmpty
                || !visibilityOrderedMidlineMarkers.isEmpty) else {
            hideAllNodes()
            return
        }
        let baseContentWidth = activeBaseContentWidth
            ?? resolvedBaseContentWidth
            ?? frameInput.contentWidth
        let contentWidth = max(
            frameInput.viewportWidth,
            baseContentWidth
                * TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        )
        // IMPORTANT!! Owner contract 1 + "Ruler, waveform, clip and subtitle
        // lanes share one frame-to-X transform": outside pinch this surface
        // consumes the SAME published projection the retained ruler/waveform,
        // clip-chrome and subtitle pages translate by, instead of recomputing
        // one from the nearest-quantized `projectFrame`. Pinch keeps the
        // frame-derived offset because the published value belongs to the
        // unscaled base width, and the coordinator owns the scaled anchor.
        let sharedContentOffsetX: CGFloat? = isPinchActive
            ? nil
            : frameInput.contentOffsetX
        let projection = TimelineSegmentVectorSurfacePlan.projection(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: frameInput.viewportWidth,
            projectFrame: projectFrame,
            topY: config.topY,
            height: config.height,
            sharedContentOffsetX: sharedContentOffsetX
        )
        appliedContentOffsetX = projection.contentOffsetX
        visibilityGeneration &+= 1
        nextVisibleNodes.removeAll(keepingCapacity: true)
        nextVisibleMarkerNodes.removeAll(keepingCapacity: true)
        var visibleTextCount = 0
        var visibleArrowCount = 0
        var visibleDeleteCount = 0
        let ownsTransaction = !TimelinePinchSurfaceCoordinator.shared
            .isApplyingCoordinatedLayerTransaction
        if ownsTransaction {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        var didPresentActivePreview = false
        func presentMarker(_ marker: TimelineClipSurfaceMidlineMarker) {
            if activeMarkerPreview?.markerID == marker.id {
                guard !didPresentActivePreview else { return }
                didPresentActivePreview = true
            }
            let effectiveFrame = activeMarkerPreview?.markerID == marker.id
                ? activeMarkerPreview?.frame ?? marker.frame
                : marker.frame
            let markerFrame = FrameClockSync.clampedFrame(
                effectiveFrame,
                totalFrames: totalFrames
            )
            let screenX = projection.contentOffsetX
                + projection.transform.contentX(forFrame: markerFrame)
            let node = markerNode(for: marker.id)
            node.apply(
                marker: marker,
                screenX: screenX,
                bottomY: config.topY + config.height,
                displayScale: config.displayScale,
                configurationGeneration: configurationGeneration
            )
            node.visibilityGeneration = visibilityGeneration
            nextVisibleMarkerNodes.append(node)
        }
        if let markerRange = visibleMidlineMarkerIndexRange(
            frameRange: projection.visibleFrameRange
        ) {
            for index in markerRange {
                presentMarker(visibilityOrderedMidlineMarkers[index])
            }
        }
        // A preview can move a persisted off-screen marker into the visible
        // range. The persisted-frame binary window above cannot discover that
        // one exceptional marker, so append it explicitly without scanning.
        if !didPresentActivePreview,
           let preview = activeMarkerPreview,
           projection.visibleFrameRange.contains(
                FrameClockSync.clampedFrame(
                    preview.frame,
                    totalFrames: totalFrames
                )
           ),
           let marker = midlineMarkersByID[preview.markerID] {
            presentMarker(marker)
        }
        let candidateRange = clipVisibilityIndex.candidateIndexRange(
            overlapping: projection.visibleFrameRange
        )
        func presentClip(at clipIndex: Int) {
            guard visibilityOrderedClips.indices.contains(clipIndex) else {
                return
            }
            let clip = visibilityOrderedClips[clipIndex]
            if clip.id == config.suppressedClipID {
                nodesByClipID[clip.id]?.hide()
                return
            }
            let geometry = projection.geometry(
                startFrame: clip.startFrame,
                endFrame: clip.endFrame
            )
            guard geometry.isVisible else { return }
            let node = node(for: clip.id)
            node.configureIfNeeded(
                clip: clip,
                documentVersion: snapshot.documentVersion,
                config: config,
                configurationGeneration: configurationGeneration
            )
            node.apply(
                screenRect: geometry.screenRect,
                config: config,
                // IMPORTANT!! The clip containing the one shared project
                // frame owns the fill and arrows on this same callback.
                // Snapshot selection may intentionally be deferred for
                // persistence, but visual truth may never wait for release.
                isSelected:
                    TimelineVectorSurfaceHighlightPolicy.contains(
                        projectFrame: projectFrame,
                        startFrame: clip.startFrame,
                        endFrame: clip.endFrame,
                        totalFrames: totalFrames
                    ),
                showsTrimArrows:
                    NLEClipTrimHandlesVisualPolicy.isEnabled
                    && !frameInput.isPlaying
                    && !config.hidesTrimArrowsDuringPreview,
                leadingArrowInset:
                    config.protectedLeadingClipIDs.contains(clip.id)
                        ? NLEClipTransitionBoundaryHitTestingPolicy.visualSize / 2
                            + NLEClipTransitionBoundaryHitTestingPolicy.trimArrowClearance
                        : config.arrowInset,
                trailingArrowInset:
                    config.protectedTrailingClipIDs.contains(clip.id)
                        ? NLEClipTransitionBoundaryHitTestingPolicy.visualSize / 2
                            + NLEClipTransitionBoundaryHitTestingPolicy.trimArrowClearance
                        : config.arrowInset,
                // The interactive SwiftUI delete layer remains the normal
                // owner. It is hidden with the retained page during pinch,
                // so only then does this fixed-size vector replacement draw.
                showsDeleteControl: isPinchActive,
                configurationGeneration: configurationGeneration
            )
            node.visibilityGeneration = visibilityGeneration
            visibleTextCount += node.fixedTextNodeCount
            visibleArrowCount += node.fixedArrowNodeCount
            visibleDeleteCount += node.fixedDeleteNodeCount
            nextVisibleNodes.append(node)
        }
        let usesOverviewLOD = candidateRange.map {
            NLEClipStripPresentationPolicy.usesOverviewLOD(
                visibleClipCount: $0.count
            )
        } ?? false
        if usesOverviewLOD {
            overviewNode.apply(
                clips: visibilityOrderedClips,
                documentVersion: snapshot.documentVersion,
                totalFrames: totalFrames,
                pathContentWidth: isPinchActive
                    ? baseContentWidth
                    : contentWidth,
                contentWidth: contentWidth,
                contentOffsetX: projection.contentOffsetX,
                config: config,
                configurationGeneration: configurationGeneration,
                suppressedClipID: config.suppressedClipID
            )
            if let activeRange = clipVisibilityIndex.candidateIndexRange(
                overlapping: projectFrame...projectFrame
            ) {
                for sortedIndex in activeRange {
                    guard let clipIndex = clipVisibilityIndex.interval(
                        atSortedIndex: sortedIndex
                    )?.id,
                        visibilityOrderedClips.indices.contains(clipIndex)
                    else {
                        continue
                    }
                    let clip = visibilityOrderedClips[clipIndex]
                    guard TimelineVectorSurfaceHighlightPolicy.contains(
                        projectFrame: projectFrame,
                        startFrame: clip.startFrame,
                        endFrame: clip.endFrame,
                        totalFrames: totalFrames
                    ) else {
                        continue
                    }
                    presentClip(at: clipIndex)
                    break
                }
            }
        } else if let candidateRange {
            overviewNode.hide()
            for sortedIndex in candidateRange {
                guard let clipIndex =
                    clipVisibilityIndex.interval(
                        atSortedIndex: sortedIndex
                    )?.id,
                    visibilityOrderedClips.indices.contains(clipIndex)
                else {
                    continue
                }
                presentClip(at: clipIndex)
            }
        } else {
            overviewNode.hide()
        }
        for node in visibleNodes
        where node.visibilityGeneration != visibilityGeneration {
            node.hide()
            let clipID = node.presentedClipID
            if nodesByClipID[clipID] === node {
                nodesByClipID.removeValue(forKey: clipID)
                recycleClipNode(node)
            }
        }
        for node in visibleMarkerNodes
        where node.visibilityGeneration != visibilityGeneration {
            node.hide()
        }
        if ownsTransaction {
            CATransaction.commit()
        }
        swap(&visibleNodes, &nextVisibleNodes)
        swap(&visibleMarkerNodes, &nextVisibleMarkerNodes)
        visibleNodeCount = visibleNodes.count
        fixedTextNodeCount = visibleTextCount
        fixedArrowNodeCount = visibleArrowCount
        fixedDeleteNodeCount = visibleDeleteCount
        budgetAccumulator.record(
            beginUptime: beginUptime,
            projectFrame: projectFrame,
            visibleNodeCount: visibleNodeCount,
            isPinchActive: isPinchActive
        )
    }

    private func node(for clipID: String) -> ClipNode {
        if let existing = nodesByClipID[clipID] {
            return existing
        }
        let node = reusableNodes.popLast()
            ?? ClipNode(parentLayer: layer)
        nodesByClipID[clipID] = node
        return node
    }

    private func markerNode(for markerID: String) -> MidlineMarkerNode {
        if let existing = markerNodesByID[markerID] {
            return existing
        }
        let node = reusableMarkerNodes.popLast()
            ?? MidlineMarkerNode(parentLayer: layer)
        markerNodesByID[markerID] = node
        return node
    }

    /// Reconcile only when a new configuration arrives, never in the display
    /// callback.  A recycled node remains attached and hidden for one of the
    /// next 64 marker IDs; overflow nodes leave the layer tree immediately.
    private func recycleRemovedMarkerNodes(keeping markerIDs: Set<String>) {
        let removedMarkerIDs = markerNodesByID.keys.filter {
            !markerIDs.contains($0)
        }
        guard !removedMarkerIDs.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for markerID in removedMarkerIDs {
            guard let node = markerNodesByID.removeValue(forKey: markerID) else {
                continue
            }
            node.hide()
            visibleMarkerNodes.removeAll { $0 === node }
            nextVisibleMarkerNodes.removeAll { $0 === node }
            if reusableMarkerNodes.count < Self.maximumReusableMarkerNodeCount {
                reusableMarkerNodes.append(node)
            } else {
                node.rootLayer.removeFromSuperlayer()
            }
        }
        CATransaction.commit()
    }

    /// Marker frames are point instants, so the binary window is simpler than
    /// clip intersection: first frame at/after the visible lower bound through
    /// last frame at/before its upper bound.
    private func visibleMidlineMarkerIndexRange(
        frameRange: ClosedRange<Int>
    ) -> ClosedRange<Int>? {
        guard !visibilityOrderedMidlineMarkers.isEmpty else { return nil }
        let lowerFrame = min(frameRange.lowerBound, frameRange.upperBound)
        let upperFrame = max(frameRange.lowerBound, frameRange.upperBound)
        var low = 0
        var high = visibilityOrderedMidlineMarkers.count
        while low < high {
            let middle = (low + high) / 2
            if visibilityOrderedMidlineMarkers[middle].frame < lowerFrame {
                low = middle + 1
            } else {
                high = middle
            }
        }
        let startIndex = low
        low = startIndex
        high = visibilityOrderedMidlineMarkers.count
        while low < high {
            let middle = (low + high) / 2
            if visibilityOrderedMidlineMarkers[middle].frame <= upperFrame {
                low = middle + 1
            } else {
                high = middle
            }
        }
        let endIndex = low - 1
        guard startIndex <= endIndex else { return nil }
        return startIndex...endIndex
    }

    /// Reconcile only already-resident clip IDs. Added or off-screen clips stay
    /// as frame records until the visibility window reaches them.
    private func reconcileNodesForDocumentChange(
        nextClips: [TimelineSnapshot.Clip]
    ) {
        var retainedResidentIDs = Set<String>()
        retainedResidentIDs.reserveCapacity(nodesByClipID.count)
        for clip in nextClips where nodesByClipID[clip.id] != nil {
            retainedResidentIDs.insert(clip.id)
        }
        let removedIDs = nodesByClipID.keys.filter {
            !retainedResidentIDs.contains($0)
        }
        guard !removedIDs.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for clipID in removedIDs {
            guard let node = nodesByClipID.removeValue(forKey: clipID) else {
                continue
            }
            node.hide()
            visibleNodes.removeAll { $0 === node }
            nextVisibleNodes.removeAll { $0 === node }
            recycleClipNode(node)
        }
        CATransaction.commit()
    }

    private func recycleClipNode(_ node: ClipNode) {
        if reusableNodes.count < Self.maximumReusableClipNodeCount {
            reusableNodes.append(node)
        } else {
            node.rootLayer.removeFromSuperlayer()
        }
    }

    private func hideAllNodes() {
        let ownsTransaction = !TimelinePinchSurfaceCoordinator.shared
            .isApplyingCoordinatedLayerTransaction
        if ownsTransaction {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        for node in visibleNodes {
            node.hide()
        }
        for node in visibleMarkerNodes {
            node.hide()
        }
        overviewNode.hide()
        if ownsTransaction {
            CATransaction.commit()
        }
        visibleNodes.removeAll(keepingCapacity: true)
        nextVisibleNodes.removeAll(keepingCapacity: true)
        visibleMarkerNodes.removeAll(keepingCapacity: true)
        nextVisibleMarkerNodes.removeAll(keepingCapacity: true)
        visibleNodeCount = 0
        fixedTextNodeCount = 0
        fixedArrowNodeCount = 0
        fixedDeleteNodeCount = 0
    }
}
