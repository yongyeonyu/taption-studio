import Foundation
import Testing
import UIKit
@testable import Taption

/// KBF1127A01: the software-keyboard editing toolbar floats, snaps back to its
/// home above the playback transport, stays on screen and never goes under the
/// software keyboard, which iPadOS draws over every app window.
@MainActor
@Suite(.serialized)
struct SubtitleKeyboardToolbarPlacementTests {
    typealias Policy = SubtitleKeyboardToolbarPlacementPolicy

    /// iPad 13" landscape with the software keyboard covering the lower half.
    let bounds = CGRect(x: 0, y: 24, width: 1376, height: 1008)
    let keyboard = CGRect(x: 0, y: 530, width: 1376, height: 502)
    var home: CGRect { CGRect(x: 560, y: 380, width: 256, height: 56) }

    @Test func releaseNearHomeSnapsBackAndFarReleaseIsKept() throws {
        for offset in [CGSize(width: 0, height: 0), CGSize(width: 30, height: -20),
                       CGSize(width: -44, height: 0)] {
            #expect(Policy.releasedPlacement(
                dropped: home.offsetBy(dx: offset.width, dy: offset.height),
                home: home, bounds: bounds
            ) == nil)
        }
        let dropped = home.offsetBy(dx: -400, dy: -250)
        let placement = try #require(Policy.releasedPlacement(dropped: dropped, home: home, bounds: bounds))
        let restored = Policy.frame(home: home, placement: placement, bounds: bounds)
        #expect(abs(restored.minX - dropped.minX) < 0.001)
        #expect(abs(restored.minY - dropped.minY) < 0.001)
        #expect(restored.size == home.size)
        #expect(Policy.frame(home: home, placement: nil, bounds: bounds) == home)
    }

    @Test func dragFollowsEveryInputAndIsPulledOntoHomeInsideTheMagnet() {
        var previous = home
        for step in 1...20 {
            let translation = CGSize(width: CGFloat(step) * -15, height: CGFloat(step) * 9)
            let frame = Policy.dragFrame(start: home, translation: translation, home: home, bounds: bounds)
            let distance = hypot(translation.width, translation.height)
            if distance <= Policy.snapDistance {
                #expect(frame == home)
            } else {
                #expect(frame.midX == home.midX + translation.width)
                #expect(frame.midY == home.midY + translation.height)
                #expect(frame != previous)
            }
            previous = frame
        }
    }

    @Test func toolbarNeverRestsUnderTheSoftwareKeyboard() throws {
        let area = Policy.movableBounds(bounds, keyboardTop: keyboard.minY)
        #expect(area.maxY == keyboard.minY)
        let lowest = keyboard.minY - Policy.edgeInset

        // Dragged far down: it stops at the keyboard edge and still follows sideways.
        let dragged = Policy.dragFrame(start: home, translation: CGSize(width: -300, height: 900),
                                       home: home, bounds: area)
        #expect(dragged.maxY == lowest)
        #expect(dragged.midX == home.midX - 300)

        // A placement saved under the keyboard comes back into view, untouched on disk.
        let hidden = SubtitleKeyboardToolbarPlacement(unitCenterX: 0.3, unitCenterY: 0.8)
        let shown = Policy.frame(home: home, placement: hidden, bounds: bounds, keyboardTop: keyboard.minY)
        #expect(shown.maxY == lowest)
        #expect(Policy.frame(home: home, placement: hidden, bounds: bounds).minY > keyboard.minY)

        // What is released above the keyboard is restored at the same spot.
        let placement = try #require(Policy.releasedPlacement(dropped: dragged, home: home, bounds: bounds))
        let restored = Policy.frame(home: home, placement: placement, bounds: bounds,
                                    keyboardTop: keyboard.minY)
        #expect(abs(restored.minX - dragged.minX) < 0.001)
        #expect(abs(restored.minY - dragged.minY) < 0.001)

        // No keyboard, or an edge outside the screen, cuts nothing.
        for top in [CGFloat.infinity, bounds.maxY + 40, bounds.minY, .nan] {
            #expect(Policy.movableBounds(bounds, keyboardTop: top) == bounds)
        }
    }

    @Test func dragAndRestoreNeverLeaveTheScreen() {
        let inset = Policy.edgeInset
        let area = bounds.insetBy(dx: inset, dy: inset)
        for translation in [CGSize(width: -5000, height: -5000), CGSize(width: 5000, height: 5000),
                            CGSize(width: 5000, height: -5000), CGSize(width: -5000, height: 5000)] {
            let frame = Policy.dragFrame(start: home, translation: translation, home: home, bounds: bounds)
            #expect(area.contains(frame))
            let placement = Policy.releasedPlacement(dropped: frame, home: home, bounds: bounds)
            #expect(area.contains(Policy.frame(home: home, placement: placement, bounds: bounds)))
        }
        // A corrupt saved value and a rotation to portrait both stay on screen.
        let portrait = CGRect(x: 0, y: 24, width: 1032, height: 1352)
        for placement in [SubtitleKeyboardToolbarPlacement(unitCenterX: 1.4, unitCenterY: -0.3),
                          SubtitleKeyboardToolbarPlacement(unitCenterX: 0.98, unitCenterY: 0.99)] {
            for screen in [bounds, portrait] {
                let frame = Policy.frame(home: home, placement: placement, bounds: screen)
                #expect(screen.insetBy(dx: inset, dy: inset).contains(frame))
            }
        }
        let nonFinite = SubtitleKeyboardToolbarPlacement(unitCenterX: .nan, unitCenterY: 0.5)
        #expect(Policy.frame(home: home, placement: nonFinite, bounds: bounds) == home)
    }

    @Test func placementIsAPerDeviceSettingThatRoundTrips() throws {
        let suite = "SubtitleKeyboardToolbarPlacementTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SubtitleKeyboardToolbarPlacementStore(defaults: defaults)
        #expect(store.load() == nil)
        let placement = SubtitleKeyboardToolbarPlacement(unitCenterX: 0.2, unitCenterY: 0.85)
        store.save(placement)
        #expect(SubtitleKeyboardToolbarPlacementStore(defaults: defaults).load() == placement)
        store.save(nil)
        #expect(store.load() == nil)
        #expect(defaults.object(forKey: SubtitleKeyboardToolbarPlacementStore.defaultsKey) == nil)
    }

    @Test func overlayWindowSitsAboveTheKeyboardAndPassesOtherTouchesThrough() {
        let level = SubtitleKeyboardToolbarOverlayWindow.level(aboveWindows: [
            ("UIWindow", 0), ("UITextEffectsWindow", 1_000), ("UIRemoteKeyboardWindow", 10_000_010),
        ])
        #expect(level == 10_000_011)
        #expect(SubtitleKeyboardToolbarOverlayWindow.level(aboveWindows: [("UIWindow", 0)])
                > SubtitleKeyboardToolbarOverlayWindow.minimumKeyboardLevel)

        let window = SubtitleKeyboardToolbarOverlayWindow(frame: CGRect(x: 0, y: 0, width: 1376, height: 1032))
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        #expect(!window.canBecomeKey)
        window.interactiveFrame = CGRect(x: 900, y: 900, width: 256, height: 56)
        #expect(window.hitTest(CGPoint(x: 1000, y: 920), with: nil) != nil)
        #expect(window.hitTest(CGPoint(x: 500, y: 920), with: nil) == nil)
        #expect(window.hitTest(CGPoint(x: 1000, y: 400), with: nil) == nil)
        window.interactiveFrame = .null
        #expect(window.hitTest(CGPoint(x: 1000, y: 920), with: nil) == nil)
    }
}
