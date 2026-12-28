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

    static let stickerCategories = Category.allCases.filter { $0 != .bubbles }

    private static func isSpeechArtwork(_ key: String) -> Bool {
        key.contains("bubbles_") || key == "foil_bubble" ||
            key.hasPrefix("social_comment") || key.hasPrefix("memo_speech_ticket")
    }

    static let speechArtwork = ([Category.bubbles] + stickerCategories)
        .flatMap { categoryAssets[$0] ?? [] }.filter(isSpeechArtwork)

    static let assets = stickerCategories.flatMap { assets(in: $0) }
    static let templates = stickerCategories.flatMap { templates(in: $0) }

    // The first 16 editions of the illustrated themes are the same cast
    // holding different props. Keep their project keys out of the browsing grid.
    private static let themes = stickerCategories.filter {
        switch $0 {
        case .foil, .neon, .pixel, .effects, .shapes, .lines, .letters, .digits,
             .pointers, .arrows, .focus, .frames: false
        default: true
        }
    }

    private static func key(_ group: Category, _ family: String, _ index: Int) -> String {
        group.rawValue + "_" + family + "_" + (index < 10 ? "0" : "") + String(index)
    }

    static let characters = (0..<16).map { key(.pals, "clean", $0) }
    static let combinations: [[DecorTemplate]] = characters.indices.map { index in
        themes.map { group in
            template(key(group, "edition", index), in: group)
        }
    }

    private static let stickerAssets = Dictionary(uniqueKeysWithValues: stickerCategories.map { group in
        let base = (categoryAssets[group] ?? []).filter { !isSpeechArtwork($0) }
        let count: Int = switch group {
        case .lines, .arrows, .frames, .labels, .journey: 24
        case .meals: 12
        case .pals: characters.count
        default: 0
        }
        let newAssets = (0..<count).map { key(group, "clean", $0) }
        let start = themes.contains(group) ? characters.count : 0
        let editions = (start..<48).map { key(group, "edition", $0) }
        return (group, newAssets + base + editions)
    })

    static func assets(in category: Category) -> [String] {
        stickerAssets[category] ?? []
    }

    private static let templatesByCategory = Dictionary(uniqueKeysWithValues: stickerCategories.map { group in
        (group, assets(in: group).map { template($0, in: group) })
    })

    static func templates(in group: Category) -> [DecorTemplate] {
        templatesByCategory[group] ?? []
    }

    private static func template(_ asset: String, in group: Category) -> DecorTemplate {
        let width = [.memo, .arrows, .focus, .labels, .bubbles, .frames, .lines, .rating, .vlog].contains(group) ? 0.26 : 0.18
        return DecorTemplate(
                id: "\(category).\(asset)", category: category,
                content: .image(DecorImageSticker(
                    source: .bundled(pack: pack, asset: asset), widthFraction: width)),
                animation: DecorAnimation(entrance: .pop, entranceFrames: 8))
    }
}

extension DecorEmojiPack {
    static let bubbleCategory = "builtin.text.speech"

    static let textEffects = DecorBuiltInPresets.textTemplates.filter { !isBubble($0) }

    private static func isBubble(_ template: DecorTemplate) -> Bool {
        guard case .text(let sticker) = template.content else { return false }
        switch sticker.backdrop?.shape {
        case .bubbleRound, .bubbleSquare, .bubbleThought, .bubbleShout: return true
        default: return false
        }
    }

    static let speechEffects: [DecorTemplate] = {
        let existing = DecorBuiltInPresets.textTemplates.filter(isBubble).map { original in
            var template = original
            if case .text(var sticker) = template.content {
                sticker.captionBubble = .init(automaticShape: false)
                sticker.captionBubble?.scalesPadding = true
                template.content = .text(sticker)
            }
            return template
        }
        return speechArtwork.map(speechEffect) + existing
    }()

    private static func speechEffect(_ key: String) -> DecorTemplate {
        let shape: DecorBackdrop.Shape
        let color: String
        let tail: Double?
        switch key {
        case let k where k.hasPrefix("bubbles_thought"):
            (shape, color, tail) = (.bubbleThought, "#F3E7FF", 120)
        case let k where k.hasPrefix("bubbles_shout"):
            (shape, color, tail) = (.bubbleShout, "#FFD052", nil)
        case let k where k.hasPrefix("bubbles_pixel") || k.hasPrefix("tech_"):
            (shape, color, tail) = (.bubbleSquare, "#73E5C8", 55)
        case let k where k.hasPrefix("bubbles_reply"):
            (shape, color, tail) = (.bubbleSquare, "#B8D8FF", 135)
        case let k where k.hasPrefix("bubbles_typing"):
            (shape, color, tail) = (.bubbleRound, "#FFD0E6", 55)
        case let k where k.hasPrefix("memo_"):
            (shape, color, tail) = (.bubbleSquare, "#FFF2C9", 105)
        case "social_comment_with_bubbles_typing":
            (shape, color, tail) = (.bubbleRound, "#FFE6F2", 60)
        case let k where k.hasPrefix("social_"):
            (shape, color, tail) = (.bubbleRound, "#D6E5FF", 120)
        case "foil_bubble":
            (shape, color, tail) = (.bubbleRound, "#4BE6A7", 112)
        default:
            (shape, color, tail) = (.bubbleRound, "#FFFFFF", 110)
        }
        let word = key.components(separatedBy: "_say_")
        var sticker = DecorTextSticker(
            text: word.count == 2 ? word[1].uppercased() : DecorBuiltInPresets.sampleText,
            fill: .solid("#19203A"),
            backdrop: .init(shape: shape, fillHex: color, strokeHex: "#19203A", strokeWidth: 9,
                            paddingX: 108, paddingY: 84, cornerRadiusFraction: 0.16, tailAngleDegrees: tail))
        var bubble = DecorTextSticker.CaptionBubble(automaticShape: key.hasPrefix("bubbles_whisper"))
        bubble.scalesPadding = true
        for separator in ["_with_", "_orbit_"] {
            let parts = key.components(separatedBy: separator)
            guard parts.count == 2 else { continue }
            bubble.studioAccent = parts[1].hasPrefix("bubbles_") ? parts[0] : parts[1]
            if bubble.studioAccent == "social_comment" {
                sticker.text = "…"
                bubble.studioAccent = nil
            }
            if bubble.studioAccent == "music_guitar" { bubble.studioAccent = "playtime_guitar" }
            bubble.pairedAccent = separator == "_orbit_"
        }
        sticker.captionBubble = bubble
        return DecorTemplate(id: "builtin.text.\(key)", category: bubbleCategory,
                             content: .text(sticker), animation: .init(entrance: .pop, entranceFrames: 8))
    }
}
