import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Tour card placement at the sizes the tour actually meets. The frames are what
/// `HelpCoreTutorialOverlay` draws; only the spotlight's own frame comes from the editor.
struct HelpCoreTutorialCardLayoutTests {
    private let phone = CGSize(width: 390, height: 844)
    private let pad = CGSize(width: 1024, height: 1366)
    private let phoneCard = CGSize(width: 342, height: 220)

    private func place(_ target: CGRect?, card: CGSize, in size: CGSize) -> HelpCoreTutorialCardLayout {
        HelpCoreTutorialCardLayout.place(target: target, cardSize: card, in: size, margin: 24, gap: 44)
    }

    @Test func aLeadingPreferenceEntersTheTargetAtItsLeftCentre() throws {
        let column = CGRect(x: 900, y: 700, width: 100, height: 300)
        let card = CGSize(width: 360, height: 220)
        let layout = HelpCoreTutorialCardLayout.place(
            target: column, cardSize: card, in: pad, margin: 24, gap: 44, prefersLeading: true
        )
        #expect(layout.side == .leading)
        let connector = try #require(HelpConnectorGeometry.connector(card: layout.frame, target: column, side: layout.side))
        let spot = HelpConnectorGeometry.spotlight(around: column)
        #expect(connector.tip.y == column.midY)
        #expect(connector.tip.x < spot.minX)
    }

    @Test func aLeadingPreferenceFallsBackWhenTheLeftHasNoRoom() {
        let wide = CGRect(x: 20, y: 700, width: 350, height: 60)
        let layout = HelpCoreTutorialCardLayout.place(
            target: wide, cardSize: phoneCard, in: phone, margin: 24, gap: 44, prefersLeading: true
        )
        #expect(layout.side == .above)
    }

    @Test func theExampleProjectKeepsItsEditsAndIsFoundBySuffix() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let video = base.appendingPathComponent("v.mp4")
        let subtitles = base.appendingPathComponent("s.srt")
        try Data("v".utf8).write(to: video)
        try Data("original".utf8).write(to: subtitles)
        let name = HelpExampleProjectLocation.subtitleFileName(
            for: HelpTutorialSampleMedia.Variant(language: .korean, shape: .portrait)
        )
        let staged = try HelpExampleProjectLocation.stage(video: video, subtitles: subtitles, subtitleFileName: name, in: base)
        try Data("edited".utf8).write(to: staged.subtitles)
        let again = try HelpExampleProjectLocation.stage(video: video, subtitles: subtitles, subtitleFileName: name, in: base)
        #expect(try String(contentsOf: again.subtitles, encoding: .utf8) == "edited")
        #expect(HelpExampleProjectLocation.isExample(path: again.subtitles.path))
        #expect(HelpExampleProjectLocation.isExample(path: "/old/container/HelpExampleProject/\(name)"))
        #expect(HelpExampleProjectLocation.isExample(path: "/old/container/HelpExampleProject/finalier_sample_intro.srt"))
        #expect(!HelpExampleProjectLocation.isExample(path: subtitles.path))
    }

    @Test func aStepWithoutATargetIsCentered() {
        let layout = place(nil, card: phoneCard, in: phone)
        #expect(layout.side == .center)
        #expect(layout.frame.midX == phone.width / 2)
        #expect(layout.frame.midY == phone.height / 2)
    }

    @Test func aLowTargetPutsTheCardAboveItAndAHighOneBelow() {
        let low = CGRect(x: 0, y: 700, width: 390, height: 60)
        #expect(place(low, card: phoneCard, in: phone).side == .above)
        let high = CGRect(x: 0, y: 60, width: 390, height: 60)
        #expect(place(high, card: phoneCard, in: phone).side == .below)
    }

    /// The reason this type exists: a 390 pt phone's subtitle row sits low enough
    /// that a card clamped to the screen edge used to land on it.
    @Test func aPhoneRowNearTheBottomIsNotCovered() {
        let row = CGRect(x: 0, y: 610, width: 390, height: 120)
        let layout = place(row, card: phoneCard, in: phone)
        #expect(layout.overlapArea(with: row) == 0)
    }

    /// Too tall for a card above or below, so it goes beside the column, narrower.
    @Test func aTallNarrowColumnPutsTheCardBesideIt() {
        let column = CGRect(x: 320, y: 40, width: 60, height: 780)
        let layout = place(column, card: phoneCard, in: phone)
        #expect(layout.side == .leading)
        #expect(layout.frame.width >= HelpCoreTutorialCardLayout.minimumSideWidth)
        #expect(layout.overlapArea(with: column) == 0)
        #expect(layout.frame.minX >= 24)
    }

    /// Discriminating case: nothing clears a target this large, and the placement
    /// has to say so rather than report no overlap.
    @Test func aTargetFillingTheScreenStaysOnScreenAndReportsItsOverlap() {
        let everything = CGRect(origin: .zero, size: phone)
        let layout = place(everything, card: phoneCard, in: phone)
        #expect(layout.overlapArea(with: everything) > 0)
        #expect(layout.frame.minY >= 24)
        #expect(layout.frame.maxY <= phone.height - 24)
    }

    @Test func aPadTargetLeavesTheCardAtFullWidth() {
        let card = CGSize(width: 360, height: 220)
        let track = CGRect(x: 0, y: 900, width: 1024, height: 160)
        let layout = place(track, card: card, in: pad)
        #expect(layout.frame.width == 360)
        #expect(layout.overlapArea(with: track) == 0)
    }
}
