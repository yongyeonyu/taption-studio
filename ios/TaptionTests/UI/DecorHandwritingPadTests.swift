import AVFoundation
import FinalierDecorKit
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// HWDONE1213 / HWPAD1213 / HWFX1213 / EMOCAT1213 (owner 2026-12-13).
@MainActor
struct DecorHandwritingPadTests {
    /// Owner: tapping ✓ on the handwriting screen also played or paused the
    /// video behind it. The stage's window recognizers claim any touch that no
    /// exclusion covers; every point of the handwriting screen must be covered,
    /// the ✓ corner included.
    @Test func theHandwritingScreenShieldsTheVideoStageEverywhere() async throws {
        let size = CGSize(width: 1_180, height: 820)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previousKey = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        let host = UIHostingController(rootView: DecorHandwritingSheet(onDone: { _ in }, onCancel: {}))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previousKey?.makeKey() }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))

        // ✓ sits in the top-right corner of the screen.
        let doneCorner = CGPoint(
            x: size.width - 24 - TaptionControlMetrics.minimumTouchTargetHeight / 2,
            y: host.view.safeAreaInsets.top + 14 + TaptionControlMetrics.minimumTouchTargetHeight / 2)
        for point in [doneCorner, CGPoint(x: size.width / 2, y: size.height / 2), CGPoint(x: 30, y: size.height - 30)] {
            #expect(VideoSurfaceControlExclusionRegistry.contains(point, in: window), "\(point)")
        }
    }

    @Test func trackpadHandwritingPlacesDoneAndCancelDirectlyAbovePadLeavingUpperAreaClear() async throws {
        final class FrameBox {
            var frames: [String: CGRect] = [:]
        }
        struct ProbeWrapper: View {
            let owner: DecorCoordinator
            let trackpadFrame: CGRect
            let box: FrameBox
            var body: some View {
                DecorHandwritingSheet(
                    onDone: { _ in },
                    onCancel: {},
                    previewOwner: owner,
                    trackpadFrame: trackpadFrame
                )
                .onPreferenceChange(DecorHandwritingControlFramePreferenceKey.self) { next in
                    box.frames.merge(next, uniquingKeysWith: { _, new in new })
                }
            }
        }

        let size = CGSize(width: 1_366, height: 1_024)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previousKey = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        let owner = DecorCoordinator()
        let box = FrameBox()
        let trackpadFrame = CGRect(x: 0, y: 725, width: 1_366, height: 235)
        let host = UIHostingController(rootView: ProbeWrapper(owner: owner, trackpadFrame: trackpadFrame, box: box))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previousKey?.makeKey() }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(200))

        func findCanvas(in view: UIView) -> DecorHandwritingCanvasUIView? {
            if let canvas = view as? DecorHandwritingCanvasUIView { return canvas }
            for sub in view.subviews {
                if let found = findCanvas(in: sub) { return found }
            }
            return nil
        }

        let canvas = try #require(findCanvas(in: host.view))
        let padFrame = canvas.convert(canvas.bounds, to: window)
        let doneFrame = try #require(box.frames["done"])
        let cancelFrame = try #require(box.frames["cancel"])

        #expect(window.bounds.contains(doneFrame))
        #expect(window.bounds.contains(cancelFrame))
        #expect(doneFrame.maxY <= padFrame.minY + 1)
        #expect(doneFrame.minY >= padFrame.minY - 130)
        #expect(cancelFrame.maxY <= padFrame.minY + 1)
        #expect(cancelFrame.minY >= padFrame.minY - 130)
        #expect(doneFrame.minX > cancelFrame.maxX)
        #expect(doneFrame.maxX >= window.bounds.width - 40)
        #expect(VideoSurfaceControlExclusionRegistry.contains(CGPoint(x: doneFrame.midX, y: doneFrame.midY), in: window))
    }

    @Test func trackpadDockSitsDirectlyAbovePadAcrossIPadAndIPhoneSizes() {
        let cases: [(CGSize, CGRect?)] = [
            (CGSize(width: 1_366, height: 1_024), CGRect(x: 0, y: 725, width: 1_366, height: 235)),
            (CGSize(width: 390, height: 844), nil),
            (CGSize(width: 844, height: 390), nil),
        ]
        for (size, measured) in cases {
            let container = CGRect(origin: .zero, size: size)
            let pad = DecorHandwritingPadLayout.trackpad(measured: measured, container: container)
            let dock = DecorHandwritingPadLayout.trackpadDockFrame(pad: pad, containerSize: size)
            #expect(dock.height == DecorHandwritingPadLayout.trackpadDockHeight)
            #expect(dock.width == size.width - 12)
            #expect(dock.minY >= 0)
            #expect(dock.maxY == pad.minY - DecorHandwritingPadLayout.trackpadDockPadGap)
            #expect(container.contains(dock))
        }
    }

    @Test func trackpadUsesTheMeasuredWidgetInsideAnOffsetWindow() {
        let container = CGRect(x: 90, y: 120, width: 1024, height: 768)
        let widget = CGRect(x: 170, y: 670, width: 680, height: 152)
        let pad = DecorHandwritingPadLayout.trackpad(measured: widget, container: container)
        #expect(pad == CGRect(x: 80, y: 550, width: 680, height: 152))
        for size in [CGSize(width: 390, height: 844), CGSize(width: 844, height: 390)] {
            let window = CGRect(origin: .zero, size: size)
            let fallback = DecorHandwritingPadLayout.trackpad(measured: nil, container: window)
            #expect(window.contains(fallback))
            #expect(fallback.minY >= 112)
            #expect(fallback.maxY == size.height - 6)
        }
    }

    @Test func trackpadPreviewStaysOutsideTheDocumentAndClearsOnLoad() throws {
        let owner = DecorCoordinator()
        let pad = DecorHandwritingCanvasUIView(frame: CGRect(x: 0, y: 0, width: 760, height: 128))
        pad.previewOwner = owner
        owner.handwritingPad = pad
        pad.setStrokes([.init(tool: .pen, colorHex: "#FFFFFF", width: 4, samples: [
            .init(x: 14, y: 30, time: 0, force: 1), .init(x: 120, y: 84, time: 0.4, force: 1)])])
        let preview = try #require(owner.handwritingPad?.previewItem(at: 50))
        #expect(preview.isActive(atFrame: 50))
        #expect(!preview.isActive(atFrame: 51))
        #expect(owner.document.isEmpty)
        #expect(!owner.hasUnsavedChanges)
        owner.load(.init())
        #expect(owner.handwritingPad == nil)
        #expect(owner.presentedDocument.isEmpty)
    }

    // MARK: Pad layout

    @Test func handwritingStartsWithCloserCells() {
        let size = CGSize(width: 900, height: 200)
        let row = DecorHandwritingPadLayout.metrics(viewport: size)
        let grid = DecorHandwritingPadLayout.gridMetrics(viewport: size, columns: 6, rows: 2)
        #expect(abs(row.gap / row.cell - 0.04) < 0.00001)
        #expect(abs(grid.gap / grid.cell - 0.04) < 0.00001)
    }


    @Test func handwritingSpacingChangesHorizontalPitchOnlyAndClamps() {
        let size = CGSize(width: 1200, height: 180)
        for percent in [-1, 0, 4, 12, 30, 31] {
            let ratio = CGFloat(min(30, max(0, percent))) / 100
            let row = DecorHandwritingPadLayout.metrics(viewport: size, gapPercent: percent)
            let grid = DecorHandwritingPadLayout.gridMetrics(
                viewport: size, columns: 4, rows: 2, gapPercent: percent)
            let first = DecorHandwritingPadLayout.gridCellRect(row: 0, column: 0, grid)
            let next = DecorHandwritingPadLayout.gridCellRect(row: 0, column: 1, grid)
            let below = DecorHandwritingPadLayout.gridCellRect(row: 1, column: 0, grid)
            #expect(abs(row.gap - row.cell * ratio) < 0.00001)
            #expect(abs(next.minX - first.maxX - grid.cell * ratio) < 0.00001)
            #expect(abs(below.minY - first.maxY - grid.cell * 0.12) < 0.00001)
            #expect(abs(DecorHandwritingPadLayout.gridFrameWidth(grid) - grid.cell * (4 + 3 * ratio)) < 0.00001)
        }
    }

    @Test func cellsAreSquaresInARowAndSixFillTheVideoWidth() {
        let metrics = DecorHandwritingPadLayout.metrics(viewport: CGSize(width: 1_000, height: 400))
        let first = DecorHandwritingPadLayout.cellRect(0, metrics)
        let second = DecorHandwritingPadLayout.cellRect(1, metrics)
        #expect(first.width == first.height)
        #expect(first.midY == 200)
        #expect(abs(second.minX - first.maxX - metrics.gap) < 0.00001)
        #expect(DecorHandwritingPadLayout.frameWidth(metrics) == 6 * metrics.pitch)
    }

    @Test func theRowGrowsTwoEmptyCellsPastTheInkAndScrollsNoFurther() {
        let viewport = CGSize(width: 1_000, height: 400)
        let metrics = DecorHandwritingPadLayout.metrics(viewport: viewport)
        let empty = DecorHandwritingPadLayout.cellCount(viewportWidth: viewport.width, inkMaxX: nil, metrics)
        #expect(DecorHandwritingPadLayout.contentWidth(
            cellCount: empty, viewportWidth: viewport.width, metrics) >= viewport.width)
        // Ink in the fifth cell: cells up to the seventh.
        let ink = DecorHandwritingPadLayout.cellRect(4, metrics).midX
        let count = DecorHandwritingPadLayout.cellCount(viewportWidth: viewport.width, inkMaxX: ink, metrics)
        #expect(count == max(empty, 7))
        let content = DecorHandwritingPadLayout.contentWidth(cellCount: count, viewportWidth: viewport.width, metrics)
        #expect(content > viewport.width)
        #expect(DecorHandwritingPadLayout.clampedOffset(
            10_000, contentWidth: content, viewportWidth: viewport.width) == content - viewport.width)
        #expect(DecorHandwritingPadLayout.clampedOffset(-5, contentWidth: content, viewportWidth: viewport.width) == 0)
        // A page step keeps the last cell in view.
        let step = DecorHandwritingPadLayout.pageStep(viewportWidth: viewport.width, metrics)
        #expect(step > 0 && step <= viewport.width - metrics.cell)
    }

    @Test func oneCharacterBecomesASixthOfTheVideoWidth() throws {
        let metrics = DecorHandwritingPadLayout.metrics(viewport: CGSize(width: 1_000, height: 400))
        let cell = DecorHandwritingPadLayout.cellRect(2, metrics)
        let stroke = DecorHandwritingCapture.RawStroke(
            tool: .pen, colorHex: "#FFFFFF", width: 1,
            samples: [
                .init(x: cell.minX, y: cell.minY, time: 0, force: 1),
                .init(x: cell.maxX, y: cell.maxY, time: 0.2, force: 1),
            ])
        let drawing = try #require(DecorHandwritingCapture.drawing(
            from: [stroke], frameWidth: DecorHandwritingPadLayout.frameWidth(metrics),
            playback: .asWritten, speed: 1.5))
        #expect(abs(drawing.widthFraction - (cell.width + 4) / DecorHandwritingPadLayout.frameWidth(metrics)) < 0.001)
        #expect(drawing.speed == 1.5)
        // Wider than the video: fitted to its width.
        let long = DecorHandwritingCapture.RawStroke(
            tool: .pen, colorHex: "#FFFFFF", width: 1,
            samples: [.init(x: 0, y: 0, time: 0, force: 1), .init(x: 9_000, y: 10, time: 1, force: 1)])
        let fitted = try #require(DecorHandwritingCapture.drawing(from: [long], frameWidth: 600, playback: .none))
        #expect(fitted.widthFraction == 1)
    }

    /// Strokes are kept in row coordinates: a stroke written after scrolling
    /// lands where it was written on the row, not at the left of the pad.
    @Test func aStrokeAfterScrollingIsStoredInRowCoordinates() {
        let canvas = DecorHandwritingCanvasUIView(frame: CGRect(x: 0, y: 0, width: 600, height: 300))
        canvas.contentWidth = 2_000
        canvas.setOffset(500, animated: false)
        #expect(canvas.offset == 500)
        canvas.setOffset(9_999, animated: false)
        #expect(canvas.offset == 1_400)
        #expect(canvas.gestureRecognizerShouldBegin(canvas.scrollRecognizer))
        #expect(!canvas.gestureRecognizerShouldBegin(UIPanGestureRecognizer()))
    }

    @Test func thePreviewLoopsTheReplayAndHoldsTheFinishedDrawing() {
        let drawing = DecorDrawing(
            strokes: [.init(points: [.init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: 1_000)])],
            playback: .asWritten)
        let replay = DecorDrawingPlayback.replayFrames(drawing, framesPerSecond: 30)
        #expect(DecorHandwritingPreview.frame(of: drawing, elapsed: 0) == 0)
        #expect(DecorHandwritingPreview.frame(of: drawing, elapsed: 0.5) == 15)
        let cycle = Double(replay + DecorHandwritingPreview.holdFrames) / 30
        #expect(DecorHandwritingPreview.frame(of: drawing, elapsed: cycle + 0.5) == 15)
        var still = drawing
        still.playback = .none
        #expect(DecorHandwritingPreview.frame(of: still, elapsed: 3) == 0)
    }

    // MARK: Writing effect (HWFX1213)

    @Test func aSlowerWritingEffectLengthensTheStickerSoTheWritingEnds() throws {
        let model = ContentViewModel(previewMode: true)
        let drawing = DecorDrawing(
            strokes: [.init(points: [.init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: 4_000)])],
            playback: .none)
        let id = model.addDecorItem(content: .drawing(drawing), startFrame: 0, frameCount: 90)
        let fps = model.decorFPS

        model.setDecorDrawingEffect(id, playback: .asWritten, speed: 0.75)

        let item = try #require(model.decor.document.items.first { $0.id == id })
        guard case .drawing(let stored) = item.content else { Issue.record("not a drawing"); return }
        #expect(stored.playback == .asWritten)
        #expect(stored.speed == 0.75)
        let replay = DecorDrawingPlayback.replayFrames(stored, framesPerSecond: fps)
        #expect(item.frameCount >= replay)

        // Turning it off keeps the length; it never shortens a sticker.
        let before = item.frameCount
        model.setDecorDrawingEffect(id, playback: .none, speed: 0.75)
        let after = try #require(model.decor.document.items.first { $0.id == id })
        #expect(after.frameCount == before)
    }

    // MARK: Add menu (EMOCAT1213)

    @Test func bubblesAreEditableOnlyInTextEffects() throws {
        #expect(!DecorEmojiPack.stickerCategories.contains(.bubbles))
        #expect(DecorEmojiPack.assets(in: .bubbles).isEmpty)
        #expect(DecorEmojiPack.speechArtwork.count == 49)
        #expect(Set(DecorEmojiPack.assets).isDisjoint(with: DecorEmojiPack.speechArtwork))
        let ids = Set(DecorEmojiPack.speechEffects.map(\.id))
        for key in DecorEmojiPack.speechArtwork {
            #expect(ids.contains("builtin.text.\(key)"))
        }
        for preset in DecorEmojiPack.speechEffects {
            guard case .text(let sticker) = preset.content else {
                Issue.record("Expected editable text")
                continue
            }
            #expect(sticker.captionBubble?.scalesPadding == true)
            if let asset = sticker.captionBubble?.studioAccent {
                #expect(DecorEmojiPack.assets.contains(asset))
            }
            let data = try JSONEncoder().encode(preset)
            #expect(try JSONDecoder().decode(DecorTemplate.self, from: data) == preset)
        }
    }

    @Test func everyBundledEmojiIsInExactlyOneCategory() {
        #expect(DecorEmojiPack.pack == "studio")
        #expect(DecorEmojiPack.Category.allCases.count == 43)
        for style in [DecorEmojiPack.Category.foil, .neon, .pixel] {
            let stickers = DecorEmojiPack.assets(in: style)
            #expect(stickers.count >= 30)
            #expect(stickers.allSatisfy { $0.hasPrefix(style.rawValue + "_") })
        }
        #expect(DecorEmojiPack.assets(in: .music).contains("playtime_vinyl"))
        #expect(DecorEmojiPack.assets(in: .meals).contains("cafe_ramen"))
        #expect(DecorEmojiPack.assets(in: .love).count >= 30)
        #expect(DecorEmojiPack.assets(in: .love).contains("love_pulse"))
        #expect(DecorEmojiPack.assets(in: .journey).contains("journey_car"))
        #expect(DecorEmojiPack.assets(in: .meals).contains("meals_rice"))
        for group in [DecorEmojiPack.Category.diary, .seasons, .cute, .fun, .sketch, .frames, .social, .weather, .party] {
            let drawings = DecorEmojiPack.assets(in: group)
            #expect(drawings.count >= 30)
            #expect(drawings.allSatisfy { $0.hasPrefix(group.rawValue + "_") })
        }
        #expect(DecorEmojiPack.assets(in: .letters).prefix(26).elementsEqual("abcdefghijklmnopqrstuvwxyz".map { "letters_\($0)" }))
        #expect(DecorEmojiPack.assets(in: .digits).prefix(10).elementsEqual("1234567890".map { "digits_\($0)" }))
        #expect(DecorEmojiPack.assets(in: .rating).prefix(5).elementsEqual((1...5).map { "rating_stars_\($0)" }))
        #expect(DecorEmojiPack.templates.map(\.id) == DecorEmojiPack.assets.map { "builtin.studio.\($0)" })
        let categorized = DecorEmojiPack.stickerCategories.flatMap { DecorEmojiPack.assets(in: $0) }
        #expect(categorized.count == Set(categorized).count)
        #expect(Set(categorized) == Set(DecorEmojiPack.assets))
        for category in DecorEmojiPack.stickerCategories {
            let assets = DecorEmojiPack.assets(in: category)
            #expect(assets.count >= 62, "\(category) has \(assets.count) stickers")
            #expect(assets.suffix(32).allSatisfy { $0.hasPrefix(category.rawValue + "_edition_") })
            let templates = DecorEmojiPack.templates(in: category)
            #expect(!assets.isEmpty)
            #expect(templates.count == assets.count)
            #expect(assets.first == category.glyphAsset)
            for (asset, template) in zip(assets, templates) {
                guard case .image(let sticker) = template.content else {
                    Issue.record("Expected a bundled illustration for \(asset)")
                    continue
                }
                #expect(sticker.source == .bundled(pack: "studio", asset: asset))
            }
        }
    }

    @Test func characterCombinationsStayOutOfOrdinaryThemes() {
        let all = Set(DecorEmojiPack.assets)
        let mixes = DecorEmojiPack.combinations
        #expect(mixes.count == 16)
        #expect(DecorEmojiPack.assets(in: .pals).starts(with: DecorEmojiPack.characters))
        #expect(!DecorEmojiPack.assets(in: .journey).contains("journey_edition_00"))
        #expect(DecorEmojiPack.assets(in: .lines).first == "lines_clean_00")
        for (index, row) in mixes.enumerated() {
            #expect(row.count == 30)
            for item in row {
                guard case .image(let image) = item.content,
                      case .bundled(let pack, let asset) = image.source else {
                    Issue.record("Mix must be an existing bundled image")
                    continue
                }
                #expect(pack == "studio")
                #expect(asset.hasSuffix(String(format: "_edition_%02d", index)))
                #expect(!all.contains(asset))
                #expect(item.id == "builtin.studio." + asset)
            }
        }
        #expect(Set(mixes.flatMap { $0 }.map(\.id)).count == 480)
    }

    @Test func regionalStickersAreSearchableAndPersistByPlaceID() throws {
        let all = DecorPlaces.matches(region: "", query: " ")
        #expect(DecorPlaces.regions.count == 18)
        #expect(all.count == 777)
        #expect(Set(all.map(\.template.id)).count == all.count)
        #expect(DecorPlaces.matches(region: "abroad", query: "").count == 155)
        #expect(DecorPlaces.matches(region: "jeju", query: "한라산").contains { $0.key == "kr_hallasan" })
        #expect(DecorPlaces.matches(region: "seoul", query: "한라산").isEmpty)
        let paris = try #require(DecorPlaces.matches(region: "", query: " paris ").first { $0.key == "intl_fr_paris" })
        #expect(DecorPlaces.matches(region: "abroad", query: "france").contains { $0.key == paris.key })
        #expect(paris.template.id == "builtin.studio.place_intl_fr_paris")
        let data = try JSONEncoder().encode(paris.template)
        #expect(try JSONDecoder().decode(DecorTemplate.self, from: data) == paris.template)
    }

    /// Previously saved stickers still use the original bundle identifiers.
    @Test func existingFluentStickerStillLoadsOutsideTheNewMenu() {
        let old = DecorImageProvider.shared.image(
            for: .bundled(pack: "fluent", asset: "red_heart"), elapsedFrames: 0, framesPerSecond: 30)
        #expect(old != nil)
        #expect(!DecorEmojiPack.assets.contains("red_heart"))
    }

    @Test func everyListedEmojiLoadsFromTheBundle() {
        let keys = DecorEmojiPack.assets + DecorEmojiPack.combinations.flatMap { row in
            row.map { String($0.id.dropFirst("builtin.studio.".count)) }
        }
        #expect(keys.count == 3789)
        let missing = keys.filter { asset in
            DecorImageProvider.shared.image(
                for: .bundled(pack: DecorEmojiPack.pack, asset: asset), elapsedFrames: 0, framesPerSecond: 30) == nil
        }
        #expect(missing.isEmpty, "\(missing)")
    }

    @Test func myStickersTabAppearsOnlyWithSavedStickers() {
        #expect(!DecorAddMenuTab.visibleTabs(hasMyStickers: false).contains(.mine))
        #expect(DecorAddMenuTab.visibleTabs(hasMyStickers: true).last == .mine)
        let tabs = DecorAddMenuTab.visibleTabs(hasMyStickers: false)
        #expect(DecorAddMenuTab.resolved(.mine, among: tabs) == .emoji)
        #expect(DecorAddMenuTab.resolved(.handwriting, among: tabs) == .handwriting)
    }

    // MARK: EMOHW1226 — Full M×N Grid, Preferences, 20 Writing SFX, Sync & Export Mix

    @Test func fullGridFitsAllRowsAndColumnsSimultaneouslyInsideViewport() {
        let viewports = [
            CGSize(width: 1_358, height: 420),
            CGSize(width: 382, height: 320),
        ]
        let configs = [(6, 1), (10, 2), (16, 4), (20, 5)]
        for viewport in viewports {
            let bounds = CGRect(origin: .zero, size: viewport)
            for (cols, rows) in configs {
                let gm = DecorHandwritingPadLayout.gridMetrics(viewport: viewport, columns: cols, rows: rows)
                #expect(gm.columns == cols)
                #expect(gm.rows == rows)
                for row in 0..<rows {
                    for col in 0..<cols {
                        let rect = DecorHandwritingPadLayout.gridCellRect(row: row, column: col, gm)
                        #expect(abs(rect.width - rect.height) < 0.001)
                        #expect(rect.minX >= 0 && rect.minY >= 0)
                        if gm.cell > 16 {
                            #expect(bounds.contains(rect.insetBy(dx: 0.5, dy: 0.5)))
                        }
                    }
                }
            }
        }
    }

    @Test func handwritingPreferencesPersistAndBuildBackdrop() throws {
        let suiteName = "taption.tests.hwprefs.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = DecorHandwritingPreferencesStore(userDefaults: defaults)
        #expect(store.gapPercent == 4)
        store.gapPercent = 0
        #expect(store.maxColumns == 6)
        #expect(store.maxRows == 1)
        #expect(store.backdrop == nil)
        #expect(store.soundEffectID == nil)

        store.maxColumns = 12
        store.maxRows = 3
        store.backdropStyle = .outline
        store.backdropColorHex = "#000000"
        store.backdropOpacity = 0.85
        store.backdropThickness = 40
        store.soundEffectID = "ballpoint_pen"

        let reloaded = DecorHandwritingPreferencesStore(userDefaults: defaults)
        #expect(reloaded.gapPercent == 0)
        #expect(reloaded.maxColumns == 12)
        #expect(reloaded.maxRows == 3)
        #expect(reloaded.backdrop?.style == .outline)
        #expect(reloaded.backdrop?.opacity == 0.85)
        #expect(reloaded.backdrop?.thickness == 40)
        #expect(reloaded.soundEffectID == "ballpoint_pen")
    }

    // MARK: HWSFX1226 — Real CC0 Curated SFX & Stroke-Synchronized Audio Engine

    @Test func allCuratedWritingSoundEffectsExistInAppBundleAndLegacyIDsResolve() throws {
        #expect(DecorHandwritingSoundCatalog.all.count == 7)
        #expect(Set(DecorHandwritingSoundCatalog.all.map(\.id)).count == 7)
        for preset in DecorHandwritingSoundCatalog.all {
            let url = try #require(DecorHandwritingSoundCatalog.audioURL(for: preset.id), Comment(rawValue: preset.id))
            let player = try AVAudioPlayer(contentsOf: url)
            #expect(player.duration >= 2.0)
        }
        // Legacy IDs saved by earlier builds still resolve cleanly.
        #expect(DecorHandwritingSoundCatalog.preset(for: "pencil_classic")?.id == "pencil")
        #expect(DecorHandwritingSoundCatalog.preset(for: "chalk_board")?.id == "chalk")
        #expect(DecorHandwritingSoundCatalog.preset(for: "fountain_pen")?.id == "ballpoint_pen")
        #expect(DecorHandwritingSoundCatalog.preset(for: "felt_marker")?.id == "felt_pen")
        #expect(DecorHandwritingSoundCatalog.preset(for: "bold_marker")?.id == "marker")
        #expect(DecorHandwritingSoundCatalog.preset(for: "whiteboard_marker")?.id == "whiteboard_marker")
    }

    @Test func strokeAudioEngineSyncsToExactStrokesSilencesPenLiftsAndModulatesVelocity() throws {
        // Stroke 1: fast horizontal sweep (0...300 ms, distance 0.9)
        // Pen lift gap: 300...550 ms (250 ms silence)
        // Stroke 2: slow short stroke (550...850 ms, distance 0.12)
        let drawing = DecorDrawing(
            strokes: [
                .init(points: [
                    .init(x: 0.0, y: 0.5, timeMS: 0, force: 1.0),
                    .init(x: 0.9, y: 0.5, timeMS: 300, force: 1.0),
                ]),
                .init(points: [
                    .init(x: 0.2, y: 0.5, timeMS: 550, force: 0.8),
                    .init(x: 0.32, y: 0.5, timeMS: 850, force: 0.8),
                ]),
            ],
            aspectRatio: 1.0,
            playback: .asWritten,
            speed: 1,
            soundEffectID: "pencil"
        )
        let item = DecorItem(id: "hw_sync", startFrame: 30, endFrameExclusive: 120, content: .drawing(drawing))
        let spans = DecorHandwritingStrokeAudioEngine.strokeSpans(for: item, fps: 30)
        #expect(spans.count == 2)
        #expect(abs(spans[0].startSeconds - 0.00) < 0.001)
        #expect(abs(spans[0].endSeconds - 0.30) < 0.001)
        #expect(abs(spans[1].startSeconds - 0.55) < 0.001)
        #expect(abs(spans[1].endSeconds - 0.85) < 0.001)

        let wavData = try #require(DecorHandwritingStrokeAudioEngine.renderStrokeSyncedWAV(
            spans: spans,
            soundEffectID: "pencil"
        ))
        // Extract raw 16-bit mono PCM samples past 44-byte RIFF header.
        let pcmData = wavData.dropFirst(44)
        let sampleCount = pcmData.count / 2
        let samples: [Double] = pcmData.withUnsafeBytes { raw in
            let buf = raw.bindMemory(to: Int16.self)
            return (0..<sampleCount).map { Double(buf[$0]) / 32_768.0 }
        }
        func rms(fromMS startMS: Int, toMS endMS: Int) -> Double {
            let sr = DecorHandwritingStrokeAudioEngine.sampleRate
            let s = max(0, startMS * sr / 1_000)
            let e = min(samples.count, endMS * sr / 1_000)
            guard e > s else { return 0 }
            let sumSq = samples[s..<e].reduce(0.0) { $0 + $1 * $1 }
            return (sumSq / Double(e - s)).squareRoot()
        }
        let stroke1RMS = rms(fromMS: 50, toMS: 250)
        let penLiftGapRMS = rms(fromMS: 350, toMS: 500)
        let stroke2RMS = rms(fromMS: 600, toMS: 800)

        #expect(stroke1RMS > 0.01)
        #expect(penLiftGapRMS == 0.0)
        #expect(stroke2RMS > 0.01)
        #expect(stroke1RMS > stroke2RMS)

        // Active cue lookup matches exact span bounds.
        #expect(DecorHandwritingSoundPlayer.activeSoundCue(atFrame: 29, fps: 30, items: [item]) == nil)
        let hit = DecorHandwritingSoundPlayer.activeSoundCue(atFrame: 45, fps: 30, items: [item])
        #expect(hit?.item.id == "hw_sync")
        #expect(hit?.soundEffectID == "pencil")
        #expect(DecorHandwritingSoundPlayer.activeSoundCue(atFrame: 60, fps: 30, items: [item]) == nil)

        // `.none` without `.writeOn` produces zero spans; with `.writeOn` scales to entrance frames.
        let staticDrawing = DecorDrawing(
            strokes: drawing.strokes, playback: .none, speed: 1, soundEffectID: "pencil"
        )
        let staticItem = DecorItem(id: "hw_static", startFrame: 0, endFrameExclusive: 90, content: .drawing(staticDrawing))
        #expect(DecorHandwritingStrokeAudioEngine.strokeSpans(for: staticItem, fps: 30).isEmpty)

        var writeOnItem = staticItem
        writeOnItem.animation = DecorAnimation(entrance: .writeOn, entranceFrames: 30)
        let writeOnSpans = DecorHandwritingStrokeAudioEngine.strokeSpans(for: writeOnItem, fps: 30)
        #expect(writeOnSpans.count == 2)
        #expect(abs((writeOnSpans.last?.endSeconds ?? 0) - 1.0) < 0.01)
    }

    @Test func exportAudioMixComposerGeneratesCuesAndComposesAudioTrackWithSFX() async throws {
        let drawing = DecorDrawing(
            strokes: [
                .init(points: [.init(x: 0, y: 0, timeMS: 0), .init(x: 0.8, y: 0.8, timeMS: 300)]),
                .init(points: [.init(x: 0.1, y: 0.5, timeMS: 500), .init(x: 0.9, y: 0.5, timeMS: 1_000)]),
            ],
            playback: .asWritten,
            speed: 1,
            soundEffectID: "chalk_board"
        )
        let doc = DecorDocument(items: [
            DecorItem(id: "hw_sfx", startFrame: 30, endFrameExclusive: 120, content: .drawing(drawing))
        ])
        let cues = DecorHandwritingAudioMixComposer.cues(from: doc, fps: 30)
        #expect(cues.count == 1)
        #expect(cues[0].soundEffectID == "chalk")
        #expect(cues[0].spans.count == 2)
        #expect(abs(cues[0].startSeconds - 1.0) < 0.001)
        #expect(abs(cues[0].durationSeconds - 1.0) < 0.01)

        // Compose over a real bundled SFX file acting as the source audio asset.
        let sourceURL = try #require(DecorHandwritingSoundCatalog.audioURL(for: "pencil"))
        let sourceAsset = AVURLAsset(url: sourceURL)
        let decorData = try DecorDocumentCodec.encode(doc)
        let composed = try #require(await DecorHandwritingAudioMixComposer.composeAudioAsset(
            sourceAsset: sourceAsset,
            sourceAudioMix: nil,
            decorData: decorData,
            fps: 30
        ))
        #expect(composed.audioTracks.count >= 2)
        #expect(composed.audioMix != nil)
    }

    private typealias Foley = DecorHandwritingStrokeAudioEngine

    private func chalkItem(_ strokes: [[DecorDrawing.Point]]) -> DecorItem {
        let drawing = DecorDrawing(
            strokes: strokes.map { .init(points: $0) }, playback: .asWritten, soundEffectID: "chalk")
        return DecorItem(id: "ink", startFrame: 0, endFrameExclusive: 120, content: .drawing(drawing))
    }

    private func samples(_ item: DecorItem, id: String = "chalk") throws -> [Int16] {
        let wave = try #require(Foley.renderStrokeSyncedWAV(
            spans: Foley.strokeSpans(for: item, fps: 30), soundEffectID: id))
        return wave.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
    }

    @Test func shortMarksAndDotsDoNotBleedAcrossPenLifts() throws {
        let item = chalkItem([
            [.init(x: 0, y: 0, timeMS: 0), .init(x: 0.1, y: 0, timeMS: 17)],
            [.init(x: 0, y: 0, timeMS: 36)],
            [.init(x: 0, y: 0, timeMS: 70), .init(x: 1, y: 1, timeMS: 350)]
        ])
        let pcm = try samples(item)
        #expect(pcm[0..<720].contains { abs(Int($0)) > 200 })
        #expect(pcm[760..<1587].allSatisfy { $0 == 0 })
        #expect(pcm[1590..<3000].contains { abs(Int($0)) > 200 })
        #expect(pcm[3086] == 0)
        #expect(pcm[3087] == 0)
    }

    @Test func malformedEarlierStrokeDoesNotRenderEvenWhenLastEndIsValid() throws {
        let good = try #require(Foley.previewStrokeSpans().first)
        let reversed = Foley.StrokeAudioSpan(
            strokeIndex: 0, startSeconds: 0.1, endSeconds: 0.05,
            contactForce: 0.8, velocityProfile: [])
        #expect(Foley.renderStrokeSyncedWAV(spans: [good], soundEffectID: "chalk") != nil)
        #expect(Foley.renderStrokeSyncedWAV(spans: [reversed, good], soundEffectID: "chalk") == nil)
    }

    @Test func stationaryPenIsQuietAndResumesInEveryMaterial() throws {
        let item = chalkItem([[
            .init(x: 0, y: 0, timeMS: 0), .init(x: 0.5, y: 0, timeMS: 180),
            .init(x: 0.5, y: 0, timeMS: 530), .init(x: 1, y: 1, timeMS: 750)
        ]])
        for preset in DecorHandwritingSoundCatalog.all {
            let pcm = try samples(item, id: preset.id)
            #expect(pcm[100..<1000].contains { abs(Int($0)) > 300 })
            #expect(pcm[10000..<22000].allSatisfy { $0 == 0 })
            #expect(pcm[25000..<31000].contains { abs(Int($0)) > 500 })
            #expect(pcm.first == 0 && pcm.last == 0)
            #expect(!pcm.contains { abs(Int($0)) >= 32767 })
        }
    }

    @Test func pressureAndDirectionInsideAStrokeChangeItsSoundAndCacheKey() throws {
        func stroke(_ y: Double, _ force: Double) -> DecorItem {
            chalkItem([[
                .init(x: 0, y: 0.5, timeMS: 0), .init(x: 0.5, y: y, timeMS: 250, force: force),
                .init(x: 1, y: 0.5, timeMS: 500)
            ]])
        }
        let reference = stroke(0.8, 1)
        let pcm = try samples(reference)
        for other in [stroke(0.2, 1), stroke(0.8, 0.1)] {
            #expect(Foley.cacheKey(item: reference, soundEffectID: "chalk", fps: 30)
                != Foley.cacheKey(item: other, soundEffectID: "chalk", fps: 30))
            let changed = try samples(other)
            #expect(pcm != changed)
        }
        let alias = try samples(reference, id: "chalk_board")
        #expect(pcm == alias)
    }

    @Test func fittedInkUsesTheDrawingClockEvenWhenEntranceExceedsHalfTheItem() {
        var item = chalkItem([[
            .init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: 300)
        ]])
        guard case .drawing(var ink) = item.content else { return }
        ink.playback = .fitEntrance
        item.content = .drawing(ink)
        item.endFrameExclusive = 40
        item.animation = DecorAnimation(entrance: .writeOn, entranceFrames: 30)
        let spans = Foley.strokeSpans(for: item, fps: 30)
        #expect(abs(Foley.totalDuration(of: spans) - 1) < 0.0001)
        ink.playback = .none
        item.content = .drawing(ink)
        #expect(abs(Foley.totalDuration(of: Foley.strokeSpans(for: item, fps: 30)) - 2.0 / 3) < 0.0001)
    }

    @Test func overlappingHandwritingDoesNotShiftEarlierAudio() async throws {
        let first = chalkItem([[
            .init(x: 0, y: 0, timeMS: 0), .init(x: 1, y: 1, timeMS: 800)
        ]])
        var second = first
        second.id = "second"
        second.startFrame = 9
        let data = try DecorDocumentCodec.encode(DecorDocument(items: [first, second]))
        let source = try #require(DecorHandwritingSoundCatalog.audioURL(for: "pencil"))
        let composed = try #require(await DecorHandwritingAudioMixComposer.composeAudioAsset(
            sourceAsset: AVURLAsset(url: source), sourceAudioMix: nil, decorData: data, fps: 30))
        var ends: [Double] = []
        for track in composed.audioTracks.dropFirst() {
            let range = try await track.load(.timeRange)
            ends.append(CMTimeRangeGetEnd(range).seconds)
        }
        #expect(ends.count == 2)
        #expect(ends.contains { abs($0 - 0.8) < 0.001 })
        #expect(ends.contains { abs($0 - 1.1) < 0.001 })
    }

    @Test func monitorPlaysContactsAndGoesQuietOnHoldAndLift() throws {
        let bank = try #require(Foley.Bank(id: "chalk"))
        var state = DecorHandwritingPenMonitor.RenderState()
        func energy(_ count: Int) -> Float {
            var sum: Float = 0
            for _ in 0..<count { sum += abs(state.sample(bank: bank)) }
            return sum
        }
        #expect(energy(256) == 0)
        var input = DecorHandwritingPenMonitor.Input(sequence: 1, force: 0.8, down: true, revision: 1)
        state.update(input)
        #expect(energy(700) > 1)
        _ = energy(4_000)
        #expect(energy(500) == 0)
        input.motion = .writing(dx: 0.03, dy: -0.02, seconds: 0.014, force: 0.9)
        input.revision += 1
        state.update(input)
        #expect(energy(600) > 1)
        input.down = false
        input.revision += 1
        state.update(input)
        _ = energy(220)
        #expect(energy(600) == 0)
    }

    @Test func fasterReplayChangesFrictionWithoutRepeatingOrLosingTheDot() throws {
        var item = chalkItem([[
            .init(x: 0, y: 0.5, timeMS: 0), .init(x: 0.4, y: 0.5, timeMS: 420)
        ], [.init(x: 0.5, y: 0.5, timeMS: 640)]])
        let normal = try samples(item)
        guard case .drawing(var ink) = item.content else { return }
        ink.speed = 2
        item.content = .drawing(ink)
        let fast = try samples(item)
        #expect(fast[9300..<14112].allSatisfy { $0 == 0 })
        #expect(fast[14112...].contains { abs(Int($0)) > 200 })
        #expect(!normal[3000..<7000].elementsEqual(fast[3000..<7000]))
    }

    @Test func playbackKeepsOverlappingAudibleItemsAndSkipsSilentOnes() {
        let first = chalkItem([[.init(x: 0, y: 0, timeMS: 0)]])
        var second = first
        second.id = "second"
        var hidden = first
        hidden.isHidden = true
        var off = first
        off.content = .drawing(DecorDrawing(strokes: []))
        let audible = DecorHandwritingSoundPlayer.audibleItems(
            frame: 0, items: [first, hidden, second, off])
        #expect(audible.map(\.id) == ["ink", "second"])
    }
}
