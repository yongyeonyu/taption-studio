import FinalierDecorKit
import Foundation

/// Illustrated stickers for new insertions. Previously saved items carry
/// their own bundled pack and asset keys, including the legacy Fluent pack.
nonisolated enum DecorEmojiPack {
    static let pack = "studio"
    static let category = "builtin.studio"

    nonisolated enum Category: String, CaseIterable, Sendable {
        case foil, neon, pixel
        case party, winter, moods, memo, bubbles, social, tech, effects
        case shapes, lines, letters, digits, pointers, arrows, rating, vlog
        case fashion, diary, journey, love, meals, seasons, cute, fun
        case sketch, pals, focus, frames, labels, studio, weather, outdoor
        case cafe, dessert, botanic, playtime, sports, music, workshop, cosmos

        @MainActor var title: String {
            switch self {
            case .foil: AppUIStrings.decorStickerFoilTitle
            case .neon: AppUIStrings.decorStickerNeonTitle
            case .pixel: AppUIStrings.decorStickerPixelTitle
            case .party: AppUIStrings.decorStickerPartyTitle
            case .winter: AppUIStrings.decorStickerWinterTitle
            case .moods: AppUIStrings.decorStickerMoodsTitle
            case .memo: AppUIStrings.decorStickerMemoTitle
            case .bubbles: AppUIStrings.decorStickerBubblesTitle
            case .social: AppUIStrings.decorStickerSocialTitle
            case .tech: AppUIStrings.decorStickerTechTitle
            case .effects: AppUIStrings.decorStickerEffectsTitle
            case .shapes: AppUIStrings.decorStickerShapesTitle
            case .lines: AppUIStrings.decorStickerLinesTitle
            case .letters: AppUIStrings.decorStickerLettersTitle
            case .digits: AppUIStrings.decorStickerDigitsTitle
            case .pointers: AppUIStrings.decorStickerPointersTitle
            case .arrows: AppUIStrings.decorStickerArrowsTitle
            case .rating: AppUIStrings.decorStickerRatingTitle
            case .vlog: AppUIStrings.decorStickerVlogTitle
            case .fashion: AppUIStrings.decorStickerFashionTitle
            case .diary: AppUIStrings.decorStickerDiaryTitle
            case .journey: AppUIStrings.decorStickerJourneyTitle
            case .love: AppUIStrings.decorStickerLoveTitle
            case .meals: AppUIStrings.decorStickerMealsTitle
            case .seasons: AppUIStrings.decorStickerSeasonsTitle
            case .cute: AppUIStrings.decorStickerCuteTitle
            case .fun: AppUIStrings.decorStickerFunTitle
            case .sketch: AppUIStrings.decorStickerSketchTitle
            case .pals: AppUIStrings.decorStickerPalsTitle
            case .focus: AppUIStrings.decorStickerFocusTitle
            case .frames: AppUIStrings.decorStickerFramesTitle
            case .labels: AppUIStrings.decorStickerLabelsTitle
            case .studio: AppUIStrings.decorStickerStudioTitle
            case .weather: AppUIStrings.decorStickerWeatherTitle
            case .outdoor: AppUIStrings.decorStickerOutdoorTitle
            case .cafe: AppUIStrings.decorStickerCafeTitle
            case .dessert: AppUIStrings.decorStickerDessertTitle
            case .botanic: AppUIStrings.decorStickerBotanicTitle
            case .playtime: AppUIStrings.decorStickerPlaytimeTitle
            case .sports: AppUIStrings.decorStickerSportsTitle
            case .music: AppUIStrings.decorStickerMusicTitle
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
        let width = [.memo, .arrows, .focus, .labels, .bubbles, .frames, .lines, .rating, .vlog].contains(group) ? 0.26 : 0.18
        return assets(in: group).map { asset in
            DecorTemplate(
                id: "\(category).\(asset)", category: category,
                content: .image(DecorImageSticker(
                    source: .bundled(pack: pack, asset: asset), widthFraction: width)),
                animation: DecorAnimation(entrance: .pop, entranceFrames: 8))
        }
    }
}
