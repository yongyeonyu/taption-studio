import FinalierDecorKit
import Foundation

/// Illustrated stickers for new insertions. Previously saved items carry
/// their own bundled pack and asset keys, including the legacy Fluent pack.
nonisolated enum DecorEmojiPack {
    static let pack = "studio"
    static let category = "builtin.studio"

    nonisolated enum Category: String, CaseIterable, Sendable {
        case pals, moods, arrows, focus, memo, studio, journey, cafe, botanic, playtime, workshop, cosmos

        @MainActor var title: String {
            switch self {
            case .pals: AppUIStrings.decorStickerPalsTitle
            case .moods: AppUIStrings.decorStickerMoodsTitle
            case .arrows: AppUIStrings.decorStickerArrowsTitle
            case .focus: AppUIStrings.decorStickerFocusTitle
            case .memo: AppUIStrings.decorStickerMemoTitle
            case .studio: AppUIStrings.decorStickerStudioTitle
            case .journey: AppUIStrings.decorStickerJourneyTitle
            case .cafe: AppUIStrings.decorStickerCafeTitle
            case .botanic: AppUIStrings.decorStickerBotanicTitle
            case .playtime: AppUIStrings.decorStickerPlaytimeTitle
            case .workshop: AppUIStrings.decorStickerWorkshopTitle
            case .cosmos: AppUIStrings.decorStickerCosmosTitle
            }
        }

        var glyphAsset: String { DecorEmojiPack.assets(in: self).first ?? "" }
    }

    static let assets = Category.allCases.flatMap { assets(in: $0) }
    static let templates = Category.allCases.flatMap { templates(in: $0) }

    static func assets(in category: Category) -> [String] {
        categoryAssets[category] ?? []
    }

    static func templates(in group: Category) -> [DecorTemplate] {
        let width = group == .memo || group == .arrows || group == .focus ? 0.26 : 0.18
        return assets(in: group).map { asset in
            DecorTemplate(
                id: "\(category).\(asset)", category: category,
                content: .image(DecorImageSticker(
                    source: .bundled(pack: pack, asset: asset), widthFraction: width)),
                animation: DecorAnimation(entrance: .pop, entranceFrames: 8))
        }
    }
}
