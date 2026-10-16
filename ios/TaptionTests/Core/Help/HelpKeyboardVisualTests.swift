import CoreGraphics
import Foundation
import Testing
@testable import Taption

@MainActor
struct HelpKeyboardVisualTests {

    private func entries() -> [String: KeyboardShortcutReference.Entry] {
        var result: [String: KeyboardShortcutReference.Entry] = [:]
        for section in KeyboardShortcutReference.sections {
            for entry in section.entries { result[entry.id] = entry }
        }
        return result
    }

    @Test func everyShortcutIDInTheManifestResolvesToKeysOnTheKeyboard() throws {
        let manifest = try #require(HelpGuideManifestLoader.bundled)
        let ids = Set(manifest.steps.flatMap(\.shortcutIDs))
        #expect(ids.count == 24)
        let catalog = entries()
        for id in ids.sorted() {
            let entry = try #require(catalog[id], "catalog has no shortcut \(id)")
            let highlight = HelpKeyboardHighlight.derive(fromKeyStrings: entry.keys)
            #expect(highlight.hasHighlight, "\(id) highlights something")
            #expect(highlight.unresolvedCaps.isEmpty, "\(id) has keys the picture cannot place: \(highlight.unresolvedCaps)")
            for combo in highlight.combos {
                #expect(combo.isFullyResolved, "\(id) \(combo.caps)")
            }
            // Every highlighted identity is a real key of the drawn layout.
            let layoutIdentities = Set(HelpKeyboardLayout.cells.map(\.identity))
            #expect(highlight.mainIdentities.union(highlight.modifierIdentities).isSubset(of: layoutIdentities), "\(id)")
        }
    }

    @Test func combinationsSeparateMainAndModifierKeys() {
        let adjust = HelpKeyboardHighlight.derive(fromKeyStrings: ["⌃+← / ⌘+←", "⌃+→ / ⌘+→"])
        #expect(adjust.mainIdentities == ["left", "right"])
        #expect(adjust.modifierIdentities == ["ctrl", "cmd"])
        #expect(adjust.combos.count == 4)

        let undo = HelpKeyboardHighlight.derive(fromKeyStrings: ["⌘+Z", "⇧+⌘+Z / ⌘+Y"])
        #expect(undo.mainIdentities == ["z", "y"])
        #expect(undo.modifierIdentities == ["cmd", "shift"])

        // A lone modifier is the action key, so it is strong.
        let slice = HelpKeyboardHighlight.derive(fromKeyStrings: ["⇧"])
        #expect(slice.mainIdentities == ["shift"])
        #expect(slice.modifierIdentities.isEmpty)

        let jump = HelpKeyboardHighlight.derive(fromKeyStrings: ["Esc+← / Esc+→"])
        #expect(jump.mainIdentities == ["esc", "left", "right"])

        let soft = HelpKeyboardHighlight.derive(fromKeyStrings: ["⇧+Return"])
        #expect(soft.mainIdentities == ["return"])
        #expect(soft.modifierIdentities == ["shift"])

        let simple = HelpKeyboardHighlight.derive(fromKeyStrings: ["Space"])
        #expect(simple.mainIdentities == ["space"])

        // Duplicated combinations are listed once.
        let repeated = HelpKeyboardHighlight.derive(fromKeyStrings: ["M", "M"])
        #expect(repeated.combos.count == 1)
    }

    @Test func unknownCapsDegradeInsteadOfGuessing() {
        let mixed = HelpKeyboardHighlight.derive(fromKeyStrings: ["⌘+☃", "Fn+Q"])
        #expect(mixed.unresolvedCaps.contains("☃"))
        #expect(mixed.unresolvedCaps.contains("Fn"))
        #expect(mixed.mainIdentities.contains("q"))
        let nothing = HelpKeyboardHighlight.derive(fromKeyStrings: ["☃"])
        #expect(!nothing.hasHighlight)
        #expect(nothing.unresolvedCaps == ["☃"])
        #expect(HelpKeyboardKeyResolver.identity(forCap: "F13") == nil)
        #expect(HelpKeyboardKeyResolver.identity(forCap: "F2") == "f2")
    }

    @Test func keyIdentitiesFollowTheCatalogCaps() {
        let expected: [String: String] = [
            "⇧": "shift", "⌘": "cmd", "⌥": "opt", "⌃": "ctrl", "Space": "space",
            "←": "left", "→": "right", "↑": "up", "↓": "down", "Esc": "esc", "Tab": "tab",
            "Return": "return", "⌫": "backspace", "F2": "f2", "M": "m", "[": "[", "]": "]", "B": "b"
        ]
        for (cap, identity) in expected {
            #expect(HelpKeyboardKeyResolver.identity(forCap: cap) == identity, "\(cap)")
        }
    }

    @Test func layoutIsASaneUSANSIKeyboard() {
        let cells = HelpKeyboardLayout.cells
        #expect(Set(cells.map(\.id)).count == cells.count, "unique physical keys")
        for cell in cells {
            #expect(cell.rect.minX >= 0 && cell.rect.maxX <= HelpKeyboardLayout.unitsWide + 1e-9, "\(cell.id)")
            #expect(cell.rect.minY >= 0 && cell.rect.maxY <= HelpKeyboardLayout.unitsHigh + 1e-9, "\(cell.id)")
        }
        // No two keys overlap.
        for (index, cell) in cells.enumerated() {
            for other in cells[(index + 1)...] {
                let overlap = cell.rect.insetBy(dx: 0.001, dy: 0.001).intersects(other.rect.insetBy(dx: 0.001, dy: 0.001))
                #expect(!overlap, "\(cell.id) overlaps \(other.id)")
            }
        }
        // Letters, the arrow cluster and the left/right modifiers exist.
        let identities = cells.map(\.identity)
        for letter in "abcdefghijklmnopqrstuvwxyz" {
            #expect(identities.contains(String(letter)), "\(letter)")
        }
        for key in ["left", "right", "up", "down", "space", "tab", "return", "esc", "backspace", "f1", "f12", "[", "]"] {
            #expect(identities.contains(key), Comment(rawValue: key))
        }
        for modifier in ["shift", "cmd", "opt", "ctrl"] {
            #expect(identities.filter { $0 == modifier }.count == 2, "left and right \(modifier)")
        }
        // The main block rows are 15 units wide (ANSI).
        let numberRow = cells.filter { abs($0.rect.minY - 1.0) < 0.001 && $0.rect.minX < 15 }
        #expect(abs(numberRow.map { $0.rect.width }.reduce(0, +) - 15) < 1e-9)
        let spaceBar = cells.first { $0.identity == "space" }
        #expect(spaceBar?.rect.width == 6.25)
    }

    @Test func spokenTextIsTheCatalogDisplayStrings() {
        #expect(HelpKeyboardHighlight.spokenText(forKeyStrings: ["⌘+Z", "⇧+⌘+Z / ⌘+Y"]) == "⌘+Z; ⇧+⌘+Z / ⌘+Y")
    }
}
