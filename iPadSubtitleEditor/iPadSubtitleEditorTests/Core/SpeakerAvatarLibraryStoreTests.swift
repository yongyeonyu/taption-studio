import Foundation
import Testing
import UIKit
@testable import iPadSubtitleEditor

@MainActor
struct SpeakerAvatarLibraryStoreTests {
    @Test func snapshotDefaultsSeedFavoriteBuiltIns() {
        let snapshot = SpeakerAvatarLibrarySnapshot()

        #expect(snapshot.normalized.favoriteTokens.count >= 4)
        #expect(snapshot.normalized.favoriteTokens.allSatisfy { SpeakerAvatarCatalog.isBuiltInToken($0) })
    }

    @Test func importAndPersistSnapshotRoundTripsImportedAsset() throws {
        let tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaker-avatar-store-tests-\(UUID().uuidString)", isDirectory: true)
        let store = SpeakerAvatarLibraryStore(baseDirectoryURL: tempDirectoryURL)
        let sourceImageURL = tempDirectoryURL.appendingPathComponent("source.png")
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
        try samplePNGData(color: .systemTeal).write(to: sourceImageURL)

        let asset = try store.importImage(from: sourceImageURL)
        var snapshot = SpeakerAvatarLibrarySnapshot(importedAssets: [asset], favoriteTokens: [asset.token])
        snapshot = snapshot.normalized
        try store.saveSnapshot(snapshot)

        let reloadedSnapshot = try store.loadSnapshot()
        #expect(reloadedSnapshot.importedAssets.count == 1)
        #expect(reloadedSnapshot.importedAssets[0].id == asset.id)
        #expect(reloadedSnapshot.favoriteTokens == [asset.token])
        #expect(FileManager.default.fileExists(atPath: store.fileURL(forAssetID: asset.id).path))
    }

    private func samplePNGData(color: UIColor) throws -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24))
        let image = renderer.image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
        }
        guard let data = image.pngData() else {
            throw SpeakerAvatarLibraryStoreError.failedToEncodePNG
        }
        return data
    }
}
