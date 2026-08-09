import Testing
import TaptionAvatarPolicy

struct SpeakerAvatarSheetPolicyTests {
    @Test func exposesExactTaptionSheetGeometry() {
        #expect(SpeakerAvatarSheetPolicy.sheetPixelSize == 1_800)
        #expect(SpeakerAvatarSheetPolicy.gridDimension == 5)
        #expect(SpeakerAvatarSheetPolicy.tilePixelSize == 360)
        #expect(SpeakerAvatarSheetPolicy.safeRadius == 174)
    }

    @Test func acceptsRepresentativeOnlyTalkingAndBlankExpression() throws {
        let talking = Self.alphaSheet(visibleTiles: [1])
        let expression = Self.alphaSheet(visibleTiles: [])

        #expect(
            try SpeakerAvatarSheetPolicy.occupiedTiles(
                alphaBytes: talking,
                pixelWidth: 1_800,
                pixelHeight: 1_800,
                bytesPerRow: 1_800,
                kind: .talking
            ) == [1]
        )
        #expect(
            try SpeakerAvatarSheetPolicy.occupiedTiles(
                alphaBytes: expression,
                pixelWidth: 1_800,
                pixelHeight: 1_800,
                bytesPerRow: 1_800,
                kind: .expression
            ).isEmpty
        )
    }

    @Test func reportsOnlyThePopulatedPartialTiles() throws {
        let alpha = Self.alphaSheet(visibleTiles: [1, 7, 25])

        let occupied = try SpeakerAvatarSheetPolicy.occupiedTiles(
            alphaBytes: alpha,
            pixelWidth: 1_800,
            pixelHeight: 1_800,
            bytesPerRow: 1_800,
            kind: .talking
        )

        #expect(occupied == [1, 7, 25])
    }

    @Test func rejectsTalkingSheetWithoutRepresentativeTile() {
        let alpha = Self.alphaSheet(visibleTiles: [2])

        do {
            _ = try SpeakerAvatarSheetPolicy.occupiedTiles(
                alphaBytes: alpha,
                pixelWidth: 1_800,
                pixelHeight: 1_800,
                bytesPerRow: 1_800,
                kind: .talking
            )
            Issue.record("Expected missing Talking tile 1")
        } catch {
            #expect(
                error as? SpeakerAvatarSheetInspectionError
                    == .missingRequiredTile(.talking, tile: 1)
            )
        }
    }

    @Test func rejectsArtworkOutsideTheCircularSafeArea() {
        var alpha = Self.alphaSheet(visibleTiles: [1])
        alpha[0] = 255

        do {
            _ = try SpeakerAvatarSheetPolicy.occupiedTiles(
                alphaBytes: alpha,
                pixelWidth: 1_800,
                pixelHeight: 1_800,
                bytesPerRow: 1_800,
                kind: .talking
            )
            Issue.record("Expected tile 1 safe-area failure")
        } catch {
            #expect(
                error as? SpeakerAvatarSheetInspectionError
                    == .artworkOutsideSafeArea(.talking, tile: 1)
            )
        }
    }

    private static func alphaSheet(visibleTiles: [Int]) -> [UInt8] {
        let side = SpeakerAvatarSheetPolicy.sheetPixelSize
        let tileSide = SpeakerAvatarSheetPolicy.tilePixelSize
        var alpha = [UInt8](repeating: 0, count: side * side)
        for tile in visibleTiles {
            let zeroBased = tile - 1
            let column = zeroBased % SpeakerAvatarSheetPolicy.gridDimension
            let row = zeroBased / SpeakerAvatarSheetPolicy.gridDimension
            let x = (column * tileSide) + (tileSide / 2)
            let y = (row * tileSide) + (tileSide / 2)
            alpha[(y * side) + x] = 255
        }
        return alpha
    }
}
