import CryptoKit
import Foundation

/// Pure byte-level integrity for persisted project assets. File coordination,
/// path authorization and publication stay with the app storage owner.
public nonisolated enum TaptionProjectAssetIntegrity {
    public static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func entry(
        data: Data,
        relativePath: String,
        role: String
    ) -> TaptionProjectAssetManifest.Entry {
        TaptionProjectAssetManifest.Entry(
            relativePath: relativePath,
            role: role,
            sha256: sha256(data),
            byteSize: data.count
        )
    }

    public static func matches(
        _ data: Data,
        entry: TaptionProjectAssetManifest.Entry
    ) -> Bool {
        data.count == entry.byteSize && sha256(data) == entry.sha256
    }
}
