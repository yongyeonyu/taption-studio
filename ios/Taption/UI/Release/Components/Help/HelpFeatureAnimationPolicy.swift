import Foundation

/// Owner 2026-09-16: which Help slides get a BEFORE/AFTER animation.
///
/// The main Help screen used to be a wall of text — every slide carried an
/// `imageName`, but no screenshot had ever been dropped into
/// `Assets.xcassets`, so `HelpScreenView.resolvedSlideImageName` rendered
/// nothing and the reader met paragraphs of copy with no picture at all.
///
/// These slides are the ones users actually get stuck on, so they are drawn
/// instead of photographed: a miniature of the editor that plays the action and
/// then HOLDS the "after" state next to a dashed outline of the "before" state,
/// with the changed region ringed. Two static screenshots cannot show a gesture;
/// this can, it never goes stale, and it costs no bundle bytes.
///
/// Adding one to a new slide = one line in `slideScenes` + one `case` in
/// `HelpFeatureScene`. Nothing in `HelpScreenView` changes.
nonisolated enum HelpFeatureAnimationPolicy {

    /// Slide id → scene. Only slides listed here animate; every other slide
    /// keeps today's layout exactly, so the change is additive and safe.
    nonisolated static let slideScenes: [String: HelpFeatureScene] = [
        // 1. Get Started
        "help-getting-started-slide-1": .openMedia,
        "help-getting-started-slide-4": .playbackToggle,
        // 2. Navigate and Zoom
        "help-timeline-navigation-slide-2": .zoom,
        "help-timeline-navigation-slide-5": .preciseScrub,
        // 3. Edit Subtitles
        "help-subtitle-editing-slide-3": .boundaryDrag,
        "help-subtitle-editing-slide-4": .diamondMerge,
        "help-subtitle-editing-slide-5": .splitSubtitle,
        // 4. Edit Clips and Cuts
        "help-clip-cut-editing-slide-2": .clipSplitMerge,
        "help-clip-cut-editing-slide-4": .marker,
        // 5. Auto Caption
        "help-speech-analysis-slide-1": .autoCaption,
        // 6. Style and Export
        "help-style-export-slide-1": .styleChange,
        "help-style-export-slide-4": .exportVideo
    ]

    /// Long enough to read the gesture, short enough to loop without nagging.
    /// `HelpGestureAnimationPolicy` clamps to 1…3 s.
    nonisolated static func duration(for scene: HelpFeatureScene) -> TimeInterval {
        switch scene {
        case .openMedia, .autoCaption, .exportVideo: return 2.4
        case .zoom, .clipSplitMerge, .splitSubtitle: return 2.0
        case .preciseScrub, .marker, .styleChange: return 1.8
        case .playbackToggle, .boundaryDrag, .diamondMerge: return 1.6
        }
    }

    nonisolated static func scene(for slideID: String) -> HelpFeatureScene? {
        slideScenes[slideID]
    }

    /// The touch-widget slides already own a full gesture illustration
    /// (`HelpTouchWidgetGestureIllustration`), so they are not doubled up here.
    nonisolated static func usesLegacyGestureIllustration(slideID: String) -> Bool {
        slideID.hasPrefix("help-touch-widget-slide-")
    }
}

/// One animated miniature. `draw` renders the editor at `progress`:
/// `0` is the state BEFORE the action, `1` is the state AFTER it, and values in
/// between are the action happening. `highlightRect` is the region that changed
/// — the view rings it so the reader's eye lands on the difference instead of
/// hunting for it.
enum HelpFeatureScene: String, CaseIterable, Sendable {
    case openMedia
    case playbackToggle
    case zoom
    case preciseScrub
    case splitSubtitle
    case boundaryDrag
    case diamondMerge
    case clipSplitMerge
    case marker
    case styleChange
    case exportVideo
    case autoCaption

    /// Short label used by tests and by the accessibility description.
    var id: String { rawValue }
}
