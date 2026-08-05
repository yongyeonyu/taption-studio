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
}
