import CryptoKit
import Foundation
import Testing
@testable import Taption

/// STTENG1212: the app side of `tools/finalier-ai-relay`'s speech route, and
/// the Settings row that stays hidden until the relay ships.
struct STTEngineRelayContractTests {
    @Test func engineChoiceIsHiddenWithoutARelay() {
        #expect(STTEngineRelayConfiguration.showsEngineChoice(relayConfigured: false) == false)
        #expect(STTEngineRelayConfiguration.showsEngineChoice(relayConfigured: true))
    }

    @Test func thisBuildHasNoRelayAndShowsNoEngineChoice() {
        #expect(STTEngineRelayConfiguration.isConfigured == false)
        #expect(STTEngineRelayConfiguration.showsEngineChoice == false)
    }

    @Test func challengeDecodesFromUnpaddedBase64URL() {
        let bytes = Data([0x00, 0xFB, 0xFF, 0x3E, 0x10])
        let base64url = bytes.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        #expect(base64url.contains("-") || base64url.contains("_"))
        #expect(STTEngineRelayAuthorizer.base64URLDecoded(base64url) == bytes)
        #expect(STTEngineRelayAuthorizer.base64URLDecoded("A") == nil)
    }

    /// The relay checks the assertion over SHA-256(body | challenge bytes)
    /// (`src/app-attest.js` `verifyAssertion`); any other layout is a 401.
    @Test func assertionClientDataIsBodyThenChallengeBytes() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("STTEngineRelayContractTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("audio.wav")
        // Larger than one 1 MiB read so the streamed hash crosses a chunk edge.
        let body = Data((0..<(1 << 20) + 37).map { UInt8($0 % 251) })
        try body.write(to: fileURL)
        let challenge = Data((0..<32).map { UInt8(255 - $0) })

        let hash = try STTEngineRelayAuthorizer.requestClientDataHash(
            payloadFileURL: fileURL,
            challengeBytes: challenge
        )

        #expect(hash == Data(SHA256.hash(data: body + challenge)))
        #expect(hash != Data(SHA256.hash(data: challenge + body)))
    }
}
