#!/usr/bin/env swift

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private let sheetSide = 1_800
private let tileSide = 360

private struct TestFailure: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}

private struct PixelImage {
    let width: Int
    let height: Int
    let bytes: [UInt8]
}

private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else { throw TestFailure(message) }
}

private func runSwiftScript(_ script: URL, arguments: [String]) throws {
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    process.arguments = ["swift", script.path] + arguments
    process.standardOutput = output
    process.standardError = output
    try process.run()
    process.waitUntilExit()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    guard process.terminationStatus == 0 else {
        let text = String(decoding: data, as: UTF8.self)
        throw TestFailure("\(script.lastPathComponent) failed: \(text)")
    }
}

private func decodePNG(_ url: URL) throws -> PixelImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw TestFailure("Could not decode \(url.path)")
    }
    let bytesPerRow = image.width * 4
    var bytes = [UInt8](repeating: 0, count: bytesPerRow * image.height)
    let rendered = bytes.withUnsafeMutableBytes { buffer -> Bool in
        guard let address = buffer.baseAddress,
              let context = CGContext(
                  data: address,
                  width: image.width,
                  height: image.height,
                  bitsPerComponent: 8,
                  bytesPerRow: bytesPerRow,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                      | CGBitmapInfo.byteOrder32Big.rawValue
              ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return true
    }
    guard rendered else { throw TestFailure("Could not render \(url.path)") }
    return PixelImage(width: image.width, height: image.height, bytes: bytes)
}

private func pixelOffset(
    in image: PixelImage,
    row: Int,
    column: Int,
    localX: Int,
    localY: Int
) -> Int {
    ((((row * tileSide) + localY) * image.width)
        + (column * tileSide) + localX) * 4
}

private func regionHash(
    in image: PixelImage,
    row: Int,
    column: Int,
    includes: (Int, Int) -> Bool
) -> UInt64 {
    var hash: UInt64 = 1_469_598_103_934_665_603
    for y in 0..<tileSide {
        for x in 0..<tileSide where includes(x, y) {
            let offset = pixelOffset(
                in: image,
                row: row,
                column: column,
                localX: x,
                localY: y
            )
            for channel in 0..<4 {
                hash ^= UInt64(image.bytes[offset + channel])
                hash = hash &* 1_099_511_628_211
            }
        }
    }
    return hash
}

private func differenceSummary(
    in image: PixelImage,
    first: (row: Int, column: Int),
    second: (row: Int, column: Int),
    includes: (Int, Int) -> Bool
) -> (changedChannels: Int, maximumDelta: Int) {
    var changedChannels = 0
    var maximumDelta = 0
    for y in 0..<tileSide {
        for x in 0..<tileSide where includes(x, y) {
            let firstOffset = pixelOffset(
                in: image,
                row: first.row,
                column: first.column,
                localX: x,
                localY: y
            )
            let secondOffset = pixelOffset(
                in: image,
                row: second.row,
                column: second.column,
                localX: x,
                localY: y
            )
            for channel in 0..<4 {
                let delta = abs(
                    Int(image.bytes[firstOffset + channel])
                        - Int(image.bytes[secondOffset + channel])
                )
                if delta > 0 {
                    changedChannels += 1
                    maximumDelta = max(maximumDelta, delta)
                }
            }
        }
    }
    return (changedChannels, maximumDelta)
}

private func eyeStats(
    in image: PixelImage,
    row: Int,
    viewerLeft: Bool
) -> (darkPixelCount: Int, centroidX: Double) {
    let xRange = viewerLeft ? 140..<178 : 182..<220
    var count = 0
    var weightedX = 0.0
    for y in 138..<176 {
        for x in xRange {
            let offset = pixelOffset(
                in: image,
                row: row,
                column: 0,
                localX: x,
                localY: y
            )
            let isDark = image.bytes[offset] < 80
                && image.bytes[offset + 1] < 90
                && image.bytes[offset + 2] < 110
                && image.bytes[offset + 3] > 128
            if isDark {
                count += 1
                weightedX += Double(x)
            }
        }
    }
    return (count, count == 0 ? 0 : weightedX / Double(count))
}

private func writeTransparentGreenFixture(to url: URL) throws {
    guard let context = CGContext(
        data: nil,
        width: sheetSide,
        height: sheetSide,
        bitsPerComponent: 8,
        bytesPerRow: sheetSide * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            | CGBitmapInfo.byteOrder32Big.rawValue
    ) else {
        throw TestFailure("Could not create green fixture context")
    }
    context.clear(CGRect(x: 0, y: 0, width: sheetSide, height: sheetSide))
    context.setFillColor(CGColor(red: 0, green: 1, blue: 0, alpha: 1))
    for row in 0..<5 {
        for column in 0..<5 {
            context.fillEllipse(
                in: CGRect(
                    x: column * tileSide + 60,
                    y: row * tileSide + 60,
                    width: 240,
                    height: 240
                )
            )
        }
    }
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(
              url as CFURL,
              UTType.png.identifier as CFString,
              1,
              nil
          ) else {
        throw TestFailure("Could not create green fixture PNG")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw TestFailure("Could not finalize green fixture PNG")
    }
}

private func testGeneratedTalkingContract(
    generator: URL,
    temporaryDirectory: URL
) throws {
    let outputDirectory = temporaryDirectory.appendingPathComponent("generated")
    try FileManager.default.createDirectory(
        at: outputDirectory,
        withIntermediateDirectories: true
    )
    let protectedNames = [
        "taption_avatar_owner_cat_v1_talking.png",
        "taption_avatar_owner_cat_v1_expression.png",
        "taption_avatar_owner_cat_orange_v1_talking.png",
        "taption_avatar_owner_cat_orange_v1_expression.png",
        "taption_avatar_owner_cat_brown_v1_talking.png",
        "taption_avatar_owner_cat_brown_v1_expression.png"
    ]
    let approvedBytes = Data("approved-owner-master".utf8)
    for name in protectedNames {
        try approvedBytes.write(to: outputDirectory.appendingPathComponent(name))
    }

    try runSwiftScript(generator, arguments: [outputDirectory.path])

    for name in protectedNames {
        let bytes = try Data(contentsOf: outputDirectory.appendingPathComponent(name))
        try require(bytes == approvedBytes, "Generator overwrote approved asset \(name)")
    }
    let names = Set(
        try FileManager.default.contentsOfDirectory(atPath: outputDirectory.path)
    )
    let newlyGenerated = names.subtracting(protectedNames)
    try require(
        newlyGenerated == [
            "taption_avatar_tapti_v1_talking.png",
            "taption_avatar_tapti_v1_expression.png"
        ],
        "Unexpected procedural outputs: \(newlyGenerated.sorted())"
    )

    let image = try decodePNG(
        outputDirectory.appendingPathComponent("taption_avatar_tapti_v1_talking.png")
    )
    try require(
        image.width == sheetSide && image.height == sheetSide,
        "Talking sheet must be 1800x1800"
    )

    let isMouth = { (x: Int, y: Int) in
        (140..<220).contains(x) && (165..<225).contains(y)
    }
    let isEyeState = { (x: Int, y: Int) in
        (120..<240).contains(x) && (110..<180).contains(y)
    }
    for row in 0..<5 {
        for column in 1..<5 {
            let difference = differenceSummary(
                in: image,
                first: (row, 0),
                second: (row, column),
                includes: { !isMouth($0, $1) }
            )
            try require(
                difference.maximumDelta <= 1 && difference.changedChannels <= 16,
                "Talking column \(column + 1) changes pixels outside the mouth in row \(row + 1)"
            )
        }
    }
    let mouthHashes = Set((0..<5).map { column in
        regionHash(in: image, row: 0, column: column, includes: isMouth)
    })
    try require(mouthHashes.count == 5, "Talking mouth phases must be five distinct shapes")

    for row in 1..<5 {
        let difference = differenceSummary(
            in: image,
            first: (0, 0),
            second: (row, 0),
            includes: { !isMouth($0, $1) && !isEyeState($0, $1) }
        )
        try require(
            difference.maximumDelta <= 1 && difference.changedChannels <= 4,
            "Talking row \(row + 1) changes pixels outside the eye/gaze state"
        )
    }

    let centerLeft = eyeStats(in: image, row: 0, viewerLeft: true)
    let centerRight = eyeStats(in: image, row: 0, viewerLeft: false)
    let leftGazeLeft = eyeStats(in: image, row: 1, viewerLeft: true)
    let leftGazeRight = eyeStats(in: image, row: 1, viewerLeft: false)
    let rightGazeLeft = eyeStats(in: image, row: 2, viewerLeft: true)
    let rightGazeRight = eyeStats(in: image, row: 2, viewerLeft: false)
    let leftWinkViewerLeft = eyeStats(in: image, row: 3, viewerLeft: true)
    let leftWinkViewerRight = eyeStats(in: image, row: 3, viewerLeft: false)
    let rightWinkViewerLeft = eyeStats(in: image, row: 4, viewerLeft: true)
    let rightWinkViewerRight = eyeStats(in: image, row: 4, viewerLeft: false)

    try require(
        [centerLeft, centerRight, leftGazeLeft, leftGazeRight, rightGazeLeft, rightGazeRight]
            .allSatisfy { $0.darkPixelCount > 250 },
        "Talking rows 1-3 must keep both eyes open"
    )
    let centerGaze = (centerLeft.centroidX + centerRight.centroidX) / 2
    let anatomicalLeftGaze = (leftGazeLeft.centroidX + leftGazeRight.centroidX) / 2
    let anatomicalRightGaze = (rightGazeLeft.centroidX + rightGazeRight.centroidX) / 2
    try require(
        anatomicalLeftGaze > centerGaze + 0.25,
        "Talking row 2 must gaze toward the avatar's anatomical left"
    )
    try require(
        anatomicalRightGaze < centerGaze - 0.25,
        "Talking row 3 must gaze toward the avatar's anatomical right"
    )
    try require(
        leftWinkViewerLeft.darkPixelCount > 250
            && leftWinkViewerRight.darkPixelCount < 200,
        "Talking row 4 must close the viewer-right/anatomical-left eye"
    )
    try require(
        rightWinkViewerLeft.darkPixelCount < 200
            && rightWinkViewerRight.darkPixelCount > 250,
        "Talking row 5 must close the viewer-left/anatomical-right eye"
    )
}

private func testTransparentGreenPreservation(
    normalizer: URL,
    temporaryDirectory: URL
) throws {
    let input = temporaryDirectory.appendingPathComponent("transparent-green.png")
    let output = temporaryDirectory.appendingPathComponent("normalized-green.png")
    let preview = temporaryDirectory.appendingPathComponent("normalized-green-preview.png")
    try writeTransparentGreenFixture(to: input)
    try runSwiftScript(normalizer, arguments: [input.path, output.path, preview.path])

    let normalized = try decodePNG(output)
    var visiblePixels = 0
    var preservedGreenPixels = 0
    for pixel in 0..<(normalized.width * normalized.height) {
        let offset = pixel * 4
        guard normalized.bytes[offset + 3] > 4 else { continue }
        visiblePixels += 1
        if normalized.bytes[offset + 1] > normalized.bytes[offset]
            && normalized.bytes[offset + 1] > normalized.bytes[offset + 2] {
            preservedGreenPixels += 1
        }
    }
    try require(visiblePixels > 100_000, "Normalizer erased transparent green artwork")
    try require(
        preservedGreenPixels == visiblePixels,
        "Normalizer changed transparent green artwork colors"
    )
    try require(
        normalized.bytes[3] == 0,
        "Normalized transparent background must remain transparent"
    )
}

private func runTests() throws {
    let scriptsDirectory = URL(fileURLWithPath: #filePath)
        .standardizedFileURL
        .deletingLastPathComponent()
    let temporaryDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("taption-avatar-script-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(
        at: temporaryDirectory,
        withIntermediateDirectories: true
    )
    defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

    try testGeneratedTalkingContract(
        generator: scriptsDirectory.appendingPathComponent("generate_tapti_avatar_pack.swift"),
        temporaryDirectory: temporaryDirectory
    )
    try testTransparentGreenPreservation(
        normalizer: scriptsDirectory.appendingPathComponent("normalize_avatar_imagegen_sheet.swift"),
        temporaryDirectory: temporaryDirectory
    )
}

do {
    try runTests()
    print("PASS: avatar asset script regression tests (3/3)")
} catch {
    FileHandle.standardError.write(Data("FAIL: \(error.localizedDescription)\n".utf8))
    exit(1)
}
