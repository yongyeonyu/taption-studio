import CoreGraphics
import Foundation
import TaptionAvatarPolicy

extension Notification.Name {
    /// Posted by the Project menu and phone More menu rows; the editor host
    /// presents the Avatar Packs popup through the model (`AVTPCK1104`), so
    /// `EditorCanvasView` gains no stored closure.
    static let taptionPresentAvatarPackManager = Notification.Name("taption.presentAvatarPackManager")
}

/// One library pack as the popup lists it.
nonisolated struct AvatarPackManagerItem: Equatable, Sendable, Identifiable {
    let manifest: SpeakerAvatarPackManifest
    /// True when a speaker of the open project uses this exact character version.
    let isUsedByOpenProject: Bool

    var id: String { manifest.character.storageToken }
    var character: SpeakerAvatarCharacterReference { manifest.character }
    var displayName: String { manifest.displayName }
    var talkingTileCount: Int { manifest.talkingTiles.count }
    var expressionTileCount: Int { manifest.expressionTiles.count }
    var supportsTalking: Bool { manifest.capabilities.supportsAutomaticTalking }
    /// The row id suffix: stable, free of user content.
    var rowKey: String {
        manifest.character.characterID.lowercased() + "." + manifest.character.versionID.lowercased()
    }
}

/// An exported `.taptionavatar` waiting in the share sheet. Removed when the sheet closes.
nonisolated struct AvatarPackShareItem: Identifiable, Equatable, Sendable {
    let id = UUID()
    let fileURL: URL
}

/// Which file picker the popup should show.
nonisolated enum AvatarPackPickerRequest: Equatable, Sendable {
    /// A square image sheet for the draft; `kind` names the sheet it fills.
    case sheet(SpeakerAvatarPackKind)
    /// One image that replaces a single tile of the draft sheet.
    case tile(SpeakerAvatarPackKind, Int)
    /// A `.taptionavatar` file.
    case packFile
}

/// One sheet of the import draft. The source is kept; every preview is a fresh
/// render with the current adjustment and replacements, so nothing is destroyed
/// until the pack is saved.
nonisolated struct AvatarPackDraftSheet: @unchecked Sendable {
    let kind: SpeakerAvatarPackKind
    let source: SpeakerAvatarSheetSource
    var adjustment: SpeakerAvatarSheetAdjustment = .identity
    var replacements: [Int: CGImage] = [:]
    /// Downsampled render for display.
    var preview: CGImage?
    var diagnostics: SpeakerAvatarSheetDiagnostics?
    var isRendering = false
    /// Tile the owner inspects (shown enlarged); nil shows the whole sheet.
    var focusedTile: Int?

    var hasAdjustment: Bool { !adjustment.isIdentity || !replacements.isEmpty }
}

/// The import flow: one Talking sheet (required) and an optional Expression sheet.
nonisolated struct AvatarPackImportDraft: @unchecked Sendable {
    var displayName: String
    var sheets: [SpeakerAvatarPackKind: AvatarPackDraftSheet]
    var selectedKind: SpeakerAvatarPackKind = .talking

    var selectedSheet: AvatarPackDraftSheet? { sheets[selectedKind] }
    var isRendering: Bool { sheets.values.contains { $0.isRendering } }
    /// Saving needs a rendered Talking sheet whose diagnostics pass the contract
    /// and, when present, an Expression sheet that passes too.
    var canSave: Bool {
        guard !isRendering, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let talking = sheets[.talking]?.diagnostics, talking.passesContract else { return false }
        if let expression = sheets[.expression]?.diagnostics, !expression.passesContract { return false }
        return sheets[.expression] == nil || sheets[.expression]?.diagnostics != nil
    }
}

/// Visible state of the Avatar Packs popup. Published on the main actor before
/// any file or image work starts and after every outcome; the view only renders it.
nonisolated struct AvatarPackManagerState: @unchecked Sendable {
    var items: [AvatarPackManagerItem] = []
    var isLoading = false
    var isWorking = false
    var workingMessage: String?
    /// Catalog-source English; the view localizes and substitutes.
    var message: String?
    var messageReplacements: [String: String] = [:]
    var draft: AvatarPackImportDraft?
    /// Character being renamed or duplicated, with the edited name.
    var renaming: SpeakerAvatarCharacterReference?
    var duplicating: SpeakerAvatarCharacterReference?
    var nameField = ""
    var pendingDeletion: SpeakerAvatarCharacterReference?
    var shareItem: AvatarPackShareItem?
    var picker: AvatarPackPickerRequest?

    var isBusy: Bool { isLoading || isWorking }
    var pendingDeletionItem: AvatarPackManagerItem? {
        guard let pendingDeletion else { return nil }
        return items.first { $0.character == pendingDeletion }
    }
    var editingItem: AvatarPackManagerItem? {
        guard let character = renaming ?? duplicating else { return nil }
        return items.first { $0.character == character }
    }
}
