import Combine
import CoreGraphics
import Foundation
import TaptionAvatarPolicy

/// Owns the Avatar Packs popup (`AVTPCK1104`): the library list, the
/// arbitrary-square import draft (preview, adjustment, tile replacement, save),
/// and rename / duplicate / delete / export / import of `.taptionavatar` files.
/// Image and file work runs in detached tasks; every visible change is published
/// on the main actor before the work starts and after it ends. The model only
/// constructs it, hands it the open project's characters and the log.
@MainActor
final class AvatarPackManagerCoordinator: ObservableObject {
    struct Dependencies {
        var library: SpeakerAvatarPackLibrary
        /// Imported characters the open project's speakers use right now.
        var projectCharacters: @MainActor () -> Set<SpeakerAvatarCharacterReference>
        var log: @MainActor (String, [String: AutomationLogValue]) -> Void
        /// UI-test seam: a square sheet imported in place of the file picker.
        var automationSheetURL: URL?
        var exportDirectoryURL: URL

        init(
            library: SpeakerAvatarPackLibrary = .shared,
            projectCharacters: @escaping @MainActor () -> Set<SpeakerAvatarCharacterReference> = { [] },
            log: @escaping @MainActor (String, [String: AutomationLogValue]) -> Void = { _, _ in },
            automationSheetURL: URL? = nil,
            exportDirectoryURL: URL = FileManager.default.temporaryDirectory
                .appendingPathComponent("AvatarPackExport", isDirectory: true)
        ) {
            self.library = library
            self.projectCharacters = projectCharacters
            self.log = log
            self.automationSheetURL = automationSheetURL
            self.exportDirectoryURL = exportDirectoryURL
        }
    }

    /// Display side of the draft preview; the diagnostics always use the 1,800 render.
    static let previewSide = 600

    @Published private(set) var state: AvatarPackManagerState?
    var dependencies: Dependencies

    private var refreshToken = UUID()
    private var renderTokens: [SpeakerAvatarPackKind: UUID] = [:]

    init(dependencies: Dependencies = Dependencies()) {
        self.dependencies = dependencies
    }

    // MARK: Presentation

    /// Publishes the popup synchronously; the library is read afterwards.
    func present(importPack: Bool = false) {
        guard state == nil || state?.isWorking != true else { return }
        var fresh = AvatarPackManagerState()
        fresh.isLoading = true
        state = fresh
        refresh(importPack: importPack)
    }

    func dismiss() {
        guard state?.isWorking != true else { return }
        refreshToken = UUID()
        renderTokens = [:]
        if let item = state?.shareItem { removeExport(item) }
        state = nil
        dependencies.log("avatar_pack_manager_dismissed", [:])
    }

    func refresh() { refresh(importPack: false) }

    private func refresh(importPack: Bool) {
        guard var current = state else { return }
        current.isLoading = true
        state = current
        let token = UUID()
        refreshToken = token
        let library = dependencies.library
        let projectCharacters = dependencies.projectCharacters()
        Task { [weak self] in
            let manifests = await Task.detached(priority: .userInitiated) {
                library.packStore.importedManifests()
            }.value
            guard let self, self.refreshToken == token, var live = self.state else { return }
            live.isLoading = false
            live.items = manifests.map {
                AvatarPackManagerItem(manifest: $0, isUsedByOpenProject: projectCharacters.contains($0.character))
            }
            self.state = live
            if importPack { self.beginPackFileImport() }
        }
    }

    // MARK: Pickers

    func pickerDismissed() {
        guard var current = state else { return }
        current.picker = nil
        state = current
    }

    /// Routes a picked file to the request that opened the picker.
    func pickerChose(_ url: URL) {
        guard var current = state, let request = current.picker else { return }
        current.picker = nil
        state = current
        switch request {
        case .sheet(let kind): loadSheet(url: url, kind: kind)
        case .tile(let kind, let tile): replaceTile(kind: kind, tile: tile, url: url)
        case .packFile: importPackFile(url: url)
        }
    }

    // MARK: Import draft

    /// Starts or extends the draft with a sheet. The UI-test seam bypasses the
    /// picker; otherwise the picker opens for the chosen sheet kind.
    func beginSheetImport(kind: SpeakerAvatarPackKind) {
        guard var current = state, !current.isBusy else { return }
        if let seam = dependencies.automationSheetURL {
            loadSheet(url: seam, kind: kind)
            return
        }
        current.picker = .sheet(kind)
        state = current
    }

    func loadSheet(url: URL, kind: SpeakerAvatarPackKind) {
        guard var current = state, !current.isBusy else { return }
        current.isWorking = true
        current.workingMessage = AppUIStrings.avatarPackManagerWorkingMessage
        current.message = nil
        current.messageReplacements = [:]
        state = current
        let fallbackName = url.deletingPathExtension().lastPathComponent
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try SpeakerAvatarSheetNormalizer.loadSource(url: url) }
            }.value
            guard let self, var live = self.state else { return }
            live.isWorking = false
            live.workingMessage = nil
            switch result {
            case .success(let source):
                var sheet = AvatarPackDraftSheet(kind: kind, source: source)
                sheet.isRendering = true
                if var draft = live.draft {
                    draft.sheets[kind] = sheet
                    draft.selectedKind = kind
                    live.draft = draft
                } else {
                    live.draft = AvatarPackImportDraft(
                        displayName: SpeakerAvatarImageSheetStore.fileSafeDisplayName(fallbackName),
                        sheets: [kind: sheet],
                        selectedKind: kind
                    )
                }
                self.state = live
                self.dependencies.log("avatar_pack_sheet_loaded", [
                    "kind": .string(kind.rawValue),
                    "declared_width": .int(source.declaredPixelWidth),
                    "declared_height": .int(source.declaredPixelHeight),
                    "downsampled": .bool(source.wasDownsampled)
                ])
                self.scheduleRender(kind: kind)
            case .failure(let error):
                (live.message, live.messageReplacements) = AppUIStrings.avatarPackFailure(error)
                self.state = live
                self.dependencies.log("avatar_pack_sheet_rejected", [
                    "kind": .string(kind.rawValue),
                    "reason": .string(String(describing: error))
                ])
            }
        }
    }

    func setDraftName(_ name: String) {
        guard var current = state, var draft = current.draft else { return }
        draft.displayName = name
        current.draft = draft
        state = current
    }

    func selectDraftSheet(_ kind: SpeakerAvatarPackKind) {
        guard var current = state, var draft = current.draft, draft.sheets[kind] != nil else { return }
        draft.selectedKind = kind
        current.draft = draft
        state = current
    }

    func removeExpressionSheet() {
        guard var current = state, var draft = current.draft, !current.isWorking else { return }
        draft.sheets[.expression] = nil
        draft.selectedKind = .talking
        renderTokens[.expression] = nil
        current.draft = draft
        state = current
    }

    func setAdjustment(_ adjustment: SpeakerAvatarSheetAdjustment, kind: SpeakerAvatarPackKind) {
        guard var current = state, var draft = current.draft, var sheet = draft.sheets[kind] else { return }
        let clamped = adjustment.clamped
        guard sheet.adjustment != clamped else { return }
        sheet.adjustment = clamped
        draft.sheets[kind] = sheet
        current.draft = draft
        state = current
        scheduleRender(kind: kind)
    }

    func resetAdjustment(kind: SpeakerAvatarPackKind) {
        guard var current = state, var draft = current.draft, var sheet = draft.sheets[kind] else { return }
        guard sheet.hasAdjustment else { return }
        sheet.adjustment = .identity
        sheet.replacements = [:]
        draft.sheets[kind] = sheet
        current.draft = draft
        state = current
        scheduleRender(kind: kind)
    }

    func focusTile(_ tile: Int?, kind: SpeakerAvatarPackKind) {
        guard var current = state, var draft = current.draft, var sheet = draft.sheets[kind] else { return }
        sheet.focusedTile = tile.flatMap { SpeakerAvatarTileSelection.validTileRange.contains($0) ? $0 : nil }
        draft.sheets[kind] = sheet
        current.draft = draft
        state = current
    }

    func beginTileReplacement(kind: SpeakerAvatarPackKind, tile: Int) {
        guard var current = state, !current.isBusy, current.draft?.sheets[kind] != nil,
              SpeakerAvatarTileSelection.validTileRange.contains(tile) else { return }
        current.picker = .tile(kind, tile)
        state = current
    }

    func replaceTile(kind: SpeakerAvatarPackKind, tile: Int, url: URL) {
        guard var current = state, !current.isBusy, current.draft?.sheets[kind] != nil else { return }
        current.isWorking = true
        current.workingMessage = AppUIStrings.avatarPackManagerWorkingMessage
        current.message = nil
        current.messageReplacements = [:]
        state = current
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try SpeakerAvatarSheetNormalizer.loadTileReplacement(url: url) }
            }.value
            guard let self, var live = self.state else { return }
            live.isWorking = false
            live.workingMessage = nil
            switch result {
            case .success(let image):
                if var draft = live.draft, var sheet = draft.sheets[kind] {
                    sheet.replacements[tile] = image
                    draft.sheets[kind] = sheet
                    live.draft = draft
                }
                self.state = live
                self.dependencies.log("avatar_pack_tile_replaced", ["kind": .string(kind.rawValue), "tile": .int(tile)])
                self.scheduleRender(kind: kind)
            case .failure(let error):
                (live.message, live.messageReplacements) = AppUIStrings.avatarPackFailure(error)
                self.state = live
            }
        }
    }

    func clearTileReplacement(kind: SpeakerAvatarPackKind, tile: Int) {
        guard var current = state, var draft = current.draft, var sheet = draft.sheets[kind],
              sheet.replacements[tile] != nil else { return }
        sheet.replacements[tile] = nil
        draft.sheets[kind] = sheet
        current.draft = draft
        state = current
        scheduleRender(kind: kind)
    }

    func cancelDraft() {
        guard var current = state, !current.isWorking else { return }
        current.draft = nil
        renderTokens = [:]
        state = current
        dependencies.log("avatar_pack_draft_discarded", [:])
    }

    /// Renders the 1,800 sheet for diagnostics and a 600 preview for display,
    /// off the main actor; the newest request for a sheet wins.
    private func scheduleRender(kind: SpeakerAvatarPackKind) {
        guard var current = state, var draft = current.draft, var sheet = draft.sheets[kind] else { return }
        sheet.isRendering = true
        draft.sheets[kind] = sheet
        current.draft = draft
        state = current
        let token = UUID()
        renderTokens[kind] = token
        let input = RenderInput(source: sheet.source, adjustment: sheet.adjustment, replacements: sheet.replacements)
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { () throws -> RenderOutput in
                    let full = try SpeakerAvatarSheetNormalizer.render(
                        source: input.source, adjustment: input.adjustment, replacements: input.replacements
                    )
                    let diagnostics = try SpeakerAvatarSheetNormalizer.diagnostics(of: full, kind: kind)
                    let preview = try SpeakerAvatarSheetNormalizer.render(
                        source: input.source, adjustment: input.adjustment, replacements: input.replacements,
                        outputSide: AvatarPackManagerCoordinator.previewSide
                    )
                    return RenderOutput(preview: preview, diagnostics: diagnostics)
                }
            }.value
            guard let self, self.renderTokens[kind] == token,
                  var live = self.state, var draft = live.draft, var sheet = draft.sheets[kind] else { return }
            sheet.isRendering = false
            switch result {
            case .success(let output):
                sheet.preview = output.preview
                sheet.diagnostics = output.diagnostics
            case .failure(let error):
                (live.message, live.messageReplacements) = AppUIStrings.avatarPackFailure(error)
            }
            draft.sheets[kind] = sheet
            live.draft = draft
            self.state = live
        }
    }

    private struct RenderInput: @unchecked Sendable {
        let source: SpeakerAvatarSheetSource
        let adjustment: SpeakerAvatarSheetAdjustment
        let replacements: [Int: CGImage]
    }

    private struct RenderOutput: @unchecked Sendable {
        let preview: CGImage
        let diagnostics: SpeakerAvatarSheetDiagnostics
    }

    /// Renders both sheets at full size, writes them beside each other and
    /// imports through the same path as a hand-made 1,800 sheet, so the pack
    /// gets the usual content-fingerprint version.
    func saveDraft() {
        guard var current = state, !current.isBusy, let draft = current.draft, draft.canSave,
              let talking = draft.sheets[.talking] else { return }
        current.isWorking = true
        current.workingMessage = AppUIStrings.avatarPackManagerSavingMessage
        current.message = nil
        current.messageReplacements = [:]
        state = current
        let name = draft.displayName
        let talkingInput = RenderInput(source: talking.source, adjustment: talking.adjustment, replacements: talking.replacements)
        let expressionInput = draft.sheets[.expression].map {
            RenderInput(source: $0.source, adjustment: $0.adjustment, replacements: $0.replacements)
        }
        let library = dependencies.library
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { () throws -> SpeakerAvatarPackManifest in
                    let fileManager = FileManager.default
                    let directory = fileManager.temporaryDirectory
                        .appendingPathComponent("avatar-pack-draft-\(UUID().uuidString)", isDirectory: true)
                    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
                    defer { try? fileManager.removeItem(at: directory) }
                    func write(_ input: RenderInput, _ kind: SpeakerAvatarPackKind) throws -> URL {
                        let image = try SpeakerAvatarSheetNormalizer.render(
                            source: input.source, adjustment: input.adjustment, replacements: input.replacements
                        )
                        guard let png = SpeakerAvatarSheetNormalizer.pngData(image) else {
                            throw SpeakerAvatarSheetNormalizerError.renderFailed
                        }
                        let url = directory.appendingPathComponent("\(kind.rawValue).png")
                        try png.write(to: url, options: .atomic)
                        return url
                    }
                    let talkingURL = try write(talkingInput, .talking)
                    let expressionURL = try expressionInput.map { try write($0, .expression) }
                    return try library.imageSheetStore.importPack(
                        talkingURL: talkingURL,
                        expressionURL: expressionURL,
                        displayName: name
                    )
                }
            }.value
            guard let self, var live = self.state else { return }
            live.isWorking = false
            live.workingMessage = nil
            switch result {
            case .success(let manifest):
                live.draft = nil
                live.message = AppUIStrings.avatarPackManagerSavedMessage
                live.messageReplacements = [:]
                self.renderTokens = [:]
                self.state = live
                self.dependencies.log("avatar_pack_saved", [
                    "character": .string(manifest.character.characterID),
                    "talking_tiles": .int(manifest.talkingTiles.count),
                    "expression_tiles": .int(manifest.expressionTiles.count)
                ])
                self.refresh()
            case .failure(let error):
                (live.message, live.messageReplacements) = AppUIStrings.avatarPackFailure(error)
                self.state = live
                self.dependencies.log("avatar_pack_save_failed", ["reason": .string(String(describing: error))])
            }
        }
    }

    // MARK: Rename / duplicate

    func beginRename(_ character: SpeakerAvatarCharacterReference) {
        guard var current = state, !current.isBusy,
              let item = current.items.first(where: { $0.character == character }) else { return }
        current.renaming = character
        current.duplicating = nil
        current.pendingDeletion = nil
        current.nameField = item.displayName
        current.message = nil
        current.messageReplacements = [:]
        state = current
    }

    func beginDuplicate(_ character: SpeakerAvatarCharacterReference) {
        guard var current = state, !current.isBusy,
              let item = current.items.first(where: { $0.character == character }) else { return }
        current.duplicating = character
        current.renaming = nil
        current.pendingDeletion = nil
        current.nameField = item.displayName + " 2"
        current.message = nil
        current.messageReplacements = [:]
        state = current
    }

    func setNameField(_ value: String) {
        guard var current = state else { return }
        current.nameField = value
        state = current
    }

    func cancelNameEdit() {
        guard var current = state else { return }
        current.renaming = nil
        current.duplicating = nil
        state = current
    }

    func confirmNameEdit() {
        guard let current = state, !current.isBusy else { return }
        if let character = current.renaming {
            run(message: AppUIStrings.avatarPackManagerRenamedMessage, event: "avatar_pack_renamed", character: character) {
                [library = dependencies.library, name = current.nameField] in
                _ = try library.rename(character, to: name)
            }
        } else if let character = current.duplicating {
            run(message: AppUIStrings.avatarPackManagerDuplicatedMessage, event: "avatar_pack_duplicated", character: character) {
                [library = dependencies.library, name = current.nameField] in
                _ = try library.duplicate(character, displayName: name)
            }
        }
    }

    // MARK: Delete

    func requestDeletion(_ character: SpeakerAvatarCharacterReference) {
        guard var current = state, !current.isBusy, current.items.contains(where: { $0.character == character }) else { return }
        current.pendingDeletion = character
        current.renaming = nil
        current.duplicating = nil
        current.message = nil
        current.messageReplacements = [:]
        state = current
    }

    func cancelDeletion() {
        guard var current = state else { return }
        current.pendingDeletion = nil
        state = current
    }

    func confirmDeletion() {
        guard let current = state, !current.isBusy, let character = current.pendingDeletion else { return }
        run(message: AppUIStrings.avatarPackManagerDeletedMessage, event: "avatar_pack_deleted", character: character) {
            [library = dependencies.library] in
            try library.delete(character)
        }
    }

    // MARK: Export / import pack file

    func export(_ character: SpeakerAvatarCharacterReference) {
        guard var current = state, !current.isBusy, current.shareItem == nil,
              current.items.contains(where: { $0.character == character }) else { return }
        current.isWorking = true
        current.workingMessage = AppUIStrings.avatarPackManagerExportingMessage
        current.message = nil
        current.messageReplacements = [:]
        state = current
        let library = dependencies.library
        let directory = dependencies.exportDirectoryURL.appendingPathComponent(UUID().uuidString, isDirectory: true)
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try library.export(character, to: directory) }
            }.value
            guard let self, var live = self.state else { return }
            live.isWorking = false
            live.workingMessage = nil
            switch result {
            case .success(let url):
                live.shareItem = AvatarPackShareItem(fileURL: url)
                self.state = live
                self.dependencies.log("avatar_pack_exported", ["character": .string(character.characterID)])
            case .failure(let error):
                try? FileManager.default.removeItem(at: directory)
                (live.message, live.messageReplacements) = AppUIStrings.avatarPackFailure(error)
                self.state = live
            }
        }
    }

    /// The share sheet closed: the temporary file goes away.
    func shareFinished() {
        guard var current = state, let item = current.shareItem else { return }
        current.shareItem = nil
        state = current
        removeExport(item)
        dependencies.log("avatar_pack_share_finished", [:])
    }

    private func removeExport(_ item: AvatarPackShareItem) {
        let directory = item.fileURL.deletingLastPathComponent()
        Task.detached(priority: .utility) {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    func beginPackFileImport() {
        guard var current = state, !current.isBusy else { return }
        current.picker = .packFile
        state = current
    }

    func importPackFile(url: URL) {
        guard let current = state, !current.isBusy else { return }
        run(message: AppUIStrings.avatarPackManagerImportedPackMessage, event: "avatar_pack_file_imported", character: nil) {
            [library = dependencies.library] in
            _ = try library.importPackFile(at: url)
        }
    }

    // MARK: Shared library operation runner

    /// Runs one library operation off the main actor, then publishes the
    /// outcome and re-reads the list so the row really reflects what happened.
    private func run(
        message: String,
        event: String,
        character: SpeakerAvatarCharacterReference?,
        _ operation: @escaping @Sendable () throws -> Void
    ) {
        guard var current = state, !current.isBusy else { return }
        current.isWorking = true
        current.workingMessage = AppUIStrings.avatarPackManagerWorkingMessage
        current.renaming = nil
        current.duplicating = nil
        current.pendingDeletion = nil
        current.message = nil
        current.messageReplacements = [:]
        state = current
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Result { try operation() }
            }.value
            guard let self, var live = self.state else { return }
            live.isWorking = false
            live.workingMessage = nil
            switch result {
            case .success:
                live.message = message
                live.messageReplacements = [:]
                self.state = live
                var fields: [String: AutomationLogValue] = [:]
                if let character { fields["character"] = .string(character.characterID) }
                self.dependencies.log(event, fields)
                self.refresh()
            case .failure(let error):
                (live.message, live.messageReplacements) = AppUIStrings.avatarPackFailure(error)
                self.state = live
                self.dependencies.log(event + "_failed", ["reason": .string(String(describing: error))])
            }
        }
    }
}

extension AvatarPackManagerCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \AvatarPackManagerCoordinator.state,
            \AvatarPackManagerCoordinator._state
        ]
    }
}
