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
        let small = SpeechRuntimeModelCatalog.descriptor(for: .smallMultilingual)
        #expect(small?.checksumAlgorithm == SpeechRuntimeModelCatalog.checksumAlgorithm)
        #expect(small?.checksum == "63f6b65d0a9d6076b94057f57a8bead59139b59411dc9df60d9a9a5080ff96eb")
        #expect(small?.expectedByteCount == 486_487_465)
        #expect(small?.revision == "0f63a7800b00dd0226abd051b906c246e1907482")
    }
}
