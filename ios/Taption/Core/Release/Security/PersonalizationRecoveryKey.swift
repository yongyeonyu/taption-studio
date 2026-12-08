import Foundation
import Security

/// The recovery key of the personalization vault (PERS1201A01 section 6):
/// 32 random bytes that open the master key without the PIN. It is shown to
/// the user once, to print or keep in a password manager. The app never
/// stores it, and no server ever sees it: a lost recovery key and a lost PIN
/// together mean the data cannot be recovered by anyone.
nonisolated struct PersonalizationRecoveryKey: Equatable, Sendable {
    static let byteCount = 32
    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    let bytes: Data

    init?(bytes: Data) {
        guard bytes.count == Self.byteCount else { return nil }
        self.bytes = bytes
    }

    static func generate() throws -> PersonalizationRecoveryKey {
        PersonalizationRecoveryKey(bytes: try PersonalizationRandom.bytes(byteCount))!
    }

    /// Crockford Base32, 52 characters in groups of four. 32 bytes need 52
    /// characters; the directive's "26 characters" would carry only 16 bytes.
    var displayString: String {
        var characters: [Character] = []
        var buffer: UInt32 = 0
        var bits = 0
        for byte in bytes {
            buffer = (buffer << 8) | UInt32(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                characters.append(Self.alphabet[Int((buffer >> UInt32(bits)) & 0x1F)])
            }
            buffer &= (1 << UInt32(bits)) - 1
        }
        if bits > 0 {
            characters.append(Self.alphabet[Int((buffer << UInt32(5 - bits)) & 0x1F)])
        }
        return stride(from: 0, to: characters.count, by: 4)
            .map { String(characters[$0 ..< min($0 + 4, characters.count)]) }
            .joined(separator: "-")
    }

    /// Reads what the user typed back: case, hyphens and spaces are ignored,
    /// and the look-alikes O, I and L are read as 0, 1 and 1.
    init?(displayString: String) {
        var buffer: UInt32 = 0
        var bits = 0
        var decoded = Data()
        var symbolCount = 0
        for character in displayString.uppercased() {
            if character == "-" || character == " " { continue }
            let symbol: Character = character == "O" ? "0" : (character == "I" || character == "L" ? "1" : character)
            guard let value = Self.alphabet.firstIndex(of: symbol) else { return nil }
            symbolCount += 1
            buffer = (buffer << 5) | UInt32(value)
            bits += 5
            if bits >= 8 {
                bits -= 8
                decoded.append(UInt8((buffer >> UInt32(bits)) & 0xFF))
                buffer &= (1 << UInt32(bits)) - 1
            }
        }
        // 52 symbols carry 260 bits: the last four must be zero padding.
        guard symbolCount == 52, decoded.count == Self.byteCount, buffer == 0 else { return nil }
        self.bytes = decoded
    }
}

nonisolated enum PersonalizationRandom {
    struct Failure: Error, Equatable {}

    static func bytes(_ count: Int) throws -> Data {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, count, buffer.baseAddress!)
        }
        guard status == errSecSuccess else { throw Failure() }
        return data
    }
}
