import Foundation
import Testing
import UIKit
@testable import Taption

/// Owner 2026-07-29 (A): "도움말 목록과 `discoverabilityTitle`을 같은 원본에서
/// 뽑게 해서 둘이 영원히 어긋나지 않게 / 해주고 단축키는 하나의 소스코드 파일에
/// 모아줘."
///
/// The consolidation's real deliverable is this file. It proves:
///
///   * adding ONE catalog record lands in the help sheet AND the ⌘ HUD with no
///     second edit (`derivation` tests, run over a synthetic catalog);
///   * nothing was lost in the refactor (`baseline` tests, stated independently
///     of the catalog so the catalog cannot vouch for itself);
///   * no hand-written list or `UIKeyCommand` can come back (`source scan`);
///   * every registered shortcut is exposed to the HUD — no "important only"
///     filter.
@Suite struct KeyboardShortcutCatalogTests {

    // MARK: - Derivation: one record, both surfaces

    /// A brand-new shortcut declared ONLY in the catalog appears in the help
    /// sections and in the responder's command list carrying the same title. This
    /// is the executable form of "영원히 어긋나지 않게".
    @Test func aNewCatalogRecordReachesBothTheHelpListAndTheDiscoverabilityHUD() throws {
        let invented = KeyboardShortcutCatalog.Shortcut(
            id: "invented_shortcut",
            sectionID: "editing",
            keys: ["⌘K"],
            titleKey: "shortcuts.invented",
            titleFallback: "Invented shortcut",
            bindings: [
                KeyboardShortcutCatalog.Binding(
                    id: "global.invented",
                    host: .global,
                    input: .character("k"),
                    modifiers: [.command]
                )
            ]
        )
        let extended = KeyboardShortcutCatalog.shortcuts + [invented]

        // 1. Help sheet.
        let sections = KeyboardShortcutCatalog.helpSections(from: extended)
        let editing = try #require(sections.first { $0.id == "editing" })
        let row = try #require(editing.entries.first { $0.id == "invented_shortcut" })
        #expect(row.keys == ["⌘K"])
        #expect(row.localizationKey == "shortcuts.invented")
        #expect(row.fallbackLabel == "Invented shortcut")

        // 2. ⌘ HUD title, carried on the UIKeyCommand spec.
        let specs = KeyboardShortcutCatalog.keyCommandSpecs(
            host: .global,
            availability: .always,
            from: extended
        )
        let spec = try #require(specs.first { $0.id == "global.invented" })
        #expect(spec.titleKey == row.localizationKey)
        #expect(spec.titleFallback == row.fallbackLabel)

        // 3. …and the HUD text is literally the help row's text.
        let command = KeyboardShortcutCommandFactory.makeCommand(
            spec: spec,
            action: #selector(UIView.layoutSubviews),
            localization: .english
        )
        #expect(command.discoverabilityTitle == "Invented shortcut")
        #expect(command.input == "k")
        #expect(command.modifierFlags == [.command])

        // 4. …and it is HUD-exposed, i.e. no filter dropped it.
        #expect(
            KeyboardShortcutCatalog.discoverabilityTitleKeys(from: extended)
                .contains("shortcuts.invented")
        )
    }

    /// A record with no `UIKeyCommand` (a `pressesBegan` shortcut such as Tab or
    /// F2) still gets a help row — it just cannot get a HUD title, because UIKit
    /// only shows the HUD for `UIKeyCommand`s.
    @Test func aBindinglessRecordStillGetsAHelpRowButNoCommand() throws {
        let documentationOnly = KeyboardShortcutCatalog.Shortcut(
            id: "documented_only",
            sectionID: "markers",
            keys: ["N"],
            titleKey: "shortcuts.documented_only",
            titleFallback: "Documented only",
            bindings: []
        )
        let extended = KeyboardShortcutCatalog.shortcuts + [documentationOnly]
        let sections = KeyboardShortcutCatalog.helpSections(from: extended)
        let markers = try #require(sections.first { $0.id == "markers" })
        let markerIDs = markers.entries.map(\.id)
        #expect(markerIDs.contains("documented_only"))
        for availability in KeyboardShortcutCatalog.Availability.allCases {
            for host in KeyboardShortcutCatalog.Host.allCases {
                let specs = KeyboardShortcutCatalog.keyCommandSpecs(
                    host: host,
                    availability: availability,
                    from: extended
                )
                let specIDs = specs.map(\.id)
                #expect(!specIDs.contains("documented_only"))
            }
        }
        #expect(
            !KeyboardShortcutCatalog.discoverabilityTitleKeys(from: extended)
                .contains("shortcuts.documented_only")
        )
    }

    // MARK: - HUD exposure: everything, no filter

    /// Owner 2026-07-29: "⌘ HUD에 28개 전부 노출 … 일부만 노출하는 필터를 넣지
    /// 마라." Every registered binding must produce a titled command; adding any
    /// "important only" filter makes these counts disagree.
    @Test func everyRegisteredBindingIsExposedToTheDiscoverabilityHUD() {
        var exposed = 0
        for host in KeyboardShortcutCatalog.Host.allCases {
            for availability in KeyboardShortcutCatalog.Availability.allCases {
                let specs = KeyboardShortcutCatalog.keyCommandSpecs(
                    host: host,
                    availability: availability
                )
                for spec in specs {
                    #expect(!spec.titleKey.isEmpty)
                    #expect(!spec.titleFallback.isEmpty)
                }
                exposed += specs.count
            }
        }
        #expect(exposed == KeyboardShortcutCatalog.allBindings().count)
    }

    @Test func everyConstructedCommandCarriesADiscoverabilityTitle() throws {
        for host in KeyboardShortcutCatalog.Host.allCases {
            for availability in KeyboardShortcutCatalog.Availability.allCases {
                for spec in KeyboardShortcutCatalog.keyCommandSpecs(
                    host: host,
                    availability: availability
                ) {
                    let command = KeyboardShortcutCommandFactory.makeCommand(
                        spec: spec,
                        action: #selector(UIView.layoutSubviews),
                        localization: .english
                    )
                    let title = try #require(command.discoverabilityTitle)
                    #expect(!title.isEmpty)
                }
            }
        }
    }

    /// Every HUD title key is authored in the Language catalog in Korean too, so
    /// the HUD is not half-English on a Korean device.
    @Test func everyDiscoverabilityTitleIsLocalizedInKorean() throws {
        for key in Set(KeyboardShortcutCatalog.discoverabilityTitleKeys()) {
            let shortcut = try #require(
                KeyboardShortcutCatalog.shortcuts.first { $0.titleKey == key }
            )
            let korean = AppUILocalization(language: .korean).text(
                key: key,
                source: shortcut.titleFallback
            )
            #expect(!korean.isEmpty)
            #expect(
                korean != shortcut.titleFallback,
                "\(key) has no Korean text in Language/screens/help.json"
            )
        }
    }

    // MARK: - Baseline: nothing was lost in the consolidation

    /// The exact chords the two responders built BEFORE the consolidation, typed
    /// out independently of the catalog. If a refactor quietly drops one, this
    /// disagrees. Format: `host|input|modifierRawValue`.
    private static let preConsolidationChords: Set<String> = [
        // GlobalKeyboardShortcutResponder — 18 constructions
        "global|\(UIKeyCommand.inputEscape)|0",
        "global|z|\(UIKeyModifierFlags.command.rawValue)",
        "global|z|\(UIKeyModifierFlags([.command, .shift]).rawValue)",
        "global|y|\(UIKeyModifierFlags.command.rawValue)",
        "global|b|\(UIKeyModifierFlags.command.rawValue)",
        "global|[|\(UIKeyModifierFlags.alternate.rawValue)",
        "global|]|\(UIKeyModifierFlags.alternate.rawValue)",
        "global|\(UIKeyCommand.inputLeftArrow)|\(UIKeyModifierFlags([.command, .alternate]).rawValue)",
        "global|\(UIKeyCommand.inputRightArrow)|\(UIKeyModifierFlags([.command, .alternate]).rawValue)",
        "global|\(UIKeyCommand.inputLeftArrow)|0",
        "global|\(UIKeyCommand.inputRightArrow)|0",
        "global|\(UIKeyCommand.inputUpArrow)|0",
        "global|\(UIKeyCommand.inputDownArrow)|0",
        "global|\r|0",
        "global| |0",
        // SubtitleMultilineUITextView — 15 constructions
        "subtitleTextInput|\(UIKeyCommand.inputEscape)|0",
        "subtitleTextInput|\r|0",
        "subtitleTextInput|\r|\(UIKeyModifierFlags.shift.rawValue)",
        "subtitleTextInput|z|\(UIKeyModifierFlags.command.rawValue)",
        "subtitleTextInput|z|\(UIKeyModifierFlags([.command, .shift]).rawValue)",
        "subtitleTextInput|y|\(UIKeyModifierFlags.command.rawValue)",
        "subtitleTextInput|b|\(UIKeyModifierFlags.command.rawValue)",
        "subtitleTextInput|[|\(UIKeyModifierFlags.alternate.rawValue)",
        "subtitleTextInput|]|\(UIKeyModifierFlags.alternate.rawValue)",
        "subtitleTextInput|\(UIKeyCommand.inputLeftArrow)|\(UIKeyModifierFlags([.command, .alternate]).rawValue)",
        "subtitleTextInput|\(UIKeyCommand.inputRightArrow)|\(UIKeyModifierFlags([.command, .alternate]).rawValue)",
        "subtitleTextInput|\(UIKeyCommand.inputLeftArrow)|\(UIKeyModifierFlags.shift.rawValue)",
        "subtitleTextInput|\(UIKeyCommand.inputRightArrow)|\(UIKeyModifierFlags.shift.rawValue)",
        "subtitleTextInput|\(UIKeyCommand.inputUpArrow)|\(UIKeyModifierFlags.shift.rawValue)",
        "subtitleTextInput|\(UIKeyCommand.inputDownArrow)|\(UIKeyModifierFlags.shift.rawValue)"
    ]

    private static func chordSignature(_ binding: KeyboardShortcutCatalog.Binding) -> String {
        "\(binding.host.rawValue)|\(binding.input.uiKeyCommandInput)|\(binding.modifiers.uiKeyModifierFlags.rawValue)"
    }

    @Test func consolidationLostNoChord() {
        let catalogChords = Set(
            KeyboardShortcutCatalog.allBindings().map(Self.chordSignature)
        )
        #expect(catalogChords == Self.preConsolidationChords.union([
            "subtitleTextInput|\(UIKeyCommand.inputUpArrow)|0",
            "subtitleTextInput|\(UIKeyCommand.inputDownArrow)|0",
            "global|\(UIKeyCommand.inputLeftArrow)|\(UIKeyModifierFlags.shift.rawValue)",
            "global|\(UIKeyCommand.inputRightArrow)|\(UIKeyModifierFlags.shift.rawValue)"
        ]))
    }

    /// 18 (`GlobalKeyboardShortcutResponder`) + 15 (`SubtitleMultilineUITextView`)
    /// `UIKeyCommand` constructions existed before the consolidation.
    /// KEY011A394 adds two plain text-arrow bindings; KEY011M395 adds two
    /// global Shift-arrow bindings. The chord
    /// SET above is smaller (the two responders share chords with different
    /// availabilities), so the count is pinned separately.
    @Test func consolidationKeptTheExactCommandCount() {
        let bindings = KeyboardShortcutCatalog.allBindings()
        #expect(bindings.count == 37)
        #expect(bindings.filter { $0.host == .global }.count == 20)
        #expect(bindings.filter { $0.host == .subtitleTextInput }.count == 17)
        #expect(Set(bindings.map(\.id)).count == bindings.count)
    }

    /// Availability split matches the pre-consolidation `keyCommands` branches:
    /// 9 unconditional + 3 split-popup + 5 merge-popup + 1 Space.
    @Test func globalAvailabilitySplitMatchesTheOriginalBranches() {
        func count(_ availability: KeyboardShortcutCatalog.Availability) -> Int {
            KeyboardShortcutCatalog.keyCommandSpecs(
                host: .global,
                availability: availability
            ).count
        }
        #expect(count(.always) == 9)
        #expect(count(.subtitleSplitPopup) == 3)
        #expect(count(.subtitleMergePopup) == 5)
        #expect(count(.interactiveOnly) == 3)
        #expect(
            KeyboardShortcutCatalog
                .keyCommandSpecs(host: .subtitleTextInput, availability: .always)
                .count == 17
        )
    }

    /// Historic per-host priority quirk: Esc is priority-owned globally but left
    /// to the system inside the text view, and Space never was priority-owned.
    @Test func systemPriorityFlagsSurvivedTheMove() throws {
        let bindings = KeyboardShortcutCatalog.allBindings()
        let globalEscape = try #require(bindings.first { $0.id == "global.escape" })
        let textEscape = try #require(bindings.first { $0.id == "text.escape" })
        let space = try #require(bindings.first { $0.id == "global.space" })
        #expect(globalEscape.wantsPriorityOverSystemBehavior)
        #expect(!textEscape.wantsPriorityOverSystemBehavior)
        #expect(!space.wantsPriorityOverSystemBehavior)
        let others = bindings.filter { binding in
            binding.id != "text.escape" && binding.id != "global.space"
        }
        let unprioritized = others.filter { !$0.wantsPriorityOverSystemBehavior }
        #expect(unprioritized.isEmpty)
    }

    // MARK: - Wiring: every binding has a handler

    @Test func everyGlobalBindingHasASelector() {
        for id in KeyboardShortcutCatalog.bindingIDs(host: .global) {
            #expect(
                GlobalKeyboardShortcutResponder.selector(forBindingID: id) != nil,
                "global binding \(id) has no selector"
            )
        }
    }

    @Test func everySubtitleTextInputBindingHasASelector() {
        for id in KeyboardShortcutCatalog.bindingIDs(host: .subtitleTextInput) {
            #expect(
                SubtitleMultilineUITextView.selector(forBindingID: id) != nil,
                "text binding \(id) has no selector"
            )
        }
    }

    /// The reverse direction: an orphan selector case left behind after a binding
    /// is deleted. The switch is source-scanned because Swift cannot enumerate it.
    @Test func noSelectorCaseIsOrphaned() throws {
        try assertSelectorCasesMatchCatalog(
            relativePath: "Taption/UI/Release/GlobalKeyboardShortcutView.swift",
            host: .global
        )
        try assertSelectorCasesMatchCatalog(
            relativePath: "Taption/UI/Release/SubtitleMultilineUITextView.swift",
            host: .subtitleTextInput
        )
    }

    // MARK: - Source scan: the old duplication cannot come back

    /// `KeyboardShortcutCommandFactory` is the only `UIKeyCommand(` construction
    /// in the app. A responder that hand-rolls one again bypasses the catalog and
    /// ships with no help row and no HUD title — exactly the drift this track
    /// removed.
    @Test func keyCommandsAreConstructedOnlyFromTheCatalog() throws {
        let appRoot = Self.iosRoot.appendingPathComponent("Taption")
        var offenders: [String] = []
        let allowed = "UX/Release/KeyboardShortcutCatalog.swift"
        let enumerator = try #require(
            FileManager.default.enumerator(
                at: appRoot,
                includingPropertiesForKeys: nil
            )
        )
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let relative = url.path.replacingOccurrences(
                of: appRoot.path + "/",
                with: ""
            )
            guard relative != allowed else { continue }
            let source = try String(contentsOf: url, encoding: .utf8)
            if source.contains("UIKeyCommand(") {
                offenders.append(relative)
            }
        }
        #expect(
            offenders.isEmpty,
            "hand-written UIKeyCommand outside the catalog: \(offenders)"
        )
    }

    /// The help sheet renders the derived catalog. A hardcoded row list creeping
    /// back into either the view or the reference type fails here.
    @Test func theHelpSheetHasNoHardcodedShortcutList() throws {
        let view = try Self.source("Taption/UI/Release/KeyboardShortcutsHelpView.swift")
        #expect(view.contains("KeyboardShortcutCatalog.helpSections(overrides: overrides)"))
        #expect(!view.contains("KeyboardShortcutReference.Entry("))
        #expect(!view.contains("KeyboardShortcutReference.Section("))

        let reference = try Self.source("Taption/UX/Release/KeyboardShortcutReference.swift")
        #expect(reference.contains("KeyboardShortcutCatalog.helpSections()"))
        // The declarations survive; the DATA must not.
        #expect(!reference.contains("localizationKey: \"shortcuts."))
    }

    @Test func helpSectionsAreDerivedNotDuplicated() {
        #expect(KeyboardShortcutReference.sections == KeyboardShortcutCatalog.helpSections())
        #expect(
            KeyboardShortcutReference.totalEntryCount
                == KeyboardShortcutCatalog.shortcuts.count
        )
    }

    /// Section order in the help sheet follows the declared section order, and no
    /// shortcut points at a section that does not exist (which would silently drop
    /// its row).
    @Test func everyShortcutBelongsToADeclaredSection() {
        let declared = Set(KeyboardShortcutCatalog.sectionSpecs.map(\.id))
        for shortcut in KeyboardShortcutCatalog.shortcuts {
            #expect(
                declared.contains(shortcut.sectionID),
                "\(shortcut.id) points at unknown section \(shortcut.sectionID)"
            )
        }
        let rendered = KeyboardShortcutCatalog.helpSections().map(\.id)
        let usedSectionIDs = Set(KeyboardShortcutCatalog.shortcuts.map(\.sectionID))
        let expectedOrder = KeyboardShortcutCatalog.sectionSpecs
            .map(\.id)
            .filter { usedSectionIDs.contains($0) }
        #expect(rendered == expectedOrder)
    }

    @Test func shortcutIdentifiersAndTitleKeysAreWellFormed() {
        let ids = KeyboardShortcutCatalog.shortcuts.map(\.id)
        #expect(Set(ids).count == ids.count)
        for shortcut in KeyboardShortcutCatalog.shortcuts {
            #expect(!shortcut.keys.isEmpty)
            let emptyCaps = shortcut.keys.filter(\.isEmpty)
            #expect(emptyCaps.isEmpty)
            #expect(shortcut.titleKey.hasPrefix("shortcuts."))
            #expect(!shortcut.titleFallback.isEmpty)
        }
    }

    @Test func helpShowsSeparatedCombinationKeysAndBriefTitles() throws {
        let entries = Dictionary(uniqueKeysWithValues: KeyboardShortcutCatalog.helpSections()
            .flatMap(\.entries)
            .map { ($0.id, $0) })
        let softBreak = try #require(entries["soft_break"])
        let undoRedo = try #require(entries["undo_redo"])
        let moveClip = try #require(entries["move_clip"])
        #expect(softBreak.keys == ["⇧+Return"])
        #expect(undoRedo.keys == ["⌘+Z", "⇧+⌘+Z / ⌘+Y"])
        #expect(moveClip.keys == ["⌘+⌥+←", "⌘+⌥+→"])
        #expect(KeyboardShortcutCatalog.helpDisplayString(for: .init(
            keyInput: "g", modifiers: [.command, .shift]
        )) == "⌘+⇧+G")
        #expect(KeyboardShortcutCatalog.helpDisplayString(for: .init(
            keyInput: "space", modifiers: []
        )) == "Space")
        for entry in entries.values {
            #expect(!entry.fallbackLabel.contains("\n"))
            #expect(entry.fallbackLabel.count <= 32)
        }
    }

    @Test func remappingKeepsDirectionsSeparateAndDerivesHelpAndHUDFromOneChord() throws {
        let override = KeyboardShortcutCatalog.Override(
            actionID: "step_frame_next",
            chord: SpecialButtonKeyChord(keyInput: "g", modifiers: [.command])
        )
        let sections = KeyboardShortcutCatalog.helpSections(overrides: [override])
        let entry = try #require(sections.flatMap(\.entries).first { $0.id == "step_frame" })
        #expect(entry.keys == ["←", "⌘+G"])
        let spec = try #require(KeyboardShortcutCatalog.effectiveKeyCommandSpecs(
            host: .global,
            availability: .interactiveOnly,
            overrides: [override]
        ).first { $0.id == "override.global.step_frame_next" })
        #expect(spec.input.uiKeyCommandInput == "g")
        #expect(spec.modifiers.uiKeyModifierFlags == [.command])
        #expect(spec.titleKey == "shortcuts.step_frame.next")
        #expect(KeyboardShortcutCatalog.remappableActions.filter { $0.id.hasPrefix("step_frame_") }.count == 2)
    }

    @Test func projectConflictsSuspendOnlyTheOccupiedAppShortcut() {
        let play = KeyboardShortcutCatalog.Override(
            actionID: "play_pause",
            chord: .init(keyInput: "q", modifiers: [.command])
        )
        let marker = KeyboardShortcutCatalog.Override(
            actionID: "toggle_marker",
            chord: .init(keyInput: "r", modifiers: [.command])
        )
        let saved = [play, marker]
        #expect(KeyboardShortcutCatalog.activeOverrides(
            from: saved, projectChords: [play.chord]
        ) == [marker])
        #expect(KeyboardShortcutCatalog.activeOverrides(
            from: saved, projectChords: []
        ) == saved)
        #expect(KeyboardShortcutCatalog.validationError(for: saved) == nil)
    }

    @Test func remappedCommandsRespectTextAndPopupScenes() {
        let play = KeyboardShortcutCatalog.Override(
            actionID: "play_pause",
            chord: .init(keyInput: "q", modifiers: [.command])
        )
        let caret = KeyboardShortcutCatalog.Override(
            actionID: "move_subtitle_start",
            chord: .init(keyInput: "u", modifiers: [.control])
        )
        let saved = [play, caret]
        let globalAlways = KeyboardShortcutCatalog.effectiveKeyCommandSpecs(
            host: .global, availability: .always, overrides: saved
        )
        let globalInteractive = KeyboardShortcutCatalog.effectiveKeyCommandSpecs(
            host: .global, availability: .interactiveOnly, overrides: saved
        )
        let globalPopup = KeyboardShortcutCatalog.effectiveKeyCommandSpecs(
            host: .global, availability: .subtitleMergePopup, overrides: saved
        )
        let text = KeyboardShortcutCatalog.effectiveKeyCommandSpecs(
            host: .subtitleTextInput, availability: .always, overrides: saved
        )
        #expect(!globalAlways.contains { $0.id == "override.global.play_pause" })
        #expect(globalInteractive.contains { $0.id == "override.global.play_pause" })
        #expect(!globalPopup.contains { $0.id.hasPrefix("override.") })
        #expect(!text.contains { $0.id == "override.subtitleTextInput.play_pause" })
        #expect(text.contains { $0.id == "override.subtitleTextInput.move_subtitle_start" })
    }

    @Test func remappingRejectsFixedKeysAndSceneConflicts() {
        func override(_ action: String, _ key: String) -> KeyboardShortcutCatalog.Override {
            .init(actionID: action, chord: .init(keyInput: key, modifiers: [.command]))
        }
        #expect(KeyboardShortcutCatalog.validationError(for: [
            .init(actionID: "play_pause", chord: .init(keyInput: "q", modifiers: []))
        ]) == .requiresCommandOrControl("play_pause"))
        #expect(KeyboardShortcutCatalog.validationError(for: [override("play_pause", "escape")] ) == .reservedSystemChord("⌘escape"))
        #expect(KeyboardShortcutCatalog.validationError(for: [override("play_pause", "z")] ) == .reservedSystemChord("⌘Z"))
        #expect(KeyboardShortcutCatalog.validationError(for: [override("play_pause", "leftArrow")] ) == .reservedSystemChord("⌘←"))
        #expect(KeyboardShortcutCatalog.validationError(for: [override("play_pause", "m")] ) == .reservedSystemChord("⌘M"))
        #expect(KeyboardShortcutCatalog.validationError(for: [
            .init(actionID: "play_pause", chord: .init(keyInput: "3", modifiers: [.command, .shift]))
        ]) == .reservedSystemChord("⌘⇧3"))
        #expect(KeyboardShortcutCatalog.validationError(for: [override("play_pause", "b")] ) == .conflictsWithDefaultShortcut("⌘B"))
        let projectChord = SpecialButtonKeyChord(keyInput: "q", modifiers: [.command])
        #expect(KeyboardShortcutCatalog.validationError(
            for: [override("play_pause", "q")],
            projectChords: [projectChord]
        ) == .conflictsWithProjectShortcut("⌘Q"))
        #expect(KeyboardShortcutCatalog.validationError(for: [
            .init(actionID: "play_pause", chord: projectChord),
            .init(actionID: "toggle_marker", chord: projectChord)
        ]) == .duplicateChord("⌘Q"))
    }

    @Test func appOverrideActionsStayInParityWithTheProductBehaviorJSON() throws {
        let url = Self.iosRoot.deletingLastPathComponent()
            .appendingPathComponent("docs/product_behavior/EXTERNAL_KEYBOARD_SHORTCUTS.json")
        let data = try Data(contentsOf: url)
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let overrides = try #require(root["app_wide_overrides"] as? [String: Any])
        let actions = try #require(overrides["actions"] as? [[String: Any]])
        let documented = Dictionary(
            uniqueKeysWithValues: try actions.map { item -> (String, String) in
                let id = try #require(item["id"] as? String)
                let route = try #require(item["route"] as? String)
                return (id, route)
            }
        )
        #expect(documented.count == KeyboardShortcutCatalog.remappableActions.count)
        #expect(Set(documented.keys) == Set(KeyboardShortcutCatalog.remappableActions.map(\.id)))
        for action in KeyboardShortcutCatalog.remappableActions {
            #expect(documented[action.id] == action.routeID)
            let korean = AppUILocalization(language: .korean).text(
                key: action.titleKey,
                source: action.titleFallback
            )
            #expect(korean != action.titleFallback, "Missing Korean title for \(action.id)")
        }
        #expect(overrides["storage_file"] as? String == "keyboard_shortcuts.json")
        #expect(overrides["schema_version"] as? Int == KeyboardShortcutCatalog.PreferencesDocument.currentSchemaVersion)
    }

    // MARK: - Helpers

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func source(_ relativePath: String) throws -> String {
        try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func assertSelectorCasesMatchCatalog(
        relativePath: String,
        host: KeyboardShortcutCatalog.Host
    ) throws {
        let source = try Self.source(relativePath)
        let start = try #require(
            source.range(of: "static func selector(forBindingID id: String) -> Selector? {")
        )
        let body = source[start.upperBound...]
        let end = try #require(body.range(of: "default: return nil"))
        let switchBody = String(body[..<end.lowerBound])
        var cases: Set<String> = []
        for line in switchBody.split(separator: "\n") {
            guard let open = line.range(of: "case \""),
                  let close = line[open.upperBound...].range(of: "\"") else {
                continue
            }
            cases.insert(String(line[open.upperBound..<close.lowerBound]))
        }
        let expected = Set(KeyboardShortcutCatalog.bindingIDs(host: host))
        #expect(
            cases == expected,
            "\(relativePath) selector cases \(cases.symmetricDifference(expected)) do not match the catalog"
        )
    }
}
