import CoreGraphics
import Foundation

/// One retained timeline page in content space: where it starts and how wide it
/// is. Raw geometry only — the app's lane-specific window types (the waveform
/// pixel window and the retained content layer window) convert to and from this
/// at the seam.
public struct WaveformRetainedPageWindow: Equatable, Sendable {
    public let originX: CGFloat
    public let width: CGFloat

    public init(originX: CGFloat, width: CGFloat) {
        self.originX = originX
        self.width = width
    }
}

/// One timeline geometry in the canonical frame ↔ X mapping.
///
/// This is the package-side statement of the app's single mapping authority:
/// the total-time ↔ fps sync (`FrameClockSync.frameCount(duration:fps:)`)
/// produces `totalFrames`, and `TimelineFrameXTransform(contentWidth:
/// totalFrames:)` turns it into `pointsPerFrame = contentWidth / totalFrames`
/// plus `contentX(forFrame:) = pointsPerFrame * frame`. The ruler, the clip
/// lanes and the playhead are all placed by exactly that expression, which is
/// why they stay put while a retained page rasterized for a different
/// `contentWidth` drifts.
///
/// `originX` is the retained page's own origin in ITS content space and is
/// meaningless for a viewport geometry, so it defaults to `0`.
public struct WaveformRetainedPageGeometry: Equatable, Sendable {
    public let originX: CGFloat
    public let contentWidth: CGFloat
    public let totalFrames: Int
    /// Scroll offset of the surface this geometry belongs to:
    /// `screenX = contentOffsetX + contentX(forFrame:)`.
    public let contentOffsetX: CGFloat

    public init(
        originX: CGFloat = 0,
        contentWidth: CGFloat,
        totalFrames: Int,
        contentOffsetX: CGFloat = 0
    ) {
        self.originX = originX
        self.contentWidth = contentWidth
        self.totalFrames = totalFrames
        self.contentOffsetX = contentOffsetX
    }

    /// `TimelineFrameXTransform.pointsPerFrame`.
    public var pointsPerFrame: CGFloat {
        guard contentWidth.isFinite, contentWidth > 0 else { return 0 }
        return contentWidth / CGFloat(max(1, totalFrames))
    }

    /// `TimelineFrameXTransform.contentX(forFrame:)`, including its clamp to
    /// the frame extent.
    public func contentX(forFrame frame: Double) -> CGFloat {
        guard frame.isFinite else { return 0 }
        let clampedFrame = min(max(0, frame), Double(max(1, totalFrames)))
        return pointsPerFrame * CGFloat(clampedFrame)
    }

    /// Where the canonical mapping puts `frame` on screen right now.
    public func screenX(forFrame frame: Double) -> CGFloat {
        contentOffsetX + contentX(forFrame: frame)
    }

    /// Where `frame` sits inside the retained page's OWN local space, i.e.
    /// after `TimelineRetainedContentRoot`'s `.offset(x: -originX)`.
    public func pageLocalX(forFrame frame: Double) -> CGFloat {
        contentX(forFrame: frame) - originX
    }
}

/// How a retained page's already-rasterized pixels must be placed while a newer
/// geometry is on screen: `screenX(pageLocalX) = translationX + scaleX * x`.
public struct WaveformRetainedPageContentTransform: Equatable, Sendable {
    /// `1` and `0` — a page presented at its own geometry with no scroll.
    public static let identity = WaveformRetainedPageContentTransform(
        scaleX: 1,
        translationX: 0
    )

    public let scaleX: CGFloat
    public let translationX: CGFloat

    public init(scaleX: CGFloat, translationX: CGFloat) {
        self.scaleX = scaleX
        self.translationX = translationX
    }

    /// True when the page is rasterized for the geometry being presented, so
    /// the pixels are shown 1:1 and nothing is resampled.
    public var presentsUnscaled: Bool {
        scaleX == 1
    }

    public func screenX(forPageLocalX pageLocalX: CGFloat) -> CGFloat {
        guard pageLocalX.isFinite else { return translationX }
        return translationX + scaleX * pageLocalX
    }
}

/// Exact placement of one retained page under the canonical timeline offset.
///
/// The page-local translation and the host translation are a single value
/// object so a renderer cannot invent an independent prediction/correction:
///
/// ```
/// pageLocalTranslationX + hostTranslationX == contentOffsetX
/// ```
///
/// Raster generation remains asynchronous, but placement never is. A caller
/// may replace the pixels only after the replacement is ready; it must keep
/// applying this canonical placement to whichever retained page is visible.
public struct WaveformRetainedPagePresentation: Equatable, Sendable {
    public let window: WaveformRetainedPageWindow
    public let contentOffsetX: CGFloat
    public let pageLocalTranslationX: CGFloat
    public let hostTranslationX: CGFloat
    /// The presentation contract deliberately has no predictive offset.
    public let correctionX: CGFloat

    public init(
        window: WaveformRetainedPageWindow,
        contentOffsetX: CGFloat,
        pageLocalTranslationX: CGFloat,
        hostTranslationX: CGFloat,
        correctionX: CGFloat
    ) {
        self.window = window
        self.contentOffsetX = contentOffsetX
        self.pageLocalTranslationX = pageLocalTranslationX
        self.hostTranslationX = hostTranslationX
        self.correctionX = correctionX
    }
}

/// The retained waveform/ruler page decision layer.
///
/// Owner item ("웨이브폼 오류가 계속 발생하는데 별도 함수로 빼서 패키지로 묶고
/// 호출하는 함수 확인해서 최적화 해줘"). Before this owner the same page was
/// placed by two independent app implementations — the waveform pixel window and
/// the retained content layer window — and the questions "does this page still
/// cover the viewport", "may it be reused" and "can it present at all" were
/// answered in three more places, two of them inside UIKit files. Every waveform
/// vanish incident so far has been one of those answers disagreeing with another.
///
/// This owner answers all of them with no renderer, no view and no clock, so a
/// future failure is a unit test instead of a device session:
///
/// 1. `residentWindow` — the ONE page placement;
/// 2. `canReuseWindow` — whether an existing page still holds the viewport with
///    its safety strip intact;
/// 3. `uncoveredViewportRatio` — how much of the visible viewport a page fails
///    to cover;
/// 4. `presentsCurrentGeometry` — present-until-replaced: whether a retained
///    page may take over from a surface that already has pixels.
/// 5. `staleContentTransform` — how to PLACE a page that is being presented
///    under a geometry it was not rasterized for.
///
/// Capacity, direction, the raster ceiling, the settle hold and every renderer
/// stay with their existing owners; this type consumes their results.
public enum WaveformRetainedPagePlan {
    /// Proven baseline page: the visible viewport plus 1.5 viewports on each
    /// side.
    public static let minimumResidentViewportCount: CGFloat = 4
    /// Adaptive ceiling.
    public static let maximumResidentViewportCount: CGFloat = 10
    /// A page is rebuilt only after the visible viewport consumes its pad down
    /// to this last safety strip.
    public static let defaultRefreshSafetyViewportCount: CGFloat = 0.25
    /// Float noise between the two content-width owners. Both derive it from the
    /// same zoom state, so a real zoom step is orders of magnitude larger.
    public static let defaultContentWidthMatchTolerance: CGFloat = 0.5

    public static func clampedResidentViewportCount(
        _ count: CGFloat
    ) -> CGFloat {
        guard count.isFinite else { return minimumResidentViewportCount }
        return min(
            maximumResidentViewportCount,
            max(minimumResidentViewportCount, count)
        )
    }

    /// Padding retained BEHIND the visible viewport when no direction is
    /// committed, in viewports. Symmetric on purpose: raising capacity must
    /// never silently turn the page into a forward-biased window.
    public static func symmetricTrailingViewportCount(
        residentViewportCount count: CGFloat
    ) -> CGFloat {
        max(0, (clampedResidentViewportCount(count) - 1) / 2)
    }

    /// The single page placement.
    ///
    /// `trailingViewportCount` is supplied by the caller because the directional
    /// refill split is its own owner; passing it in is what lets the pixel
    /// window and the retained content layer be the same page by construction
    /// instead of by two matching implementations.
    ///
    /// Returns `nil` only for degenerate geometry, so a caller that has a
    /// non-degenerate viewport always gets a page.
    public static func residentWindow(
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        residentViewportCount: CGFloat,
        trailingViewportCount: CGFloat
    ) -> WaveformRetainedPageWindow? {
        guard viewportWidth.isFinite, viewportWidth > 0,
              contentWidth.isFinite, contentWidth > 0,
              contentOffsetX.isFinite else {
            return nil
        }
        let residentPageCount = clampedResidentViewportCount(
            residentViewportCount
        )
        let residentWidth = min(contentWidth, viewportWidth * residentPageCount)
        let maximumOriginX = max(0, contentWidth - residentWidth)
        let visibleOriginX = min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
        let trailingPad = trailingViewportCount.isFinite
            ? max(0, trailingViewportCount)
            : 0
        let originX = min(
            max(0, visibleOriginX - viewportWidth * trailingPad),
            maximumOriginX
        )
        return WaveformRetainedPageWindow(
            originX: originX,
            width: residentWidth
        )
    }

    /// One synchronous placement owner for the page-local clip and its host.
    ///
    /// `contentOffsetX` is already the caller's canonical/clamped timeline
    /// offset. The result always preserves it exactly and reports a literal
    /// zero correction; velocity, drawable latency and raster completion are
    /// intentionally absent from this UI-free contract.
    public static func exactPresentation(
        window: WaveformRetainedPageWindow,
        contentOffsetX: CGFloat
    ) -> WaveformRetainedPagePresentation {
        let originX = window.originX.isFinite ? window.originX : 0
        let width = window.width.isFinite && window.width > 0
            ? window.width
            : 1
        let canonicalOffsetX = contentOffsetX.isFinite ? contentOffsetX : 0
        let resolvedWindow = WaveformRetainedPageWindow(
            originX: originX,
            width: width
        )
        return WaveformRetainedPagePresentation(
            window: resolvedWindow,
            contentOffsetX: canonicalOffsetX,
            pageLocalTranslationX: -originX,
            hostTranslationX: canonicalOffsetX + originX,
            correctionX: 0
        )
    }

    /// Whether an existing page still contains the visible viewport with its
    /// safety strip intact, i.e. whether it may be kept instead of replaced.
    public static func canReuseWindow(
        _ window: WaveformRetainedPageWindow,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        refreshSafetyViewportCount: CGFloat = defaultRefreshSafetyViewportCount
    ) -> Bool {
        guard window.originX.isFinite,
              window.width.isFinite,
              contentOffsetX.isFinite,
              viewportWidth.isFinite,
              contentWidth.isFinite,
              window.width > 0,
              viewportWidth > 0,
              contentWidth > 0 else {
            return false
        }
        if window.width >= contentWidth { return true }

        let maximumOriginX = max(0, contentWidth - window.width)
        let originX = min(max(0, window.originX), maximumOriginX)
        let endX = min(contentWidth, originX + window.width)
        let visibleStartX = min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
        let visibleEndX = min(contentWidth, visibleStartX + viewportWidth)
        let safetyWidth = viewportWidth * max(0, refreshSafetyViewportCount)
        let leadingSafety = originX > 0 ? safetyWidth : 0
        let trailingSafety = endX < contentWidth ? safetyWidth : 0
        return visibleStartX >= originX + leadingSafety
            && visibleEndX <= endX - trailingSafety
    }

    /// Fraction of the visible viewport the page does not cover. `0` means the
    /// viewport is fully inside the page; `1` means the page has left the
    /// viewport entirely, which is a blank lane.
    ///
    /// Degenerate geometry answers `0`: a question about a page that does not
    /// exist yet must not read as a blank.
    public static func uncoveredViewportRatio(
        window: WaveformRetainedPageWindow,
        contentOffsetX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) -> Double {
        guard window.originX.isFinite,
              window.width.isFinite,
              window.width > 0,
              contentOffsetX.isFinite,
              viewportWidth.isFinite,
              viewportWidth > 0,
              contentWidth.isFinite,
              contentWidth > 0 else {
            return 0
        }
        let visibleStartX = min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
        let visibleEndX = min(contentWidth, visibleStartX + viewportWidth)
        let visibleWidth = max(0, visibleEndX - visibleStartX)
        guard visibleWidth > 0 else { return 0 }
        let pageStartX = max(0, window.originX)
        let pageEndX = min(contentWidth, window.originX + window.width)
        let covered = max(
            0,
            min(visibleEndX, pageEndX) - max(visibleStartX, pageStartX)
        )
        return Double(max(0, min(1, 1 - covered / visibleWidth)))
    }

    /// Present-until-replaced.
    ///
    /// A hand-off that hides a surface which HAS pixels may only happen toward a
    /// page that has them too. A page fails this when it was built for the
    /// outgoing content width, when its raster could not follow its placement,
    /// or when it does not cover the visible viewport.
    public static func presentsCurrentGeometry(
        pageWidth: CGFloat,
        pageContentWidth: CGFloat,
        presentedContentWidth: CGFloat,
        isRasterStale: Bool,
        uncoveredViewportRatio: Double,
        contentWidthMatchTolerance: CGFloat = defaultContentWidthMatchTolerance
    ) -> Bool {
        guard pageWidth.isFinite, pageWidth > 0,
              pageContentWidth.isFinite, pageContentWidth > 0,
              presentedContentWidth.isFinite, presentedContentWidth > 0 else {
            return false
        }
        guard !isRasterStale else { return false }
        guard uncoveredViewportRatio <= 0 else { return false }
        return abs(pageContentWidth - presentedContentWidth)
            <= max(0, contentWidthMatchTolerance)
    }

    /// Where a retained page's existing pixels belong while a NEWER geometry is
    /// on screen.
    ///
    /// Owner build 39 ("웨이브폼 - 사라지지는 않으나 웨이브폼의 레졸루션이 달라지고
    /// 위치가 이동되서 보여지다가 릴리즈하면 원래 위치로 돌아옴. 이거 전체 시간을
    /// fps와 싱크 맞추는 함수가 있는데 그거와 연계해서 전체 싱크가 맞게 해줘"):
    /// present-until-replaced stopped the vanish, so the page now stays
    /// visible — but a drag after a zoom presents it at the scale and anchor it
    /// was rasterized with. Its peaks are drawn at the OUTGOING
    /// `pointsPerFrame` and its origin is placed as if the outgoing content
    /// width were still current, so the whole lane sits displaced next to a
    /// ruler and clip strip that are placed by the canonical mapping, until the
    /// fresh raster lands on release and it snaps back.
    ///
    /// The page is not wrong, only mis-placed: it is a linear function of the
    /// same frames. Anchoring it to the canonical mapping is therefore exact
    /// arithmetic, not an approximation —
    ///
    /// ```
    /// scaleX       = currentGeometry.pointsPerFrame / pageGeometry.pointsPerFrame
    /// translationX = currentGeometry.contentOffsetX + scaleX * pageGeometry.originX
    /// ```
    ///
    /// gives, for EVERY frame the page contains,
    ///
    /// ```
    /// transform.screenX(forPageLocalX: pageGeometry.pageLocalX(forFrame: f))
    ///     == currentGeometry.screenX(forFrame: f)
    /// ```
    ///
    /// so the retained pixels are frame-accurately stretched or compressed and
    /// stay aligned with every other lane for the whole gesture. Resampling
    /// costs sharpness; displacement costs frame truth, and only one of those is
    /// negotiable.
    ///
    /// IDENTITY BY CONSTRUCTION. When the page IS rasterized for the presented
    /// geometry, `scaleX` is exactly `1` (`x / x`) and `translationX` is exactly
    /// `contentOffsetX + originX` — the shipping placement, bit for bit. The
    /// caller therefore never needs to branch on staleness for correctness.
    ///
    /// Degenerate geometry answers the same unscaled shipping placement rather
    /// than `nil`: a page that cannot describe its own mapping must still be
    /// placed exactly where it is placed today.
    ///
    /// Pure arithmetic only. Clamping the scale into the presentable band, the
    /// layer anchor correction and the decision to present at all stay with
    /// their existing owners.
    public static func staleContentTransform(
        pageGeometry: WaveformRetainedPageGeometry,
        currentGeometry: WaveformRetainedPageGeometry
    ) -> WaveformRetainedPageContentTransform {
        let pageOriginX = pageGeometry.originX.isFinite
            ? pageGeometry.originX
            : 0
        let contentOffsetX = currentGeometry.contentOffsetX.isFinite
            ? currentGeometry.contentOffsetX
            : 0
        let unscaled = WaveformRetainedPageContentTransform(
            scaleX: 1,
            translationX: contentOffsetX + pageOriginX
        )
        let pagePointsPerFrame = pageGeometry.pointsPerFrame
        let currentPointsPerFrame = currentGeometry.pointsPerFrame
        guard pagePointsPerFrame.isFinite, pagePointsPerFrame > 0,
              currentPointsPerFrame.isFinite, currentPointsPerFrame > 0 else {
            return unscaled
        }
        let scaleX = currentPointsPerFrame / pagePointsPerFrame
        guard scaleX.isFinite, scaleX > 0 else { return unscaled }
        return WaveformRetainedPageContentTransform(
            scaleX: scaleX,
            translationX: contentOffsetX + scaleX * pageOriginX
        )
    }
}
