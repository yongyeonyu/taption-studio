import Combine
import SwiftUI

enum SubtitleFrameTrackEmptyTextPassWiring {
    static let defaultIsEnabled = false
    static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH") else {
            return defaultIsEnabled
        }
        return !["0", "false", "no", "off"].contains(String(cString: rawValue).lowercased())
    }()
}

struct SubtitleFrameTrackTextLayoutPassCachePayload {
    let staticTextSourceResolution: SubtitleTimelineStaticTextSourceResolution
    let textLayoutPass: SubtitleTimelineTextLayoutPass
}

struct SubtitleFrameTrackTextLayoutPassCacheResolution {
    let staticTextSourceResolution: SubtitleTimelineStaticTextSourceResolution
    let textLayoutPass: SubtitleTimelineTextLayoutPass
    let cacheHit: Bool
}

struct SubtitleFrameTrackTextLayoutEligibility {
    let aggressiveSimplificationStates: [Bool]
    let hasRenderableText: Bool

    static func resolve(
        visibleBlockLayouts: [SubtitleFrameTrackView.VisibleBlockLayout],
        editingSubtitleID: UUID?,
        textFocusRenderingIDs: Set<UUID>?,
        usesAggressivePhoneSegmentSimplification: (CGFloat) -> Bool
    ) -> SubtitleFrameTrackTextLayoutEligibility {
        var simplificationStates: [Bool] = []
        simplificationStates.reserveCapacity(visibleBlockLayouts.count)
        var hasRenderableText = false

        for blockLayout in visibleBlockLayouts {
            let segment = blockLayout.block.segment
            let displayWidth = segment.isGap ? blockLayout.width : blockLayout.visualWidth
            let usesAggressiveSimplification = usesAggressivePhoneSegmentSimplification(displayWidth)
            simplificationStates.append(usesAggressiveSimplification)

            guard !hasRenderableText, !segment.isGap else { continue }
            let isTextEditing = editingSubtitleID == segment.id
            guard TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
                blockDisplayWidth: Double(displayWidth),
                isTextEditing: isTextEditing,
                usesAggressivePhoneSegmentSimplification: usesAggressiveSimplification
            ) else { continue }
            if let textFocusRenderingIDs,
               !isTextEditing,
               !textFocusRenderingIDs.contains(segment.id) {
                continue
            }
            hasRenderableText = true
        }

        return SubtitleFrameTrackTextLayoutEligibility(
            aggressiveSimplificationStates: simplificationStates,
            hasRenderableText: hasRenderableText
        )
    }
}

private struct SubtitleFrameTrackTextLayoutPassBlockSignature: Equatable {
    let id: UUID
    let segment: SubtitleSegment
    let startX: CGFloat
    let endX: CGFloat
    let width: CGFloat
    let visualX: CGFloat
    let visualWidth: CGFloat
    let arrowInset: CGFloat
    let arrowStackOffset: CGFloat
    let arrowStackShift: CGFloat
    let showsStartDiamond: Bool
    let showsEndDiamond: Bool
    let usesAggressivePhoneSegmentSimplification: Bool
}

private struct SubtitleFrameTrackTextLayoutPassSignature: Equatable {
    let blockLayouts: [SubtitleFrameTrackTextLayoutPassBlockSignature]
    let sourceWindow: SegmentTimelineViewportStaticTextSourceWindow
    let criticalSegmentIDs: [UUID]
    let editingSubtitleID: UUID?
    let timelineFontSize: CGFloat
    let maxDisplayLineCount: Int
    // Must mirror the generation key: a focus-window move with otherwise
    // identical layout would fallback-hit and re-key the stale payload to the
    // new generation, freezing text-focus LOD rendering.
    let textFocusRenderingIDs: [UUID]?
}

final class SubtitleFrameTrackTextLayoutPassCache: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()

    private var lastGeneration: SubtitleFrameTrackCacheGeneration.TextLayoutPass?
    private var lastSignature: SubtitleFrameTrackTextLayoutPassSignature?
    private var lastPayload: SubtitleFrameTrackTextLayoutPassCachePayload?
    private var lastPayloadWasEmpty = false
    private(set) var lookupCount = 0
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func resolveEmpty(
        generation: SubtitleFrameTrackCacheGeneration.TextLayoutPass
    ) -> SubtitleFrameTrackTextLayoutPassCacheResolution {
        lookupCount += 1
        let cacheHit = lastPayloadWasEmpty && lastPayload != nil
        NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
            cache: PerfSignpost.Cache.textLayoutPass.rawValue,
            hit: cacheHit
        )
        if cacheHit, let lastPayload {
            lastGeneration = generation
            hitCount += 1
            return SubtitleFrameTrackTextLayoutPassCacheResolution(
                staticTextSourceResolution: lastPayload.staticTextSourceResolution,
                textLayoutPass: lastPayload.textLayoutPass,
                cacheHit: true
            )
        }

        let payload = SubtitleFrameTrackTextLayoutPassCachePayload(
            staticTextSourceResolution: SubtitleTimelineStaticTextSourceResolution(
                blockLayouts: [],
                diagnostics: .zero
            ),
            textLayoutPass: SubtitleTimelineTextLayoutPass(
                diagnostics: .zero,
                displayLinesBySegmentID: [:]
            )
        )
        rebuildCount += 1
        lastGeneration = generation
        lastSignature = nil
        lastPayload = payload
        lastPayloadWasEmpty = true
        return SubtitleFrameTrackTextLayoutPassCacheResolution(
            staticTextSourceResolution: payload.staticTextSourceResolution,
            textLayoutPass: payload.textLayoutPass,
            cacheHit: false
        )
    }

    func resolve(
        generation: SubtitleFrameTrackCacheGeneration.TextLayoutPass,
        visibleBlockLayouts: [SubtitleFrameTrackView.VisibleBlockLayout],
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow,
        criticalSegmentIDs: Set<UUID>,
        editingSubtitleID: UUID?,
        timelineFontSize: CGFloat,
        maxDisplayLineCount: Int = SubtitleMultilineTextPolicy.maxExplicitLineCount,
        textFocusRenderingIDs: Set<UUID>? = nil,
        usesAggressivePhoneSegmentSimplification: (CGFloat) -> Bool,
        build: () -> SubtitleFrameTrackTextLayoutPassCachePayload
    ) -> SubtitleFrameTrackTextLayoutPassCacheResolution {
        lookupCount += 1
        if !lastPayloadWasEmpty,
           generation == lastGeneration,
           let lastPayload {
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.textLayoutPass.rawValue,
                hit: true
            )
            hitCount += 1
            return SubtitleFrameTrackTextLayoutPassCacheResolution(
                staticTextSourceResolution: lastPayload.staticTextSourceResolution,
                textLayoutPass: lastPayload.textLayoutPass,
                cacheHit: true
            )
        }

        let signature = SubtitleFrameTrackTextLayoutPassSignature(
            blockLayouts: visibleBlockLayouts.map { blockLayout in
                let segment = blockLayout.block.segment
                let displayWidth = segment.isGap ? blockLayout.width : blockLayout.visualWidth
                return SubtitleFrameTrackTextLayoutPassBlockSignature(
                    id: blockLayout.id,
                    segment: segment,
                    startX: blockLayout.startX,
                    endX: blockLayout.endX,
                    width: blockLayout.width,
                    visualX: blockLayout.visualX,
                    visualWidth: blockLayout.visualWidth,
                    arrowInset: blockLayout.arrowInset,
                    arrowStackOffset: blockLayout.arrowStackOffset,
                    arrowStackShift: blockLayout.arrowStackShift,
                    showsStartDiamond: blockLayout.showsStartDiamond,
                    showsEndDiamond: blockLayout.showsEndDiamond,
                    usesAggressivePhoneSegmentSimplification: usesAggressivePhoneSegmentSimplification(displayWidth)
                )
            },
            sourceWindow: sourceWindow,
            criticalSegmentIDs: criticalSegmentIDs.sorted { $0.uuidString < $1.uuidString },
            editingSubtitleID: editingSubtitleID,
            timelineFontSize: timelineFontSize,
            maxDisplayLineCount: maxDisplayLineCount,
            textFocusRenderingIDs: textFocusRenderingIDs?.sorted { $0.uuidString < $1.uuidString }
        )
        let cacheHit = signature == lastSignature && lastPayload != nil
        NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
            cache: PerfSignpost.Cache.textLayoutPass.rawValue,
            hit: cacheHit
        )

        if cacheHit, let lastPayload {
            lastGeneration = generation
            hitCount += 1
            return SubtitleFrameTrackTextLayoutPassCacheResolution(
                staticTextSourceResolution: lastPayload.staticTextSourceResolution,
                textLayoutPass: lastPayload.textLayoutPass,
                cacheHit: true
            )
        }

        rebuildCount += 1
        let payload = build()
        lastGeneration = generation
        lastSignature = signature
        lastPayload = payload
        lastPayloadWasEmpty = false
        return SubtitleFrameTrackTextLayoutPassCacheResolution(
            staticTextSourceResolution: payload.staticTextSourceResolution,
            textLayoutPass: payload.textLayoutPass,
            cacheHit: false
        )
    }
}
