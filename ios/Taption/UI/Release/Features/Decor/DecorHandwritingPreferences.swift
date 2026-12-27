import Combine
import FinalierDecorKit
import Foundation

/// Catalog of the 7 curated real CC0 writing sound-effect banks bundled under
/// `Resources/HandwritingSFX/*.caf`.
nonisolated enum DecorHandwritingSoundCatalog {
    nonisolated struct Preset: Equatable, Identifiable, Sendable {
        let id: String
        let titleKey: String
        let resourceName: String
    }

    static let all: [Preset] = [
        Preset(id: "pencil", titleKey: AppUIStrings.decorHandwritingSfx01, resourceName: "pencil"),
        Preset(id: "pencil_soft", titleKey: AppUIStrings.decorHandwritingSfx02, resourceName: "pencil_soft"),
        Preset(id: "ballpoint_pen", titleKey: AppUIStrings.decorHandwritingSfx03, resourceName: "ballpoint_pen"),
        Preset(id: "felt_pen", titleKey: AppUIStrings.decorHandwritingSfx04, resourceName: "felt_pen"),
        Preset(id: "marker", titleKey: AppUIStrings.decorHandwritingSfx05, resourceName: "marker"),
        Preset(id: "whiteboard_marker", titleKey: AppUIStrings.decorHandwritingSfx06, resourceName: "whiteboard_marker"),
        Preset(id: "chalk", titleKey: AppUIStrings.decorHandwritingSfx07, resourceName: "chalk"),
    ]

    /// Maps the earlier 20 synthetic preset IDs to the closest curated real
    /// CC0 recording so existing projects and saved preferences keep audio.
    static let legacyAliases: [String: String] = [
        "pencil_classic": "pencil",
        "pencil_soft_2b": "pencil_soft",
        "pencil_hard_hb": "pencil",
        "mechanical_pencil": "pencil",
        "ballpoint_fast": "ballpoint_pen",
        "ballpoint_smooth": "ballpoint_pen",
        "gel_pen": "ballpoint_pen",
        "fountain_pen": "ballpoint_pen",
        "fountain_scratchy": "pencil",
        "felt_marker": "felt_pen",
        "bold_marker": "marker",
        "highlighter_glide": "felt_pen",
        "chalk_board": "chalk",
        "chalk_soft": "chalk",
        "crayon_wax": "pencil_soft",
        "charcoal_sketch": "pencil_soft",
        "calligraphy_brush": "felt_pen",
        "stylus_matte": "pencil",
        "quill_parchment": "pencil",
    ]

    static func preset(for id: String?) -> Preset? {
        guard let id, !id.isEmpty else { return nil }
        let resolvedID = legacyAliases[id] ?? id
        return all.first { $0.id == resolvedID }
    }

    static func audioURL(for id: String?, in bundle: Bundle = .main) -> URL? {
        guard let preset = preset(for: id) else { return nil }
        if let url = bundle.url(forResource: preset.resourceName, withExtension: "caf", subdirectory: "HandwritingSFX") {
            return url
        }
        return bundle.url(forResource: preset.resourceName, withExtension: "caf")
    }
}

/// Persisted default settings for new handwriting stickers (EMOHW1226).
@MainActor
final class DecorHandwritingPreferencesStore: ObservableObject {
    static let shared = DecorHandwritingPreferencesStore()

    static let maxColumnsRange = 1...20
    static let maxRowsRange = 1...5
    static let backdropOpacityRange = 0.1...1.0
    static let backdropThicknessRange = 8.0...96.0

    private enum Keys {
        static let gapPercent = "taption.decor.handwriting.gap_percent"
        static let maxColumns = "taption.decor.handwriting.max_columns"
        static let maxRows = "taption.decor.handwriting.max_rows"
        static let backdropStyle = "taption.decor.handwriting.backdrop_style"
        static let backdropColorHex = "taption.decor.handwriting.backdrop_color_hex"
        static let backdropOpacity = "taption.decor.handwriting.backdrop_opacity"
        static let backdropThickness = "taption.decor.handwriting.backdrop_thickness"
        static let soundEffectID = "taption.decor.handwriting.sound_effect_id"
    }

    private let userDefaults: UserDefaults
    private var isBootstrapping = true

    @Published var gapPercent: Int {
        didSet {
            let value = DecorHandwritingPadLayout.clampedGap(gapPercent)
            if value != gapPercent { gapPercent = value }
            userDefaults.set(value, forKey: Keys.gapPercent)
        }
    }

    @Published var maxColumns: Int {
        didSet {
            let clamped = min(max(maxColumns, Self.maxColumnsRange.lowerBound), Self.maxColumnsRange.upperBound)
            if clamped != maxColumns { maxColumns = clamped; return }
            guard !isBootstrapping else { return }
            userDefaults.set(maxColumns, forKey: Keys.maxColumns)
        }
    }

    @Published var maxRows: Int {
        didSet {
            let clamped = min(max(maxRows, Self.maxRowsRange.lowerBound), Self.maxRowsRange.upperBound)
            if clamped != maxRows { maxRows = clamped; return }
            guard !isBootstrapping else { return }
            userDefaults.set(maxRows, forKey: Keys.maxRows)
        }
    }

    @Published var backdropStyle: DecorDrawing.Backdrop.Style {
        didSet {
            guard !isBootstrapping else { return }
            userDefaults.set(backdropStyle.rawValue, forKey: Keys.backdropStyle)
        }
    }

    @Published var backdropColorHex: String {
        didSet {
            let normalized = DecorColor.normalizedHex(backdropColorHex)
            if normalized != backdropColorHex { backdropColorHex = normalized; return }
            guard !isBootstrapping else { return }
            userDefaults.set(backdropColorHex, forKey: Keys.backdropColorHex)
        }
    }

    @Published var backdropOpacity: Double {
        didSet {
            let clamped = min(max(backdropOpacity, Self.backdropOpacityRange.lowerBound), Self.backdropOpacityRange.upperBound)
            if clamped != backdropOpacity { backdropOpacity = clamped; return }
            guard !isBootstrapping else { return }
            userDefaults.set(backdropOpacity, forKey: Keys.backdropOpacity)
        }
    }

    @Published var backdropThickness: Double {
        didSet {
            let clamped = min(max(backdropThickness, Self.backdropThicknessRange.lowerBound), Self.backdropThicknessRange.upperBound)
            if clamped != backdropThickness { backdropThickness = clamped; return }
            guard !isBootstrapping else { return }
            userDefaults.set(backdropThickness, forKey: Keys.backdropThickness)
        }
    }

    @Published var soundEffectID: String? {
        didSet {
            let valid = DecorHandwritingSoundCatalog.preset(for: soundEffectID)?.id
            if valid != soundEffectID { soundEffectID = valid; return }
            guard !isBootstrapping else { return }
            if let valid {
                userDefaults.set(valid, forKey: Keys.soundEffectID)
            } else {
                userDefaults.removeObject(forKey: Keys.soundEffectID)
            }
        }
    }

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let storedCols = userDefaults.object(forKey: Keys.maxColumns) as? Int ?? 6
        let storedRows = userDefaults.object(forKey: Keys.maxRows) as? Int ?? 1
        let storedStyle = userDefaults.string(forKey: Keys.backdropStyle)
            .flatMap(DecorDrawing.Backdrop.Style.init(rawValue:)) ?? .none
        let storedColor = userDefaults.string(forKey: Keys.backdropColorHex) ?? "#000000"
        let storedOpacity = userDefaults.object(forKey: Keys.backdropOpacity) as? Double ?? 0.72
        let storedThickness = userDefaults.object(forKey: Keys.backdropThickness) as? Double ?? 28
        let storedSFX = userDefaults.string(forKey: Keys.soundEffectID)

        self.gapPercent = DecorHandwritingPadLayout.clampedGap(
            userDefaults.object(forKey: Keys.gapPercent) as? Int ?? DecorHandwritingPadLayout.defaultGapPercent)
        self.maxColumns = min(max(storedCols, Self.maxColumnsRange.lowerBound), Self.maxColumnsRange.upperBound)
        self.maxRows = min(max(storedRows, Self.maxRowsRange.lowerBound), Self.maxRowsRange.upperBound)
        self.backdropStyle = storedStyle
        self.backdropColorHex = DecorColor.normalizedHex(storedColor)
        self.backdropOpacity = min(max(storedOpacity, Self.backdropOpacityRange.lowerBound), Self.backdropOpacityRange.upperBound)
        self.backdropThickness = min(max(storedThickness, Self.backdropThicknessRange.lowerBound), Self.backdropThicknessRange.upperBound)
        self.soundEffectID = DecorHandwritingSoundCatalog.preset(for: storedSFX)?.id
        self.isBootstrapping = false
    }

    var backdrop: DecorDrawing.Backdrop? {
        guard backdropStyle != .none else { return nil }
        return DecorDrawing.Backdrop(
            style: backdropStyle,
            colorHex: backdropColorHex,
            opacity: backdropOpacity,
            thickness: backdropThickness
        ).normalized()
    }
}
