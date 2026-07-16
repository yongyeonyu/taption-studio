import Foundation

/// Curated, pre-made emoji set for speaker distinction prefixes (J5).
///
/// The speaker prefix field (`SubtitleStyleSettings.speakerS{1,2,3}Prefix`) accepts
/// any string, but users benefit from a one-tap curated set of speaker-marker
/// emoji. The dot-pixel (pixel-art) set is served separately as image avatars via
/// `SpeakerAvatarCatalog.pixelAvatars`, since pixel-art glyphs are not
/// representable as Unicode text.
struct SpeakerEmojiOption: Equatable, Identifiable, Sendable {
    /// Stable identifier for SwiftUI `ForEach` (the emoji value itself is stable).
    var id: String { value }
    /// The exact string inserted into a speaker prefix.
    let value: String
    /// A short accessibility/label hint (English base; localized at the UI layer).
    let label: String

    nonisolated init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

enum SpeakerEmojiCatalog {
    /// Pre-made emoji, ordered for a compact quick-pick row. Faces and role glyphs
    /// that read well as a per-speaker marker.
    nonisolated static let premadeSet: [SpeakerEmojiOption] = [
        SpeakerEmojiOption(value: "🙂", label: "Smiling face"),
        SpeakerEmojiOption(value: "😀", label: "Grinning face"),
        SpeakerEmojiOption(value: "😎", label: "Cool face"),
        SpeakerEmojiOption(value: "🤗", label: "Hugging face"),
        SpeakerEmojiOption(value: "🧑", label: "Person"),
        SpeakerEmojiOption(value: "👩", label: "Woman"),
        SpeakerEmojiOption(value: "👨", label: "Man"),
        SpeakerEmojiOption(value: "🧒", label: "Child"),
        SpeakerEmojiOption(value: "🎙️", label: "Microphone"),
        SpeakerEmojiOption(value: "🎧", label: "Headphones"),
        SpeakerEmojiOption(value: "🗣️", label: "Speaking head"),
        SpeakerEmojiOption(value: "💬", label: "Speech balloon"),
        SpeakerEmojiOption(value: "⭐️", label: "Star"),
        SpeakerEmojiOption(value: "🔵", label: "Blue circle"),
        SpeakerEmojiOption(value: "🟢", label: "Green circle"),
        SpeakerEmojiOption(value: "🟠", label: "Orange circle"),
        SpeakerEmojiOption(value: "🦊", label: "Fox"),
        SpeakerEmojiOption(value: "🐼", label: "Panda"),
        SpeakerEmojiOption(value: "🐱", label: "Cat"),
        SpeakerEmojiOption(value: "🤖", label: "Robot")
    ]

    nonisolated static var premadeValues: [String] {
        premadeSet.map(\.value)
    }

    /// Whether a stored prefix corresponds to a pre-made emoji option.
    nonisolated static func isPremadeValue(_ value: String) -> Bool {
        premadeValues.contains(value)
    }
}
