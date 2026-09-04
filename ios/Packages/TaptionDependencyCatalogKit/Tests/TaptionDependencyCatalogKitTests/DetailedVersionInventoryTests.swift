import Foundation
import Testing
@testable import TaptionDependencyCatalogKit

struct DetailedVersionInventoryTests {
    @Test func decodesValidManifestAndPreservesClassification() throws {
        let data = Data(#"{"schemaVersion":3,"entries":[{"id":"kit","name":"Kit","version":"1.0","kind":"package","sourceOwner":"Package.swift","scope":"shipping"}]}"#.utf8)
        let entries = try DetailedVersionInventory.decode(data)
        #expect(entries.count == 1)
        #expect(entries[0].kind == .package)
        #expect(entries[0].scope == .shipping)
    }

    @Test func rejectsDuplicateOrBlankEntries() {
        let duplicate = Data(#"{"schemaVersion":3,"entries":[{"id":"kit","name":"Kit","version":"1","kind":"library","sourceOwner":"a","scope":"shipping"},{"id":"kit","name":"Other","version":"2","kind":"library","sourceOwner":"b","scope":"shipping"}]}"#.utf8)
        #expect(throws: DetailedVersionInventoryError.invalidEntry) {
            _ = try DetailedVersionInventory.decode(duplicate)
        }
    }

    @Test func rejectsUnknownSchema() {
        let data = Data(#"{"schemaVersion":4,"entries":[]}"#.utf8)
        #expect(throws: DetailedVersionInventoryError.unsupportedSchema) {
            _ = try DetailedVersionInventory.decode(data)
        }
    }
}
