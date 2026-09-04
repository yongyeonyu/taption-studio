import Testing
@testable import TaptionSpeechRuntimeKit

@Suite("Speech runtime model catalog")
struct SpeechRuntimeModelCatalogTests {
    @Test("Catalog IDs are unique and medium artifact is pinned")
    func catalogIntegrity() {
        let descriptors = SpeechRuntimeModelCatalog.descriptors
        #expect(Set(descriptors.map(\.id)).count == descriptors.count)
        let medium = SpeechRuntimeModelCatalog.descriptor(for: .mediumMultilingual)
        #expect(medium?.checksumAlgorithm == SpeechRuntimeModelCatalog.checksumAlgorithm)
        #expect(medium?.checksum?.count == 64)
        #expect(medium?.expectedByteCount == 1_529_654_233)
    }
}
