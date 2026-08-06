import Foundation
import Testing
import UIKit
@testable import Taption

@MainActor
struct SpeakerAvatarLibraryStoreTests {
    @Test func snapshotDefaultsSeedFavoriteDetailedPixelAvatars() {
        let snapshot = SpeakerAvatarLibrarySnapshot()
        let avatarsByCategory = Dictionary(grouping: SpeakerAvatarCatalog.builtInAvatars, by: \.category)

        #expect(snapshot.normalized.favoriteTokens.count == SpeakerAvatarLibrarySnapshot.maximumFavoriteCount)
        #expect(SpeakerAvatarCatalog.defaultFavoriteTokens.count == SpeakerAvatarLibrarySnapshot.maximumFavoriteCount)
        #expect(snapshot.normalized.favoriteTokens.allSatisfy { SpeakerAvatarCatalog.isBuiltInToken($0) })
        #expect(SpeakerAvatarCatalog.builtInAvatars.count == 120)
        #expect(SpeakerAvatarCatalog.builtInAvatars(in: .male).count == 46)
        #expect(SpeakerAvatarCatalog.builtInAvatars(in: .female).count == 30)
        #expect(SpeakerAvatarCatalog.builtInAvatars(in: .character).count == 14)
        #expect(SpeakerAvatarCatalog.builtInAvatars(in: .animal).count == 30)
        #expect(SpeakerAvatarCatalog.pickerBuiltInAvatars.count == 80)
        #expect(
            SpeakerAvatarCategory.allCases.allSatisfy {
                switch $0 {
                case .male: return SpeakerAvatarCatalog.pickerBuiltInAvatars(in: $0).count == 36
                case .female: return SpeakerAvatarCatalog.pickerBuiltInAvatars(in: $0).count == 20
                case .character: return SpeakerAvatarCatalog.pickerBuiltInAvatars(in: $0).count == 4
                case .animal: return SpeakerAvatarCatalog.pickerBuiltInAvatars(in: $0).count == 20
                }
            }
        )
        #expect(
            snapshot.normalized.favoriteTokens.allSatisfy {
                SpeakerAvatarCatalog.isPickerSelectableBuiltInToken($0)
            }
        )
        #expect(avatarsByCategory.values.allSatisfy { avatars in
            avatars.filter { $0.renderStyle == .pixel }.count >= 6
        })
        #expect(avatarsByCategory[.male]?.filter { $0.aspectRatio == 1.0 }.count == 41)
        #expect(avatarsByCategory[.female]?.filter { $0.aspectRatio == 1.0 }.count == 25)
        #expect(avatarsByCategory[.character]?.filter { $0.aspectRatio == 1.0 }.count == 9)
        #expect(avatarsByCategory[.animal]?.filter { $0.aspectRatio == 1.0 }.count == 25)
        #expect(avatarsByCategory.values.allSatisfy { avatars in
            avatars.filter { $0.aspectRatio == 2.0 }.count == 5
        })
    }

    @Test func detailedPixelAvatarsResolveFromOneBoundedSpriteSheet() {
        let detailed = SpeakerAvatarCatalog.builtInAvatars.filter {
            $0.resourceName == "speaker_avatar_pixel_detail_sheet"
        }
        #expect(detailed.count == 16)
        #expect(Set(detailed.compactMap(\.spriteSheetIndex)) == Set(0..<16))
        #expect(detailed.allSatisfy { $0.resourceName == "speaker_avatar_pixel_detail_sheet" })
        #expect(detailed.allSatisfy { $0.renderStyle == .pixel })
    }

    @Test func suppliedAndGeneratedAvatarSheetsCoverEveryPickerCategory() throws {
        let expectedSheets = [
            "speaker_avatar_pixel_line_people_01_sheet",
            "speaker_avatar_pixel_line_people_02_sheet",
            "speaker_avatar_pixel_line_women_sheet",
            "speaker_avatar_pixel_line_animals_sheet"
        ]
        for resourceName in expectedSheets {
            let avatars = SpeakerAvatarCatalog.pickerBuiltInAvatars.filter {
                $0.resourceName == resourceName
            }
            #expect(avatars.count == 16)
            #expect(Set(avatars.compactMap(\.spriteSheetIndex)) == Set(0..<16))
            let firstToken = try #require(avatars.first?.token)
            #expect(SpeakerAvatarCatalog.resolvedImage(for: firstToken) != nil)
            #expect(SpeakerAvatarCatalog.resolvedRasterCGImage(for: firstToken) != nil)
        }
    }

    @Test func builtInAvatarResourcesRetainTransparentAlphaChannel() throws {
        for avatar in SpeakerAvatarCatalog.builtInAvatars {
            let image = try #require(
                SpeakerAvatarCatalog.resolvedRasterCGImage(for: avatar.token)
            )
            #expect(image.alphaInfo != .none)
        }
    }

    @Test func detailedPixelSpriteCellsResolveAsDistinctImages() throws {
        let firstToken = SpeakerAvatarCatalog.builtInToken(for: "pixel_detail_01")
        let lastToken = SpeakerAvatarCatalog.builtInToken(for: "pixel_detail_16")
        let first = try #require(SpeakerAvatarCatalog.resolvedImage(for: firstToken))
        let last = try #require(SpeakerAvatarCatalog.resolvedImage(for: lastToken))
        let firstCG = try #require(first.cgImage)
        let lastCG = try #require(last.cgImage)
        let firstPreviewCG = try #require(
            SpeakerAvatarCatalog.resolvedRasterCGImage(for: firstToken)
        )
        let lastPreviewCG = try #require(
            SpeakerAvatarCatalog.resolvedRasterCGImage(for: lastToken)
        )

        #expect(abs(firstCG.width - firstCG.height) <= 1)
        #expect(abs(lastCG.width - lastCG.height) <= 1)
        #expect(firstPreviewCG.width == firstCG.width)
        #expect(firstPreviewCG.height == firstCG.height)
        #expect(lastPreviewCG.width == lastCG.width)
        #expect(lastPreviewCG.height == lastCG.height)
        #expect(first.pngData() != last.pngData())
        #expect(SpeakerAvatarCatalog.resolvedCircleImage(for: firstToken) != nil)
    }

    @Test func builtInAvatarTokenResolvesToBundledResourceName() throws {
        let token = SpeakerAvatarCatalog.builtInToken(for: "male_01_square")
        let avatar = try #require(SpeakerAvatarCatalog.builtInAvatar(for: token))

        #expect(avatar.token == token)
        #expect(avatar.resourceName == "speaker_avatar_male_01_square")
        #expect(SpeakerAvatarCatalog.displayName(for: token) == "Male 01")
        #expect(SpeakerAvatarCatalog.renderStyle(for: token) == .flat)
        #expect(!SpeakerAvatarCatalog.isPickerSelectableBuiltInToken(token))
    }

    @Test func pickerListsOnlyDetailedPixelsButLegacyTokensStillRender()
        throws {
        let picker = SpeakerAvatarCatalog.pickerBuiltInAvatars
        #expect(picker.count == 80)
        #expect(picker.allSatisfy { $0.spriteSheetIndex != nil })
        #expect(picker.allSatisfy { $0.renderStyle == .pixel })
        #expect(
            SpeakerAvatarCatalog.emojiTokens.allSatisfy {
                !SpeakerAvatarCatalog.isPickerSelectableBuiltInToken($0)
            }
        )

        let legacy = SpeakerAvatarCatalog.builtInToken(
            for: "female_01_square"
        )
        #expect(SpeakerAvatarCatalog.isBuiltInToken(legacy))
        #expect(SpeakerAvatarCatalog.resolvedImage(for: legacy) != nil)
        #expect(!SpeakerAvatarCatalog.isPickerSelectableBuiltInToken(legacy))

        let pickerSource = try productSource(
            "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift"
        )
        #expect(pickerSource.contains("SpeakerAvatarCatalog.pickerBuiltInAvatars"))
        #expect(!pickerSource.contains("tokens: SpeakerAvatarCatalog.emojiTokens"))
        #expect(!pickerSource.contains("tokens: SpeakerAvatarCatalog.builtInAvatars("))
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
        let overflowTokens = SpeakerAvatarCatalog.pickerBuiltInAvatars.prefix(7).map(\.token)
        let snapshot = SpeakerAvatarLibrarySnapshot(
            importedAssets: [],
            favoriteTokens: overflowTokens + ["missing-token"]
        )

        #expect(snapshot.normalized.favoriteTokens == Array(overflowTokens.prefix(SpeakerAvatarLibrarySnapshot.maximumFavoriteCount)))
    }

    @Test func toggleFavoriteDoesNotAddBeyondFive() {
        let fiveTokens = Array(SpeakerAvatarCatalog.pickerBuiltInAvatars.prefix(SpeakerAvatarLibrarySnapshot.maximumFavoriteCount).map(\.token))
        let extraToken = SpeakerAvatarCatalog.pickerBuiltInAvatars[SpeakerAvatarLibrarySnapshot.maximumFavoriteCount + 1].token
        var snapshot = SpeakerAvatarLibrarySnapshot(importedAssets: [], favoriteTokens: fiveTokens)

        snapshot.toggleFavorite(token: extraToken)

        #expect(snapshot.normalized.favoriteTokens == fiveTokens)
    }

    @Test func favoritePickerIncludesSelectedTokenWithoutExceedingCap() {
        let fiveTokens = Array(SpeakerAvatarCatalog.pickerBuiltInAvatars.prefix(SpeakerAvatarLibrarySnapshot.maximumFavoriteCount).map(\.token))
        let selectedToken = SpeakerAvatarCatalog.pickerBuiltInAvatars[SpeakerAvatarLibrarySnapshot.maximumFavoriteCount + 1].token
        let snapshot = SpeakerAvatarLibrarySnapshot(importedAssets: [], favoriteTokens: fiveTokens)
        let pickerTokens = snapshot.favoriteTokensForPicker(including: selectedToken)

        #expect(pickerTokens.count == SpeakerAvatarLibrarySnapshot.maximumFavoriteCount)
        #expect(pickerTokens.first == selectedToken)
    }

    @Test func toggleFavoriteStillRemovesExistingAtCap() {
        let fiveTokens = Array(SpeakerAvatarCatalog.pickerBuiltInAvatars.prefix(SpeakerAvatarLibrarySnapshot.maximumFavoriteCount).map(\.token))
        var snapshot = SpeakerAvatarLibrarySnapshot(importedAssets: [], favoriteTokens: fiveTokens)

        snapshot.toggleFavorite(token: fiveTokens[1])

        #expect(snapshot.normalized.favoriteTokens.count == SpeakerAvatarLibrarySnapshot.maximumFavoriteCount - 1)
        #expect(!snapshot.normalized.favoriteTokens.contains(fiveTokens[1]))
    }

    private func productSource(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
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

    @Test func importedAndLegacyAvatarImagesStayInsideDecodeBudget() throws {
        let tempDirectoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaker-avatar-store-tests-\(UUID().uuidString)", isDirectory: true)
        let store = SpeakerAvatarLibraryStore(baseDirectoryURL: tempDirectoryURL)
        let sourceImageURL = tempDirectoryURL.appendingPathComponent("large-source.png")
        try FileManager.default.createDirectory(at: tempDirectoryURL, withIntermediateDirectories: true)
        let largePNGData = try samplePNGData(
            color: .systemIndigo,
            size: CGSize(width: 1_600, height: 800)
        )
        try largePNGData.write(to: sourceImageURL)

        let imported = try store.importImage(from: sourceImageURL)
        #expect(imported.pixelWidth == SpeakerAvatarImagePolicy.maximumPixelDimension)
        #expect(imported.pixelHeight == SpeakerAvatarImagePolicy.maximumPixelDimension / 2)

        let legacyAssetID = "legacy-high-resolution"
        try largePNGData.write(to: store.fileURL(forAssetID: legacyAssetID))
        let legacyImage = try #require(store.loadImage(forAssetID: legacyAssetID))
        let legacyCGImage = try #require(legacyImage.cgImage)
        #expect(max(legacyCGImage.width, legacyCGImage.height) == SpeakerAvatarImagePolicy.maximumPixelDimension)

        // Exercise the exact catalog + circle-centering route used when the
        // subtitle style preview restores an avatar saved by an older build.
        let catalogAssetID = "test-\(UUID().uuidString.lowercased())"
        let catalogURL = SpeakerAvatarCatalog.sharedStore.fileURL(forAssetID: catalogAssetID)
        try FileManager.default.createDirectory(
            at: catalogURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try largePNGData.write(to: catalogURL)
        defer { try? FileManager.default.removeItem(at: catalogURL) }
        let centered = try #require(
            SpeakerAvatarCatalog.resolvedCircleImage(
                for: SpeakerAvatarCatalog.assetToken(for: catalogAssetID)
            )
        )
        let centeredCGImage = try #require(centered.cgImage)
        #expect(max(centeredCGImage.width, centeredCGImage.height) <= SpeakerAvatarImagePolicy.maximumPixelDimension)
    }

    @Test func avatarAlphaScanRejectsUnboundedOrOverflowingBuffers() {
        #expect(SpeakerAvatarImagePolicy.scanBufferByteCount(width: 1_024, height: 1_024) == 4_194_304)
        #expect(SpeakerAvatarImagePolicy.scanBufferByteCount(width: 1_025, height: 1) == nil)
        #expect(SpeakerAvatarImagePolicy.scanBufferByteCount(width: Int.max, height: Int.max) == nil)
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

    private func samplePNGData(
        color: UIColor,
        size: CGSize = CGSize(width: 24, height: 24)
    ) throws -> Data {
        let format = UIGraphicsImageRendererFormat.default()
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
