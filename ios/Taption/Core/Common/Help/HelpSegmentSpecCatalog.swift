import CoreGraphics
import Foundation

// MARK: - Help segment spec catalog (HLPTW1029A)
//
// One drawn animation per segment-editing page, keyed by the guide step whose
// copy the page reuses. Specs use the `.segments` scene; their titles and
// phase labels are `help.guidebook.gesture.<specId>.*` keys in
// `Language/screens/help_segment_scenes.json`. A page without a spec here keeps
// the guide step's captured picture. Every scene follows the behavior the
// step's own guide body describes.

nonisolated enum HelpSegmentSpecCatalog {
    static let all: [HelpGestureSpec] = [
        subtitleSelect(), subtitleEditText(), subtitleEditTime(), subtitleResize(),
        subtitleMove(), subtitleSplit(), subtitleMerge(), subtitleDelete(),
        subtitleSilenceRow(), subtitleAlignBoundary(), subtitleAlignCuts(),
        clipSelect(), clipSplit(), clipMerge(), clipTrim(), clipReorder(),
        clipDissolve(), clipSilenceCuts(), clipHiddenRestore()
    ]

    static func specID(forStep stepID: String) -> String { "help-segment-\(stepID)" }

    static func spec(forStep stepID: String) -> HelpGestureSpec? {
        let id = specID(forStep: stepID)
        return all.first { $0.id == id }
    }

    // MARK: Building blocks

    private typealias Segment = HelpSegmentStageLayout
    private typealias K = HelpGestureConstants

    private static let subtitleY = Segment.subtitleRow.midY
    private static let clipY = Segment.clipRow.midY
    private static let widgetY = Segment.widgetSurface.midY
    private static let clipStart: CGFloat = 36
    private static let clipEnd: CGFloat = 348

    /// Widget button positions shared by every scene that shows the button row.
    private enum Tool {
        static let scissors: CGFloat = 120
        static let eraser: CGFloat = 160
        static let pencil: CGFloat = 200
        static let align: CGFloat = 240
        static let undo: CGFloat = 280
        static let clipEdit: CGFloat = 60
    }

    private static func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    private static func waypoint(_ t: TimeInterval, _ x: CGFloat, _ y: CGFloat) -> HelpGestureWaypoint {
        HelpGestureWaypoint(t: t, point: CGPoint(x: x, y: y))
    }
    private static func k(_ value: CGFloat) -> HelpKeyframes { HelpKeyframes(Double(value)) }
    private static func line(_ pairs: [(TimeInterval, Double)]) -> HelpKeyframes { HelpKeyframes(pairs) }
    private static func step(_ pairs: [(TimeInterval, Double)]) -> HelpKeyframes { HelpKeyframes(pairs, interpolation: .step) }
    /// 0 until `on`, 1 from `on` (until `off`, when given).
    private static func pulse(_ on: TimeInterval, _ off: TimeInterval? = nil) -> HelpKeyframes {
        off.map { step([(0, 0), (on, 1), ($0, 0)]) } ?? step([(0, 0), (on, 1)])
    }
    private static func fadeIn(_ from: TimeInterval, _ to: TimeInterval) -> HelpKeyframes {
        line([(0, 0), (from, 0), (to, 1)])
    }
    private static func fadeOut(_ from: TimeInterval, _ to: TimeInterval) -> HelpKeyframes {
        line([(0, 1), (from, 1), (to, 0)])
    }

    private struct Touch {
        var contacts: [HelpGestureContact] = []
        var ripples: [HelpGestureRipple] = []
        var rings: [HelpGestureHoldRing] = []

        mutating func tap(_ at: CGPoint, _ time: TimeInterval) {
            contacts.append(.still(slot: 0, at: at, down: time, up: time + 0.15))
            ripples.append(HelpGestureRipple(center: at, time: time, fingerCount: 1))
        }

        mutating func drag(slot: Int = 0, _ from: CGPoint, _ to: CGPoint, down: TimeInterval, moveEnd: TimeInterval, up: TimeInterval) {
            contacts.append(HelpGestureContact(slot: slot, down: down, up: up, path: [
                HelpGestureWaypoint(t: down + 0.1, point: from), HelpGestureWaypoint(t: moveEnd, point: to)
            ]))
        }

        mutating func hold(_ at: CGPoint, down: TimeInterval, seconds: TimeInterval, up: TimeInterval) {
            contacts.append(.still(slot: 0, at: at, down: down, up: up))
            rings.append(HelpGestureHoldRing(center: at, start: down, duration: seconds, visibleUntil: up))
        }
    }

    private static func make(
        _ stepID: String,
        _ scene: HelpSegmentScene,
        phases boundaries: [TimeInterval],
        touch: Touch,
        playhead: [(TimeInterval, Double)]? = nil
    ) -> HelpGestureSpec {
        let duration = boundaries.last ?? 0
        return HelpGestureSpec(
            id: specID(forStep: stepID),
            category: .fingerGesture,
            scene: .segments(scene),
            stage: CGSize(width: Segment.width, height: scene.stageHeight),
            duration: duration,
            contacts: touch.contacts,
            holdRings: touch.rings,
            ripples: touch.ripples,
            zones: [],
            series: playhead.map { [HelpGestureSeries(.playheadX, $0, interpolation: .linear)] } ?? [],
            phases: zip(boundaries, boundaries.dropFirst()).map { HelpGesturePhase($0, $1) },
            thresholds: []
        )
    }

    private static var backgroundClip: HelpSegmentBlock {
        HelpSegmentBlock(track: .clip, start: k(clipStart), end: k(clipEnd))
    }

    private static func subtitle(_ start: CGFloat, _ end: CGFloat) -> HelpSegmentBlock {
        HelpSegmentBlock(track: .subtitle, start: k(start), end: k(end))
    }

    private static func toolRow(_ items: [(HelpSegmentPanelItemKind, CGFloat, HelpKeyframes)]) -> HelpSegmentPanel {
        HelpSegmentPanel(
            frame: Segment.widgetSurface,
            visible: HelpKeyframes(1),
            hasChrome: false,
            items: items.map { HelpSegmentPanelItem($0.0, at: point($0.1, widgetY), highlighted: $0.2) }
        )
    }

    private static let lowerPanel = CGRect(x: 40, y: 116, width: 280, height: 78)

    // MARK: Subtitles

    /// guide-04-01: a tap selects; text and timing stay.
    private static func subtitleSelect() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(228, subtitleY), 0.4)
        var second = subtitle(165, 290)
        second.selected = pulse(0.55)
        return make("guide-04-01-select", HelpSegmentScene(blocks: [backgroundClip, subtitle(50, 150), second]),
                    phases: [0, 0.55, 2.8], touch: touch)
    }

    /// guide-04-02: pencil starts editing, typing replaces the text, the pencil ends it.
    private static func subtitleEditText() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(Tool.pencil, widgetY), 0.4)
        touch.tap(point(Tool.pencil, widgetY), 2.9)
        var edited = subtitle(165, 300)
        edited.text = line([(0, 0.62), (0.9, 0.62), (1.5, 0.22), (1.6, 0.22), (2.6, 0.86)])
        edited.caret = pulse(0.55, 3.0)
        edited.selected = pulse(0.55, 3.0)
        let scene = HelpSegmentScene(
            blocks: [backgroundClip, subtitle(50, 150), edited],
            panels: [toolRow([
                (.symbol("scissors"), Tool.scissors, HelpKeyframes(0)),
                (.symbol("eraser"), Tool.eraser, HelpKeyframes(0)),
                (.symbol("pencil"), Tool.pencil, pulse(0.4, 3.0))
            ])],
            showsWidget: true
        )
        return make("guide-04-02-edit-text", scene, phases: [0, 0.6, 2.75, 3.9], touch: touch, playhead: [(0, 222)])
    }

    /// guide-04-03: the row's time opens Edit Subtitle Time; the timeline previews; Apply keeps it.
    private static func subtitleEditTime() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(96, 139), 0.3)
        for time in [1.0, 1.4, 1.8] {
            touch.tap(point(80, 172), time)
        }
        touch.tap(point(292, 172), 2.6)
        let startValue = step([(0, 150), (1.05, 146), (1.45, 142), (1.85, 138)])
        var edited = subtitle(165, 290)
        edited.start = step([(0, 165), (1.05, 159), (1.45, 153), (1.85, 147)])
        edited.selected = pulse(0.45)
        let row = HelpSegmentPanel(
            frame: CGRect(x: 40, y: 124, width: 280, height: 30),
            visible: step([(0, 1), (0.45, 0), (2.8, 1)]),
            items: [
                HelpSegmentPanelItem(.number, at: point(96, 139), value: startValue),
                HelpSegmentPanelItem(.number, at: point(156, 139), value: HelpKeyframes(264))
            ]
        )
        let window = HelpSegmentPanel(
            frame: lowerPanel,
            visible: pulse(0.45, 2.8),
            items: [
                HelpSegmentPanelItem(.number, at: point(96, 136), highlighted: pulse(1.0, 2.6), value: startValue),
                HelpSegmentPanelItem(.number, at: point(176, 136), value: HelpKeyframes(264)),
                HelpSegmentPanelItem(.number, at: point(256, 136), value: step([(0, 114), (1.05, 118), (1.45, 122), (1.85, 126)])),
                HelpSegmentPanelItem(.glyph("−"), at: point(80, 172), highlighted: step([(0, 0), (1.0, 1), (1.15, 0), (1.4, 1), (1.55, 0), (1.8, 1), (1.95, 0)])),
                HelpSegmentPanelItem(.glyph("+"), at: point(118, 172)),
                HelpSegmentPanelItem(.toggle, at: point(176, 172)),
                HelpSegmentPanelItem(.toggle, at: point(220, 172)),
                HelpSegmentPanelItem(.symbol("checkmark"), at: point(292, 172), highlighted: pulse(2.6))
            ]
        )
        let scene = HelpSegmentScene(blocks: [backgroundClip, subtitle(50, 150), edited], panels: [row, window], usesLowerArea: true)
        return make("guide-04-03-edit-time", scene, phases: [0, 0.5, 2.55, 3.9], touch: touch)
    }

    /// guide-04-04: select a subtitle, drag its start arrow, then drag the
    /// diamond the two touching subtitles share; the outer edge stays.
    private static func subtitleResize() -> HelpGestureSpec {
        let y = subtitleY
        let selectAt: TimeInterval = 0.35
        let arrowDown: TimeInterval = 0.95
        let arrowUp: TimeInterval = 2.25
        let diamondDown: TimeInterval = 2.6
        let diamondUp: TimeInterval = 3.95
        let startFrom: CGFloat = 70
        let startTo: CGFloat = 44
        let shared: CGFloat = 176
        let sharedTo: CGFloat = 218
        let outer: CGFloat = 306
        let shown = pulse(selectAt)
        let start = line([(0, startFrom), (arrowDown, startFrom), (arrowUp - 0.15, startTo)])
        let boundary = line([(0, shared), (diamondDown, shared), (diamondUp - 0.15, sharedTo)])
        var first = HelpSegmentBlock(track: .subtitle, start: start, end: boundary)
        first.selected = shown
        let scene = HelpSegmentScene(
            blocks: [backgroundClip, first, HelpSegmentBlock(track: .subtitle, start: boundary, end: k(outer))],
            handles: [
                HelpSegmentHandle(kind: .arrowStart, track: .subtitle, x: start, visible: shown, active: pulse(arrowDown, arrowUp)),
                HelpSegmentHandle(kind: .diamond, track: .subtitle, x: boundary, visible: shown, active: pulse(diamondDown, diamondUp))
            ]
        )
        var touch = Touch()
        touch.tap(point(124, y), 0.2)
        touch.drag(point(startFrom + 7, y), point(startTo + 7, y), down: arrowDown - 0.1, moveEnd: arrowUp - 0.15, up: arrowUp)
        touch.drag(point(shared, y), point(sharedTo, y), down: diamondDown - 0.1, moveEnd: diamondUp - 0.15, up: diamondUp)
        return make("guide-04-04-resize", scene, phases: [0, 0.75, 2.4, 4.1, 5.2], touch: touch)
    }

    /// guide-04-05: hold until it lifts, drag past a neighbour that slides into
    /// the space, let go to apply the order; the length stays.
    private static func subtitleMove() -> HelpGestureSpec {
        var touch = Touch()
        touch.contacts.append(HelpGestureContact(slot: 0, down: 0.3, up: 2.2, path: [
            waypoint(0.9, 85, subtitleY), waypoint(2.0, 165, subtitleY)
        ]))
        var moved = HelpSegmentBlock(
            track: .subtitle,
            start: line([(0, 50), (0.9, 50), (2.0, 130), (2.2, 130), (2.4, 120)]),
            end: line([(0, 120), (0.9, 120), (2.0, 200), (2.2, 200), (2.4, 190)])
        )
        moved.lift = line([(0, 0), (0.7, 0), (0.8, 1), (2.2, 1), (2.4, 0)])
        moved.selected = pulse(0.7)
        let passed = HelpSegmentBlock(
            track: .subtitle,
            start: line([(0, 130), (1.3, 130), (1.6, 50)]),
            end: line([(0, 190), (1.3, 190), (1.6, 110)])
        )
        let scene = HelpSegmentScene(blocks: [backgroundClip, passed, subtitle(270, 340), moved])
        return make("guide-04-05-move-reorder", scene, phases: [0, 0.8, 2.2, 3.4], touch: touch)
    }

    /// guide-04-06: hold the scissors to switch to subtitle scissors, tap, move
    /// the text split point in the window, OK: two subtitles meet at the playhead.
    private static func subtitleSplit() -> HelpGestureSpec {
        let playhead: CGFloat = 215
        var touch = Touch()
        touch.hold(point(Tool.scissors, widgetY), down: 0.2, seconds: K.buttonToggleHold, up: 0.85)
        touch.tap(point(Tool.scissors, widgetY), 1.3)
        touch.tap(point(140, 148), 1.9)
        touch.tap(point(140, 148), 2.25)
        touch.tap(point(292, 172), 2.9)
        var whole = subtitle(150, 290)
        whole.end = step([(0, 290), (3.0, Double(playhead))])
        whole.selected = pulse(1.4, 3.0)
        var second = subtitle(playhead, 290)
        second.opacity = pulse(3.0)
        let scene = HelpSegmentScene(
            blocks: [backgroundClip, subtitle(40, 140), whole, second],
            markers: [
                HelpSegmentMarker(track: .subtitle, x: k(playhead), visible: pulse(3.0), symbol: "scissors"),
                HelpSegmentMarker(track: .subtitle, x: step([(0, 205), (1.95, 216), (2.3, 227)]), visible: pulse(1.45, 3.0), symbol: "character.cursor.ibeam")
            ],
            panels: [
                toolRow([
                    (.symbol("scissors"), Tool.scissors, pulse(0.2, 1.45)),
                    (.symbol("eraser"), Tool.eraser, HelpKeyframes(0)),
                    (.symbol("pencil"), Tool.pencil, HelpKeyframes(0))
                ]),
                HelpSegmentPanel(
                    frame: CGRect(x: 96, y: 120, width: 48, height: 26), visible: pulse(0.85, 1.45),
                    items: [HelpSegmentPanelItem(.symbol("captions.bubble"), at: point(120, 133))]
                ),
                HelpSegmentPanel(
                    frame: lowerPanel, visible: pulse(1.45, 3.0),
                    items: [
                        HelpSegmentPanelItem(.glyph("<"), at: point(100, 148)),
                        HelpSegmentPanelItem(.glyph(">"), at: point(140, 148), highlighted: step([(0, 0), (1.9, 1), (2.05, 0), (2.25, 1), (2.4, 0)])),
                        HelpSegmentPanelItem(.symbol("checkmark"), at: point(292, 172), highlighted: pulse(2.9))
                    ]
                )
            ],
            showsWidget: true
        )
        return make("guide-04-06-split", scene, phases: [0, 0.95, 1.6, 2.8, 4.3], touch: touch, playhead: [(0, Double(playhead))])
    }

    /// guide-04-09: drag an arrow handle onto the neighbour; the popup offers
    /// Merge 1, Merge N, Overwrite and Delete; nothing changes until a choice.
    private static func subtitleMerge() -> HelpGestureSpec {
        var touch = Touch()
        touch.drag(point(143, subtitleY), point(212, subtitleY), down: 0.4, moveEnd: 1.4, up: 1.6)
        touch.tap(point(110, 155), 2.5)
        var first = subtitle(50, 150)
        first.selected = HelpKeyframes(1)
        first.end = line([(0, 150), (2.6, 150), (2.9, 290)])
        var second = subtitle(170, 290)
        second.opacity = fadeOut(2.6, 2.9)
        var preview = HelpSegmentBlock(track: .subtitle, start: k(50), end: line([(0, 150), (0.5, 150), (1.4, 219)]))
        preview.style = .ghost
        preview.opacity = pulse(0.5, 1.6)
        let scene = HelpSegmentScene(
            blocks: [backgroundClip, second, first, preview],
            handles: [HelpSegmentHandle(kind: .arrowEnd, track: .subtitle, x: k(150), visible: pulse(0, 1.6), active: pulse(0.4, 1.6))],
            panels: [HelpSegmentPanel(
                frame: CGRect(x: 80, y: 128, width: 200, height: 54), visible: pulse(1.7, 2.85),
                items: [
                    HelpSegmentPanelItem(.glyph("1"), at: point(110, 155), highlighted: pulse(2.5)),
                    HelpSegmentPanelItem(.glyph("N"), at: point(156, 155)),
                    HelpSegmentPanelItem(.symbol("square.on.square"), at: point(202, 155)),
                    HelpSegmentPanelItem(.symbol("trash"), at: point(248, 155), isDestructive: true)
                ]
            )],
            usesLowerArea: true
        )
        return make("guide-04-09-merge-overwrite", scene, phases: [0, 1.65, 2.45, 3.7], touch: touch)
    }

    /// guide-04-07: the eraser deletes the subtitle at the playhead; one undo brings it back.
    private static func subtitleDelete() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(Tool.eraser, widgetY), 0.5)
        touch.tap(point(Tool.undo, widgetY), 1.9)
        var erased = subtitle(165, 290)
        erased.opacity = line([(0, 1), (0.6, 1), (0.9, 0), (2.0, 0), (2.3, 1)])
        let scene = HelpSegmentScene(
            blocks: [backgroundClip, subtitle(50, 150), erased],
            panels: [toolRow([
                (.symbol("scissors"), Tool.scissors, HelpKeyframes(0)),
                (.symbol("eraser"), Tool.eraser, pulse(0.5, 0.75)),
                (.symbol("pencil"), Tool.pencil, HelpKeyframes(0)),
                (.symbol("arrow.uturn.backward"), Tool.undo, pulse(1.9, 2.15))
            ])],
            showsWidget: true
        )
        return make("guide-04-07-delete", scene, phases: [0, 0.6, 1.85, 3.2], touch: touch, playhead: [(0, 225)])
    }

    /// guide-04-08: the plus on a silent gap turns exactly that range into a subtitle.
    private static func subtitleSilenceRow() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(190, subtitleY), 0.6)
        var gap = HelpSegmentBlock(track: .subtitle, start: k(150), end: k(230))
        gap.style = .silence
        gap.opacity = fadeOut(0.75, 0.95)
        var added = HelpSegmentBlock(track: .subtitle, start: k(150), end: k(230))
        added.opacity = fadeIn(0.75, 0.95)
        added.selected = pulse(0.95)
        added.text = HelpKeyframes(0)
        let scene = HelpSegmentScene(blocks: [backgroundClip, subtitle(50, 150), gap, added, subtitle(230, 320)])
        return make("guide-04-08-silence-row", scene, phases: [0, 0.8, 2.6], touch: touch)
    }

    /// guide-04-10: the I button moves the nearest subtitle edge to the playhead.
    private static func subtitleAlignBoundary() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(Tool.align, widgetY), 0.7)
        var moved = subtitle(206, 300)
        moved.start = line([(0, 206), (0.8, 206), (1.0, 190)])
        let scene = HelpSegmentScene(
            blocks: [backgroundClip, subtitle(50, 150), moved],
            markers: [HelpSegmentMarker(track: .subtitle, x: k(190), visible: pulse(1.0, 1.8))],
            panels: [toolRow([
                (.symbol("scissors"), Tool.scissors, HelpKeyframes(0)),
                (.symbol("eraser"), Tool.eraser, HelpKeyframes(0)),
                (.symbol("pencil"), Tool.pencil, HelpKeyframes(0)),
                (.glyph("I"), Tool.align, pulse(0.7, 0.95))
            ])],
            showsWidget: true
        )
        return make("guide-04-10-align-boundary", scene, phases: [0, 0.8, 2.6], touch: touch, playhead: [(0, 190)])
    }

    /// guide-07-07: with Subtitle Auto Snap on, Cut Analysis finds cuts and the
    /// subtitle edges near them align onto them.
    private static func subtitleAlignCuts() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(290, 138), 0.5)
        touch.tap(point(290, 172), 1.3)
        let found = pulse(1.8)
        var whole = backgroundClip
        whole.opacity = step([(0, 1), (1.8, 0)])
        var pieces: [HelpSegmentBlock] = []
        for (start, end) in [(clipStart, CGFloat(150)), (150, 255), (255, clipEnd)] {
            var piece = HelpSegmentBlock(track: .clip, start: k(start), end: k(end))
            piece.opacity = found
            pieces.append(piece)
        }
        let first = HelpSegmentBlock(track: .subtitle, start: k(50), end: line([(0, 144), (2.3, 144), (2.6, 150)]))
        let second = HelpSegmentBlock(track: .subtitle, start: k(160), end: line([(0, 249), (2.3, 249), (2.6, 255)]))
        let third = HelpSegmentBlock(track: .subtitle, start: line([(0, 262), (2.3, 262), (2.6, 255)]), end: k(338))
        let scene = HelpSegmentScene(
            blocks: [whole] + pieces + [first, second, third],
            markers: [CGFloat(150), 255].map { HelpSegmentMarker(track: .clip, x: k($0), visible: found) },
            panels: [HelpSegmentPanel(
                frame: lowerPanel, visible: HelpKeyframes(1),
                items: [
                    HelpSegmentPanelItem(.symbol("scissors"), at: point(80, 138)),
                    HelpSegmentPanelItem(.toggle, at: point(290, 138), value: pulse(0.6)),
                    HelpSegmentPanelItem(.symbol("play.fill"), at: point(290, 172), highlighted: pulse(1.3, 1.8))
                ]
            )],
            usesLowerArea: true
        )
        return make("guide-07-07-align-cuts", scene, phases: [0, 0.9, 2.1, 3.8], touch: touch)
    }

    // MARK: Clips

    private static func clip(_ start: CGFloat, _ end: CGFloat, _ label: String) -> HelpSegmentBlock {
        var block = HelpSegmentBlock(track: .clip, start: k(start), end: k(end))
        block.label = label
        return block
    }

    /// guide-07-01: a tap selects the clip, shows its trim arrows and moves the playhead there.
    private static func clipSelect() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(270, clipY), 0.4)
        var second = clip(190, clipEnd, "2")
        second.selected = pulse(0.5)
        let scene = HelpSegmentScene(
            blocks: [clip(clipStart, 190, "1"), second, subtitle(60, 170), subtitle(205, 320)],
            handles: [
                HelpSegmentHandle(kind: .arrowStart, track: .clip, x: k(190), visible: pulse(0.5)),
                HelpSegmentHandle(kind: .arrowEnd, track: .clip, x: k(clipEnd), visible: pulse(0.5))
            ]
        )
        return make("guide-07-01-select-clip", scene, phases: [0, 0.55, 2.6], touch: touch, playhead: [(0, 100), (0.5, 100), (0.55, 270)])
    }

    /// guide-07-02: a two-finger swipe up stops halfway; lifting splits the clip at the playhead.
    private static func clipSplit() -> HelpGestureSpec {
        let playhead: CGFloat = 200
        var touch = Touch()
        touch.drag(slot: 0, point(182, 182), point(182, 134), down: 0.4, moveEnd: 1.2, up: 1.6)
        touch.drag(slot: 1, point(222, 182), point(222, 134), down: 0.4, moveEnd: 1.2, up: 1.6)
        var whole = backgroundClip
        whole.opacity = step([(0, 1), (1.6, 0)])
        var left = HelpSegmentBlock(track: .clip, start: k(clipStart), end: k(playhead))
        left.opacity = pulse(1.6)
        var right = HelpSegmentBlock(track: .clip, start: k(playhead), end: k(clipEnd))
        right.opacity = pulse(1.6)
        let scene = HelpSegmentScene(
            blocks: [whole, left, right, subtitle(60, 170), subtitle(220, 320)],
            markers: [HelpSegmentMarker(track: .clip, x: k(playhead), visible: pulse(1.15), symbol: "scissors")],
            showsWidget: true
        )
        return make("guide-07-02-split-clip", scene, phases: [0, 1.15, 1.6, 3.0], touch: touch, playhead: [(0, Double(playhead))])
    }

    /// guide-07-03: swipe up to the halfway stop, push past it and lift: the cut disappears.
    private static func clipMerge() -> HelpGestureSpec {
        let cut: CGFloat = 200
        var touch = Touch()
        touch.contacts.append(HelpGestureContact(slot: 0, down: 0.3, up: 2.0, path: [
            waypoint(0.4, 182, 184), waypoint(1.0, 182, 140), waypoint(1.3, 182, 140), waypoint(1.8, 182, 124)
        ]))
        touch.contacts.append(HelpGestureContact(slot: 1, down: 0.3, up: 2.0, path: [
            waypoint(0.4, 222, 184), waypoint(1.0, 222, 140), waypoint(1.3, 222, 140), waypoint(1.8, 222, 124)
        ]))
        var left = HelpSegmentBlock(track: .clip, start: k(clipStart), end: line([(0, Double(cut)), (2.0, Double(cut)), (2.3, Double(clipEnd))]))
        left.label = "1"
        var right = clip(cut, clipEnd, "2")
        right.opacity = fadeOut(2.0, 2.2)
        let scene = HelpSegmentScene(
            blocks: [right, left, subtitle(60, 170), subtitle(220, 320)],
            markers: [
                HelpSegmentMarker(track: .clip, x: k(cut), visible: pulse(0, 2.0), symbol: nil),
                HelpSegmentMarker(track: .clip, x: k(cut), visible: pulse(1.5, 2.0), symbol: "arrow.triangle.merge")
            ],
            showsWidget: true
        )
        return make("guide-07-03-merge-clips", scene, phases: [0, 1.1, 2.0, 3.3], touch: touch, playhead: [(0, Double(cut))])
    }

    /// guide-07-04: drag a trim arrow; a ghost edge previews and the trim applies on lift.
    private static func clipTrim() -> HelpGestureSpec {
        var touch = Touch()
        touch.drag(point(197, clipY), point(237, clipY), down: 0.5, moveEnd: 1.5, up: 1.7)
        var trimmed = clip(190, clipEnd, "2")
        trimmed.selected = HelpKeyframes(1)
        trimmed.end = step([(0, Double(clipEnd)), (1.7, Double(clipEnd - 40))])
        var preview = HelpSegmentBlock(track: .clip, start: line([(0, 190), (0.6, 190), (1.5, 230)]), end: k(clipEnd))
        preview.style = .ghost
        preview.opacity = pulse(0.6, 1.7)
        let scene = HelpSegmentScene(
            blocks: [clip(clipStart, 190, "1"), trimmed, preview, subtitle(60, 170), subtitle(205, 300)],
            handles: [
                HelpSegmentHandle(kind: .arrowStart, track: .clip, x: line([(0, 190), (0.6, 190), (1.5, 230), (1.7, 230), (1.71, 190)]), visible: HelpKeyframes(1), active: pulse(0.5, 1.7)),
                HelpSegmentHandle(kind: .arrowEnd, track: .clip, x: step([(0, Double(clipEnd)), (1.7, Double(clipEnd - 40))]), visible: HelpKeyframes(1))
            ]
        )
        return make("guide-07-04-trim-clip", scene, phases: [0, 0.5, 1.7, 3.0], touch: touch)
    }

    /// guide-07-05: Clip Edit lists the clips in the widget; hold and drag a
    /// clip, then OK applies the new order.
    private static func clipReorder() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(Tool.clipEdit, widgetY), 0.4)
        touch.contacts.append(HelpGestureContact(slot: 0, down: 1.0, up: 2.2, path: [
            waypoint(1.3, 136, widgetY), waypoint(2.1, 256, widgetY)
        ]))
        touch.tap(point(306, widgetY), 2.6)
        let apply: TimeInterval = 2.7
        let applied: TimeInterval = 3.0
        let one = HelpSegmentBlock(track: .clip, start: line([(0, 36), (apply, 36), (applied, 244)]), end: line([(0, 140), (apply, 140), (applied, 348)]), label: "1")
        let two = HelpSegmentBlock(track: .clip, start: line([(0, 140), (apply, 140), (applied, 36)]), end: line([(0, 250), (apply, 250), (applied, 146)]), label: "2")
        let three = HelpSegmentBlock(track: .clip, start: line([(0, 250), (apply, 250), (applied, 146)]), end: line([(0, 348), (apply, 348), (applied, 244)]), label: "3")
        let list = HelpSegmentPanel(
            frame: CGRect(x: 96, y: 124, width: 236, height: 62), visible: pulse(0.55, 2.8),
            items: [
                HelpSegmentPanelItem(.glyph("1"), at: point(136, widgetY), x: line([(0, 136), (1.3, 136), (2.1, 256)]), highlighted: pulse(1.0, 2.2)),
                HelpSegmentPanelItem(.glyph("2"), at: point(196, widgetY), x: line([(0, 196), (1.5, 196), (1.7, 136)])),
                HelpSegmentPanelItem(.glyph("3"), at: point(256, widgetY), x: line([(0, 256), (1.85, 256), (2.05, 196)])),
                HelpSegmentPanelItem(.symbol("checkmark"), at: point(306, widgetY), highlighted: pulse(2.6))
            ]
        )
        let scene = HelpSegmentScene(
            blocks: [one, two, three, subtitle(60, 170), subtitle(220, 320)],
            panels: [
                toolRow([(.symbol("rectangle.stack"), Tool.clipEdit, pulse(0.4, 2.8))]),
                list
            ],
            showsWidget: true
        )
        return make("guide-07-05-reorder", scene, phases: [0, 0.6, 2.5, 4.0], touch: touch)
    }

    /// guide-07-06: the square under a cut opens Clip Transition; Apply turns the
    /// cut into a dimmed segment with a bowtie.
    private static func clipDissolve() -> HelpGestureSpec {
        let cut: CGFloat = 200
        var touch = Touch()
        touch.tap(point(cut, 62), 0.5)
        touch.tap(point(90, 138), 1.2)
        touch.tap(point(292, 172), 2.0)
        var transition = HelpSegmentBlock(track: .clip, start: k(cut - 18), end: k(cut + 18))
        transition.style = .transition
        transition.opacity = pulse(2.1)
        let scene = HelpSegmentScene(
            blocks: [clip(clipStart, cut, "1"), clip(cut, clipEnd, "2"), transition, subtitle(60, 170), subtitle(220, 320)],
            panels: [
                HelpSegmentPanel(
                    frame: CGRect(x: cut - 14, y: 48, width: 28, height: 28), visible: pulse(0, 2.1), hasChrome: false,
                    items: [HelpSegmentPanelItem(.symbol("square"), at: point(cut, 62), highlighted: pulse(0.5, 0.7))]
                ),
                HelpSegmentPanel(
                    frame: lowerPanel, visible: pulse(0.65, 2.15),
                    items: [
                        HelpSegmentPanelItem(.symbol("circle.lefthalf.filled"), at: point(90, 138), highlighted: pulse(1.2)),
                        HelpSegmentPanelItem(.symbol("square.fill"), at: point(130, 138)),
                        HelpSegmentPanelItem(.symbol("arrow.right.square"), at: point(170, 138)),
                        HelpSegmentPanelItem(.symbol("circle.dashed"), at: point(210, 138)),
                        HelpSegmentPanelItem(.symbol("timer"), at: point(90, 172)),
                        HelpSegmentPanelItem(.number, at: point(130, 172), value: HelpKeyframes(30)),
                        HelpSegmentPanelItem(.symbol("checkmark"), at: point(292, 172), highlighted: pulse(2.0))
                    ]
                )
            ],
            usesLowerArea: true
        )
        return make("guide-07-06-dissolve", scene, phases: [0, 0.7, 1.95, 3.4], touch: touch)
    }

    /// Hidden clips (FEAT-027): the clip eraser hides a clip, the drawn timeline
    /// closes over it and a chip marks the join; one tap on the chip restores it.
    private static func clipHiddenRestore() -> HelpGestureSpec {
        let join: CGFloat = 140
        let width: CGFloat = 110
        var touch = Touch()
        touch.tap(point(Tool.eraser, widgetY), 0.5)
        touch.tap(point(join, 20), 2.0)
        var hidden = clip(join, join + width, "2")
        hidden.opacity = line([(0, 1), (0.6, 1), (0.8, 0), (2.1, 0), (2.4, 1)])
        let following = HelpSegmentBlock(
            track: .clip,
            start: line([(0, Double(join + width)), (0.8, Double(join + width)), (1.1, Double(join)), (2.1, Double(join)), (2.4, Double(join + width))]),
            end: line([(0, Double(clipEnd)), (0.8, Double(clipEnd)), (1.1, Double(clipEnd - width)), (2.1, Double(clipEnd - width)), (2.4, Double(clipEnd))]),
            label: "3"
        )
        let scene = HelpSegmentScene(
            blocks: [clip(clipStart, join, "1"), hidden, following],
            panels: [
                toolRow([
                    (.symbol("scissors"), Tool.scissors, HelpKeyframes(0)),
                    (.symbol("eraser"), Tool.eraser, pulse(0.5, 0.75))
                ]),
                HelpSegmentPanel(
                    frame: CGRect(x: join - 14, y: 6, width: 28, height: 28), visible: pulse(1.1, 2.1), hasChrome: false,
                    items: [HelpSegmentPanelItem(.symbol("eye.slash"), at: point(join, 20), highlighted: pulse(2.0, 2.1))]
                )
            ],
            showsWidget: true
        )
        return make(HelpFocusedPage.hiddenClipRestoreID, scene, phases: [0, 0.6, 1.95, 3.4], touch: touch, playhead: [(0, 195)])
    }

    /// guide-07-08: Split Silence into Cuts makes the VAD silence editable cuts;
    /// Auto-Delete removes them and the clips close up.
    private static func clipSilenceCuts() -> HelpGestureSpec {
        var touch = Touch()
        touch.tap(point(290, 138), 0.5)
        touch.tap(point(290, 172), 2.0)
        let split: TimeInterval = 1.0
        let removeFrom: TimeInterval = 2.4
        let removed: TimeInterval = 2.7
        var whole = backgroundClip
        whole.opacity = step([(0, 1), (split, 0)])
        func piece(_ start: HelpKeyframes, _ end: HelpKeyframes, silent: Bool) -> HelpSegmentBlock {
            var block = HelpSegmentBlock(track: .clip, start: start, end: end)
            block.opacity = silent
                ? line([(0, 0), (split, 0), (split + 0.05, 0.4), (removeFrom, 0.4), (removed, 0)])
                : pulse(split)
            return block
        }
        let blocks = [
            whole,
            piece(k(clipStart), k(120), silent: false),
            piece(k(120), k(160), silent: true),
            piece(line([(0, 160), (removeFrom, 160), (removed, 120)]), line([(0, 240), (removeFrom, 240), (removed, 200)]), silent: false),
            piece(k(240), k(270), silent: true),
            piece(line([(0, 270), (removeFrom, 270), (removed, 200)]), line([(0, 348), (removeFrom, 348), (removed, 278)]), silent: false)
        ]
        let edges = [CGFloat(120), 160, 240, 270].map {
            HelpSegmentMarker(track: .clip, x: k($0), visible: pulse(split, removeFrom))
        }
        let scene = HelpSegmentScene(
            blocks: blocks,
            markers: edges,
            panels: [HelpSegmentPanel(
                frame: lowerPanel, visible: HelpKeyframes(1),
                items: [
                    HelpSegmentPanelItem(.symbol("scissors"), at: point(80, 138)),
                    HelpSegmentPanelItem(.toggle, at: point(290, 138), value: pulse(0.6)),
                    HelpSegmentPanelItem(.symbol("trash"), at: point(80, 172), isDestructive: true),
                    HelpSegmentPanelItem(.toggle, at: point(290, 172), value: pulse(2.1))
                ]
            )],
            usesLowerArea: true
        )
        return make("guide-07-08-silence-cuts", scene, phases: [0, 1.2, 2.3, 3.8], touch: touch)
    }
}
