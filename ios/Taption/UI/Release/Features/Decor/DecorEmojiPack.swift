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
        // EMOCAT1213 (owner 2026-12-13): more of the same pack, 3D style.
        "smiling_face_with_smiling_eyes", "winking_face", "face_blowing_a_kiss", "grinning_squinting_face",
        "rolling_on_the_floor_laughing", "smiling_face_with_halo", "pleading_face", "face_with_rolling_eyes",
        "face_screaming_in_fear", "exploding_head", "zany_face", "nerd_face", "face_with_monocle",
        "crying_face", "pouting_face", "skull", "alien", "robot", "clown_face", "pile_of_poo", "thumbs_up",
        "clapping_hands", "waving_hand", "ok_hand", "victory_hand", "folded_hands", "raising_hands",
        "flexed_biceps", "orange_heart", "yellow_heart", "green_heart", "blue_heart", "purple_heart",
        "broken_heart", "two_hearts", "heart_with_arrow", "wrapped_gift", "sparkler", "fireworks",
        "1st_place_medal", "ribbon", "clinking_glasses", "bouquet", "magic_wand", "crystal_ball",
        "rabbit_face", "bear", "panda", "fox", "frog", "penguin", "unicorn", "butterfly", "sunflower",
        "tulip", "fallen_leaf", "crescent_moon", "water_wave", "droplet", "hamburger", "french_fries",
        "hot_dog", "sushi", "steaming_bowl", "cooking", "red_apple", "strawberry", "watermelon", "doughnut",
        "cookie", "soft_ice_cream", "shortcake", "popcorn", "beer_mug", "tropical_drink", "bubble_tea",
        "alarm_clock", "hourglass_done", "laptop", "mobile_phone", "headphone", "studio_microphone",
        "video_camera", "television", "books", "pencil", "scissors", "key", "magnifying_glass_tilted_left",
        "airplane", "automobile", "house", "soccer_ball", "basketball", "video_game", "guitar", "warning",
        "prohibited", "no_entry", "left_arrow", "new_button", "free_button", "cool_button", "sos_button",
        "check_mark", "multiply", "plus", "red_circle", "play_button", "pause_button", "repeat_button",
    ]

    static let templates: [DecorTemplate] = assets.map { asset in
        DecorTemplate(
            id: "builtin.emoji.\(asset)", category: category,
            content: .image(DecorImageSticker(source: .bundled(pack: pack, asset: asset), widthFraction: 0.14)),
            animation: DecorAnimation(entrance: .pop, entranceFrames: 8))
    }
}

/// EMOCAT1213 (owner 2026-12-13): the emoji stickers come in categories, the
/// way an emoji keyboard shows them. Every bundled asset is in exactly one.
extension DecorEmojiPack {
    nonisolated enum Category: String, CaseIterable, Sendable {
        case faces, reactions, celebration, nature, food, objects, symbols

        @MainActor var title: String {
            switch self {
            case .faces: AppUIStrings.decorEmojiCategorySmileysTitle
            case .reactions: AppUIStrings.decorEmojiCategoryReactionsTitle
            case .celebration: AppUIStrings.decorEmojiCategoryCelebrationTitle
            case .nature: AppUIStrings.decorEmojiCategoryNatureTitle
            case .food: AppUIStrings.decorEmojiCategoryFoodTitle
            case .objects: AppUIStrings.decorEmojiCategoryObjectsTitle
            case .symbols: AppUIStrings.decorEmojiCategorySymbolsTitle
            }
        }

        /// The emoji its tab shows; a tab has no caption.
        var glyphAsset: String { DecorEmojiPack.assets(in: self).first ?? "" }
    }

    static let categoryAssets: [Category: [String]] = [
        .faces: [
            "grinning_face", "face_with_tears_of_joy", "smiling_face_with_heart_eyes",
            "smiling_face_with_sunglasses", "partying_face", "thinking_face", "astonished_face",
            "loudly_crying_face", "angry_face", "sleeping_face", "ghost", "eyes",
            "smiling_face_with_smiling_eyes", "winking_face", "face_blowing_a_kiss",
            "grinning_squinting_face", "rolling_on_the_floor_laughing", "smiling_face_with_halo",
            "pleading_face", "face_with_rolling_eyes", "face_screaming_in_fear", "exploding_head",
            "zany_face", "nerd_face", "face_with_monocle", "crying_face", "pouting_face", "skull", "alien",
            "robot", "clown_face", "pile_of_poo",
        ],
        .reactions: [
            "red_heart", "sparkling_heart", "fire", "sparkles", "collision", "dizzy",
            "anger_symbol", "sweat_droplets", "zzz", "speech_balloon", "thought_balloon",
            "thumbs_up", "clapping_hands", "waving_hand", "ok_hand", "victory_hand", "folded_hands",
            "raising_hands", "flexed_biceps", "orange_heart", "yellow_heart", "green_heart", "blue_heart",
            "purple_heart", "broken_heart", "two_hearts", "heart_with_arrow",
        ],
        .celebration: [
            "party_popper", "confetti_ball", "balloon", "birthday_cake", "trophy", "crown",
            "gem_stone", "star", "glowing_star",
            "wrapped_gift", "sparkler", "fireworks", "1st_place_medal", "ribbon", "clinking_glasses",
            "bouquet", "magic_wand", "crystal_ball",
        ],
        .nature: [
            "sun", "cloud", "rainbow", "high_voltage", "snowflake", "cherry_blossom",
            "four_leaf_clover", "cat_face", "dog_face",
            "rabbit_face", "bear", "panda", "fox", "frog", "penguin", "unicorn", "butterfly", "sunflower",
            "tulip", "fallen_leaf", "crescent_moon", "water_wave", "droplet",
        ],
        .food: [
            "pizza", "hot_beverage",
            "hamburger", "french_fries", "hot_dog", "sushi", "steaming_bowl", "cooking", "red_apple",
            "strawberry", "watermelon", "doughnut", "cookie", "soft_ice_cream", "shortcake", "popcorn",
            "beer_mug", "tropical_drink", "bubble_tea",
        ],
        .objects: [
            "light_bulb", "megaphone", "bell", "musical_notes", "camera", "clapper_board",
            "rocket", "money_bag", "pushpin",
            "alarm_clock", "hourglass_done", "laptop", "mobile_phone", "headphone", "studio_microphone",
            "video_camera", "television", "books", "pencil", "scissors", "key",
            "magnifying_glass_tilted_left", "airplane", "automobile", "house", "soccer_ball", "basketball",
            "video_game", "guitar",
        ],
        .symbols: [
            "hundred_points", "check_mark_button", "cross_mark", "red_exclamation_mark",
            "red_question_mark", "right_arrow", "up_arrow", "down_arrow",
            "warning", "prohibited", "no_entry", "left_arrow", "new_button", "free_button", "cool_button",
            "sos_button", "check_mark", "multiply", "plus", "red_circle", "play_button", "pause_button",
            "repeat_button",
        ],
    ]

    static func assets(in category: Category) -> [String] {
        categoryAssets[category] ?? []
    }

    static func templates(in category: Category) -> [DecorTemplate] {
        let byID = Dictionary(uniqueKeysWithValues: templates.map { ($0.id, $0) })
        return assets(in: category).compactMap { byID["builtin.emoji.\($0)"] }
    }
}
