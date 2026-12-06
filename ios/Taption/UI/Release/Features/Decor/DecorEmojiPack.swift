import FinalierDecorKit
import Foundation

/// TXTDCR1205: the bundled emoji sticker pack, a selection of Microsoft Fluent
/// Emoji (MIT; notice in `Resources/ThirdPartyNotices/FluentEmoji-MIT.txt`).
/// Each asset is `Resources/DecorPacks/fluent/decor_fluent_<asset>.png`.
nonisolated enum DecorEmojiPack {
    static let pack = "fluent"
    static let category = "builtin.emoji"

    static let assets: [String] = [
        "red_heart", "sparkling_heart", "fire", "sparkles",
        "star", "glowing_star", "party_popper", "confetti_ball",
        "balloon", "collision", "hundred_points", "check_mark_button",
        "cross_mark", "red_exclamation_mark", "red_question_mark", "light_bulb",
        "megaphone", "bell", "musical_notes", "camera",
        "clapper_board", "trophy", "crown", "gem_stone",
        "rocket", "rainbow", "sun", "cloud",
        "high_voltage", "snowflake", "cherry_blossom", "four_leaf_clover",
        "grinning_face", "face_with_tears_of_joy", "smiling_face_with_heart_eyes", "smiling_face_with_sunglasses",
        "thinking_face", "loudly_crying_face", "angry_face", "astonished_face",
        "sleeping_face", "partying_face", "cat_face", "dog_face",
        "ghost", "pizza", "hot_beverage", "birthday_cake",
        "money_bag", "speech_balloon", "thought_balloon", "zzz",
        "eyes", "anger_symbol", "sweat_droplets", "dizzy",
        "pushpin", "right_arrow", "up_arrow", "down_arrow",
    ]

    static let templates: [DecorTemplate] = assets.map { asset in
        DecorTemplate(
            id: "builtin.emoji.\(asset)", category: category,
            content: .image(DecorImageSticker(source: .bundled(pack: pack, asset: asset), widthFraction: 0.14)),
            animation: DecorAnimation(entrance: .pop, entranceFrames: 8))
    }
}
