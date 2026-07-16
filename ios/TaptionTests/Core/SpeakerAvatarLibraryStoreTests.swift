import Foundation
import Testing
import UIKit
@testable import Taption

@MainActor
struct SpeakerAvatarLibraryStoreTests {
    @Test func snapshotDefaultsSeedFavoriteBuiltIns() {
        let snapshot = SpeakerAvatarLibrarySnapshot()
        let avatarsByCategory = Dictionary(grouping: SpeakerAvatarCatalog.builtInAvatars, by: \.category)

        #expect(snapshot.normalized.favoriteTokens.count == SpeakerAvatarLibrarySnapshot.maximumFavoriteCount)
        #expect(SpeakerAvatarCatalog.defaultFavoriteTokens.count == SpeakerAvatarLibrarySnapshot.maximumFavoriteCount)
        #expect(snapshot.normalized.favoriteTokens.allSatisfy { SpeakerAvatarCatalog.isBuiltInToken($0) })
        #expect(SpeakerAvatarCatalog.builtInAvatars.count == 40)
        #expect(SpeakerAvatarCatalog.builtInAvatars(in: .male).count == 10)
        #expect(SpeakerAvatarCatalog.builtInAvatars(in: .female).count == 10)
        #expect(SpeakerAvatarCatalog.builtInAvatars(in: .character).count == 10)
        #expect(SpeakerAvatarCatalog.builtInAvatars(in: .animal).count == 10)
        #expect(avatarsByCategory.values.allSatisfy { avatars in
            avatars.filter { $0.renderStyle == .pixel }.count == 2
        })
        #expect(avatarsByCategory.values.allSatisfy { avatars in
            avatars.filter { $0.aspectRatio == 1.0 }.count == 5
        })
        #expect(avatarsByCategory.values.allSatisfy { avatars in
            avatars.filter { $0.aspectRatio == 2.0 }.count == 5
        })
    }

    @Test func builtInAvatarTokenResolvesToBundledResourceName() throws {
        let token = SpeakerAvatarCatalog.builtInToken(for: "male_01_square")
        let avatar = try #require(SpeakerAvatarCatalog.builtInAvatar(for: token))

        #expect(avatar.token == token)
        #expect(avatar.resourceName == "speaker_avatar_male_01_square")
        #expect(SpeakerAvatarCatalog.displayName(for: token) == "Male 01")
        #expect(SpeakerAvatarCatalog.renderStyle(for: token) == .flat)
    }

    @Test func customAvatarTokensDoNotCollideWithBuiltIns() {
        let assetID = "custom-avatar-id"
        let token = SpeakerAvatarCatalog.assetToken(for: assetID)
        let tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaker-avatar-store-tests-\(UUID().uuidString)", isDirectory: true)
        let store = SpeakerAvatarLibraryStore(baseDirectoryURL: tempDirectoryURL)

        #expect(SpeakerAvatarCatalog.assetID(for: token) == assetID)
        #expect(SpeakerAvatarCatalog.isBuiltInToken(token) == false)
        #expect(store.fileURL(forAssetID: assetID).lastPathComponent == "avatar-\(assetID).png")
    }

    @Test func normalizedFavoritesAreCappedAtFive() {
        let overflowTokens = SpeakerAvatarCatalog.builtInAvatars.prefix(7).map(\.token)
        let snapshot = SpeakerAvatarLibrarySnapshot(
            importedAssets: [],
            favoriteTokens: overflowTokens + ["missing-token"]
        )

        #expect(snapshot.normalized.favoriteTokens == Array(overflowTokens.prefix(SpeakerAvatarLibrarySnapshot.maximumFavoriteCount)))
    }

    @Test func toggleFavoriteDoesNotAddBeyondFive() {
        let fiveTokens = Array(SpeakerAvatarCatalog.builtInAvatars.prefix(SpeakerAvatarLibrarySnapshot.maximumFavoriteCount).map(\.token))
        let extraToken = SpeakerAvatarCatalog.builtInAvatars[SpeakerAvatarLibrarySnapshot.maximumFavoriteCount + 1].token
        var snapshot = SpeakerAvatarLibrarySnapshot(importedAssets: [], favoriteTokens: fiveTokens)

        snapshot.toggleFavorite(token: extraToken)

        #expect(snapshot.normalized.favoriteTokens == fiveTokens)
    }

    @Test func favoritePickerIncludesSelectedTokenWithoutExceedingCap() {
        let fiveTokens = Array(SpeakerAvatarCatalog.builtInAvatars.prefix(SpeakerAvatarLibrarySnapshot.maximumFavoriteCount).map(\.token))
        let selectedToken = SpeakerAvatarCatalog.builtInAvatars[SpeakerAvatarLibrarySnapshot.maximumFavoriteCount + 1].token
        let snapshot = SpeakerAvatarLibrarySnapshot(importedAssets: [], favoriteTokens: fiveTokens)
        let pickerTokens = snapshot.favoriteTokensForPicker(including: selectedToken)

        #expect(pickerTokens.count == SpeakerAvatarLibrarySnapshot.maximumFavoriteCount)
        #expect(pickerTokens.first == selectedToken)
    }

    @Test func toggleFavoriteStillRemovesExistingAtCap() {
        let fiveTokens = Array(SpeakerAvatarCatalog.builtInAvatars.prefix(SpeakerAvatarLibrarySnapshot.maximumFavoriteCount).map(\.token))
        var snapshot = SpeakerAvatarLibrarySnapshot(importedAssets: [], favoriteTokens: fiveTokens)

        snapshot.toggleFavorite(token: fiveTokens[1])

        #expect(snapshot.normalized.favoriteTokens.count == SpeakerAvatarLibrarySnapshot.maximumFavoriteCount - 1)
        #expect(!snapshot.normalized.favoriteTokens.contains(fiveTokens[1]))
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

    @Test func importNormalizesNonSquareSourceToSquareSpecResolution() throws {
        let tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaker-avatar-store-tests-\(UUID().uuidString)", isDirectory: true)
        let store = SpeakerAvatarLibraryStore(baseDirectoryURL: tempDirectoryURL)
        let sourceImageURL = tempDirectoryURL.appendingPathComponent("wide-source.png")
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
        try samplePNGData(color: .systemPink, size: CGSize(width: 120, height: 40)).write(to: sourceImageURL)

        let asset = try store.importImage(from: sourceImageURL)

        // J6: any aspect ratio is stored as the fixed square spec.
        #expect(asset.pixelWidth == SpeakerAvatarImageNormalizer.targetDimension)
        #expect(asset.pixelHeight == SpeakerAvatarImageNormalizer.targetDimension)
    }

    @Test func pixelAvatarSetSurfacesEveryPixelBuiltIn() {
        let pixelAvatars = SpeakerAvatarCatalog.pixelAvatars
        // Two pixel avatars per category × four categories.
        #expect(pixelAvatars.count == 8)
        #expect(pixelAvatars.allSatisfy { $0.renderStyle == .pixel })
        #expect(SpeakerAvatarCatalog.builtInAvatars(withRenderStyle: .flat).count == 32)
    }

    @Test func importImageRejectsUnsupportedFileData() throws {
        let tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaker-avatar-store-tests-\(UUID().uuidString)", isDirectory: true)
        let store = SpeakerAvatarLibraryStore(baseDirectoryURL: tempDirectoryURL)
        let sourceURL = tempDirectoryURL.appendingPathComponent("not-an-image.txt")
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
        try Data("not image data".utf8).write(to: sourceURL)

        var rejectedInvalidImage = false
        do {
            _ = try store.importImage(from: sourceURL)
        } catch SpeakerAvatarLibraryStoreError.invalidImageData {
            rejectedInvalidImage = true
        } catch {
            rejectedInvalidImage = false
        }

        #expect(rejectedInvalidImage)
    }

    private func samplePNGData(color: UIColor, size: CGSize = CGSize(width: 24, height: 24)) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        guard let data = image.pngData() else {
            throw SpeakerAvatarLibraryStoreError.failedToEncodePNG
        }
        return data
    }
}
