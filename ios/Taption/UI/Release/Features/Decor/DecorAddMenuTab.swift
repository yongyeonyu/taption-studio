import FinalierDecorKit
import UIKit

/// EMOCAT1213 (owner 2026-12-13): the tabs along the top of the Emoticon
/// Canvas add menu. Each tab is an icon; its name is for VoiceOver.
nonisolated enum DecorAddMenuTab: String, CaseIterable, Sendable {
    case emoji, text, handwriting, shapes, mine

    var systemImage: String {
        switch self {
        case .emoji: "square.on.square"
        case .text: "textformat"
        case .handwriting: "pencil.and.scribble"
        case .shapes: "scribble.variable"
        case .mine: "bookmark"
        }
    }

    @MainActor var title: String {
        switch self {
        case .emoji: AppUIStrings.decorEmojiTitle
        case .text: AppUIStrings.decorTextStickersTitle
        case .handwriting: AppUIStrings.decorHandwritingTitle
        case .shapes: AppUIStrings.decorShapesTitle
        case .mine: AppUIStrings.decorMyStickersTitle
        }
    }

    /// My Stickers appears once something is saved there.
    static func visibleTabs(hasMyStickers: Bool) -> [DecorAddMenuTab] {
        allCases.filter { $0 != .mine || hasMyStickers }
    }

    /// The chosen tab, or the first one when it is no longer shown (the last
    /// saved sticker was removed while My Stickers was open).
    static func resolved(_ tab: DecorAddMenuTab, among tabs: [DecorAddMenuTab]) -> DecorAddMenuTab {
        tabs.contains(tab) ? tab : (tabs.first ?? .emoji)
    }
}

/// The illustration a category tab shows, straight from the bundled pack.
@MainActor
enum DecorEmojiGlyphCache {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(asset: String) -> UIImage? {
        if let cached = cache.object(forKey: asset as NSString) { return cached }
        guard let cgImage = DecorImageProvider.shared.image(
            for: .bundled(pack: DecorEmojiPack.pack, asset: asset), elapsedFrames: 0, framesPerSecond: 30)
        else { return nil }
        let image = UIImage(cgImage: cgImage)
        cache.setObject(image, forKey: asset as NSString)
        return image
    }
}
