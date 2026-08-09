#!/usr/bin/env swift

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private let gridDimension = 5
private let tileSide = 360
private let sheetSide = gridDimension * tileSide
private let desiredFaceDimension = 280.0
private let faceDestinationX = Double(tileSide) / 2
// The eroded face anchor excludes the pointed ear tips. Six pixels of visual
// compensation keeps the complete head centered inside the circular crop.
private let faceDestinationY = Double(tileSide) / 2 + 6
private let artworkSafeRadius = 174.0
private let minimumEffectComponentArea = 12

private struct PixelBuffer {
    let width: Int
    let height: Int
    var bytes: [UInt8]
}

private struct Bounds {
    var minX: Int
    var minY: Int
    var maxX: Int
    var maxY: Int

    var width: Int { maxX - minX + 1 }
    var height: Int { maxY - minY + 1 }
    var centerX: Double { Double(minX + maxX + 1) / 2 }
    var centerY: Double { Double(minY + maxY + 1) / 2 }
}

private struct CellAnalysis {
    let faceCenterX: Double
    let faceCenterY: Double
    let sourceFaceDimension: Double
    let componentIndices: [Int]
    let attachedTopEffectPixels: Set<Int>
    let attachedTopEffectShift: (x: Int, y: Int)
}

private struct RawCellAnalysis {
    let faceBounds: Bounds
    let componentIndices: [Int]
}

private struct PixelComponent {
    let pixels: [Int]
    let bounds: Bounds

    var area: Int { pixels.count }
}

private struct PreparedSheet {
    let image: PixelBuffer
    let pixelOwners: [Int16]
    let cells: [CellAnalysis]
}

private func robustFaceBounds(
    of component: PixelComponent,
    componentWidth: Int
) -> Bounds {
    let localWidth = component.bounds.width
    let localHeight = component.bounds.height
    var mask = [Bool](repeating: false, count: localWidth * localHeight)
    for pixel in component.pixels {
        let localX = pixel % componentWidth - component.bounds.minX
        let localY = pixel / componentWidth - component.bounds.minY
        mask[localY * localWidth + localX] = true
    }

    let erosionIterations = 8
    for _ in 0..<erosionIterations {
        var eroded = [Bool](repeating: false, count: mask.count)
        guard localWidth > 2, localHeight > 2 else { break }
        for y in 1..<(localHeight - 1) {
            for x in 1..<(localWidth - 1) {
                var survives = true
                for offsetY in -1...1 {
                    for offsetX in -1...1
                    where !mask[(y + offsetY) * localWidth + x + offsetX] {
                        survives = false
                        break
                    }
                    if !survives { break }
                }
                eroded[y * localWidth + x] = survives
            }
        }
        mask = eroded
    }

    var visited = [Bool](repeating: false, count: mask.count)
    var largestArea = 0
    var largestBounds: Bounds?
    for start in mask.indices where mask[start] && !visited[start] {
        visited[start] = true
        var queue = [start]
        var cursor = 0
        var bounds = Bounds(
            minX: start % localWidth,
            minY: start / localWidth,
            maxX: start % localWidth,
            maxY: start / localWidth
        )
        while cursor < queue.count {
            let pixel = queue[cursor]
            cursor += 1
            let x = pixel % localWidth
            let y = pixel / localWidth
            bounds.minX = min(bounds.minX, x)
            bounds.minY = min(bounds.minY, y)
            bounds.maxX = max(bounds.maxX, x)
            bounds.maxY = max(bounds.maxY, y)
            for offsetY in -1...1 {
                for offsetX in -1...1 where offsetX != 0 || offsetY != 0 {
                    let nextX = x + offsetX
                    let nextY = y + offsetY
                    guard nextX >= 0, nextX < localWidth,
                          nextY >= 0, nextY < localHeight else { continue }
                    let next = nextY * localWidth + nextX
                    guard mask[next], !visited[next] else { continue }
                    visited[next] = true
                    queue.append(next)
                }
            }
        }
        if queue.count > largestArea {
            largestArea = queue.count
            largestBounds = bounds
        }
    }
    guard let largestBounds else { return component.bounds }
    return Bounds(
        minX: component.bounds.minX
            + max(0, largestBounds.minX - erosionIterations),
        minY: component.bounds.minY
            + max(0, largestBounds.minY - erosionIterations),
        maxX: component.bounds.minX
            + min(localWidth - 1, largestBounds.maxX + erosionIterations),
        maxY: component.bounds.minY
            + min(localHeight - 1, largestBounds.maxY + erosionIterations)
    )
}

private func clamp(_ value: Double, minimum: Double = 0, maximum: Double = 1) -> Double {
    min(maximum, max(minimum, value))
}

private func decodePNG(at url: URL) throws -> PixelBuffer {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw NSError(domain: "AvatarSheetNormalizer", code: 1)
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
    guard rendered else {
        throw NSError(domain: "AvatarSheetNormalizer", code: 2)
    }
    return PixelBuffer(width: image.width, height: image.height, bytes: bytes)
}

private func estimatedBackgroundColor(_ image: PixelBuffer) -> (red: Double, green: Double, blue: Double) {
    let samples = [
        (1, 1),
        (image.width - 2, 1),
        (1, image.height - 2),
        (image.width - 2, image.height - 2)
    ]
    var red = 0.0
    var green = 0.0
    var blue = 0.0
    for (x, y) in samples {
        let index = ((y * image.width) + x) * 4
        red += Double(image.bytes[index]) / 255
        green += Double(image.bytes[index + 1]) / 255
        blue += Double(image.bytes[index + 2]) / 255
    }
    let divisor = Double(samples.count)
    return (red / divisor, green / divisor, blue / divisor)
}

private func removeChromaGreen(from image: PixelBuffer) -> PixelBuffer {
    let background = estimatedBackgroundColor(image)
    let backgroundExcess = max(
        0.5,
        background.green - max(background.red, background.blue)
    )
    var result = image
    for pixel in 0..<(image.width * image.height) {
        let index = pixel * 4
        let sourceAlpha = Double(image.bytes[index + 3]) / 255
        let red = Double(image.bytes[index]) / 255
        let green = Double(image.bytes[index + 1]) / 255
        let blue = Double(image.bytes[index + 2]) / 255
        let greenExcess = max(0, green - max(red, blue))
        var alpha = sourceAlpha * clamp(1 - (greenExcess / backgroundExcess))
        if alpha < 0.035 { alpha = 0 }

        let removedBackground = 1 - alpha
        let premultipliedRed = clamp(red - removedBackground * background.red, maximum: alpha)
        let premultipliedGreen = clamp(green - removedBackground * background.green, maximum: alpha)
        let premultipliedBlue = clamp(blue - removedBackground * background.blue, maximum: alpha)
        result.bytes[index] = UInt8((premultipliedRed * 255).rounded())
        result.bytes[index + 1] = UInt8((premultipliedGreen * 255).rounded())
        result.bytes[index + 2] = UInt8((premultipliedBlue * 255).rounded())
        result.bytes[index + 3] = UInt8((alpha * 255).rounded())
    }
    return result
}

private func hasTransparency(_ image: PixelBuffer) -> Bool {
    stride(from: 3, to: image.bytes.count, by: 4).contains { index in
        image.bytes[index] < 255
    }
}

private func pixelIsVisible(_ image: PixelBuffer, x: Int, y: Int, threshold: UInt8) -> Bool {
    image.bytes[(((y * image.width) + x) * 4) + 3] >= threshold
}

private func connectedComponents(
    in image: PixelBuffer,
    originX: Int,
    originY: Int,
    width: Int,
    height: Int,
    threshold: UInt8
) -> [PixelComponent] {
    var visited = [Bool](repeating: false, count: width * height)
    var components: [PixelComponent] = []

    for localY in 0..<height {
        for localX in 0..<width {
            let localIndex = localY * width + localX
            guard !visited[localIndex],
                  pixelIsVisible(
                      image,
                      x: originX + localX,
                      y: originY + localY,
                      threshold: threshold
                  ) else {
                continue
            }

            visited[localIndex] = true
            var queue = [localIndex]
            var cursor = 0
            var pixels: [Int] = []
            var bounds = Bounds(
                minX: localX,
                minY: localY,
                maxX: localX,
                maxY: localY
            )
            while cursor < queue.count {
                let index = queue[cursor]
                cursor += 1
                pixels.append(index)
                let x = index % width
                let y = index / width
                bounds.minX = min(bounds.minX, x)
                bounds.minY = min(bounds.minY, y)
                bounds.maxX = max(bounds.maxX, x)
                bounds.maxY = max(bounds.maxY, y)

                for offsetY in -1...1 {
                    for offsetX in -1...1 where offsetX != 0 || offsetY != 0 {
                        let nextX = x + offsetX
                        let nextY = y + offsetY
                        guard nextX >= 0, nextX < width,
                              nextY >= 0, nextY < height else {
                            continue
                        }
                        let nextIndex = nextY * width + nextX
                        guard !visited[nextIndex],
                              pixelIsVisible(
                                  image,
                                  x: originX + nextX,
                                  y: originY + nextY,
                                  threshold: threshold
                              ) else {
                            continue
                        }
                        visited[nextIndex] = true
                        queue.append(nextIndex)
                    }
                }
            }
            components.append(PixelComponent(pixels: pixels, bounds: bounds))
        }
    }
    return components
}

private func sourceShiftForEffect(
    _ component: PixelComponent,
    faceCenterX: Double,
    faceCenterY: Double,
    componentWidth: Int,
    scale: Double
) -> (x: Int, y: Int) {
    let safeCenter = Double(tileSide) / 2
    let mappedPoints = component.pixels.map { pixel -> (x: Double, y: Double) in
        let sourceX = Double(pixel % componentWidth)
        let sourceY = Double(pixel / componentWidth)
        return (
            faceDestinationX + (sourceX + 0.5 - faceCenterX) * scale,
            faceDestinationY + (sourceY + 0.5 - faceCenterY) * scale
        )
    }
    guard !mappedPoints.isEmpty else { return (0, 0) }

    let minimumX = mappedPoints.map(\.x).min() ?? safeCenter
    let maximumX = mappedPoints.map(\.x).max() ?? safeCenter
    let minimumY = mappedPoints.map(\.y).min() ?? safeCenter
    let maximumY = mappedPoints.map(\.y).max() ?? safeCenter
    let destinationX = safeCenter - (minimumX + maximumX) / 2
    let destinationY = safeCenter - (minimumY + maximumY) / 2

    func fits(shiftX: Double, shiftY: Double) -> Bool {
        mappedPoints.allSatisfy { point in
            hypot(
                point.x + shiftX - safeCenter,
                point.y + shiftY - safeCenter
            ) <= artworkSafeRadius
        }
    }
    guard !fits(shiftX: 0, shiftY: 0) else { return (0, 0) }

    for step in 1...200 {
        let fraction = Double(step) / 200
        let shiftX = destinationX * fraction
        let shiftY = destinationY * fraction
        if fits(shiftX: shiftX, shiftY: shiftY) {
            return (
                Int((shiftX / scale).rounded()),
                Int((shiftY / scale).rounded())
            )
        }
    }
    return (
        Int((destinationX / scale).rounded()),
        Int((destinationY / scale).rounded())
    )
}

private func median(_ values: [Double]) -> Double {
    let sorted = values.sorted()
    guard !sorted.isEmpty else { return 0 }
    let middle = sorted.count / 2
    if sorted.count.isMultiple(of: 2) {
        return (sorted[middle - 1] + sorted[middle]) / 2
    }
    return sorted[middle]
}

private func prepareSheet(from image: PixelBuffer) throws -> PreparedSheet {
    let components = connectedComponents(
        in: image,
        originX: 0,
        originY: 0,
        width: image.width,
        height: image.height,
        threshold: 4
    )
    let meaningfulIndices = components.indices.filter { index in
        let component = components[index]
        return component.area >= minimumEffectComponentArea
            && component.bounds.width >= 3
            && component.bounds.height >= 3
    }
    guard meaningfulIndices.count >= gridDimension * gridDimension else {
        throw NSError(domain: "AvatarSheetNormalizer", code: 10)
    }

    let faceIndices = meaningfulIndices
        .sorted { components[$0].area > components[$1].area }
        .prefix(gridDimension * gridDimension)
        .sorted { components[$0].bounds.centerY < components[$1].bounds.centerY }
    var orderedFaceIndices: [Int] = []
    for row in 0..<gridDimension {
        let start = row * gridDimension
        let rowFaces = faceIndices[start..<(start + gridDimension)]
            .sorted { components[$0].bounds.centerX < components[$1].bounds.centerX }
        orderedFaceIndices.append(contentsOf: rowFaces)
    }

    let faceIndexSet = Set(orderedFaceIndices)
    var assignedComponents = orderedFaceIndices.map { [$0] }
    for componentIndex in meaningfulIndices where !faceIndexSet.contains(componentIndex) {
        let componentCenter = (
            x: components[componentIndex].bounds.centerX,
            y: components[componentIndex].bounds.centerY
        )
        guard let nearestCell = orderedFaceIndices.indices.min(by: { left, right in
            let leftBounds = components[orderedFaceIndices[left]].bounds
            let rightBounds = components[orderedFaceIndices[right]].bounds
            let leftDistance = hypot(
                componentCenter.x - leftBounds.centerX,
                componentCenter.y - leftBounds.centerY
            )
            let rightDistance = hypot(
                componentCenter.x - rightBounds.centerX,
                componentCenter.y - rightBounds.centerY
            )
            return leftDistance < rightDistance
        }) else { continue }
        assignedComponents[nearestCell].append(componentIndex)
    }

    let rawCells = orderedFaceIndices.indices.map { cellIndex in
        let face = components[orderedFaceIndices[cellIndex]]
        return RawCellAnalysis(
            faceBounds: robustFaceBounds(
                of: face,
                componentWidth: image.width
            ),
            componentIndices: assignedComponents[cellIndex]
        )
    }
    let rawDimensions = rawCells.map { cell in
        Double(max(cell.faceBounds.width, cell.faceBounds.height))
    }
    let medianFaceDimension = median(rawDimensions)
    let attachedTopEffectFlags = rawCells.indices.map { cellIndex in
        let rawBounds = rawCells[cellIndex].faceBounds
        let faceComponent = components[orderedFaceIndices[cellIndex]]
        let dimension = rawDimensions[cellIndex]
        return Double(faceComponent.bounds.minY)
            < rawBounds.centerY - dimension * 0.62
    }
    let needsStableFaceAnchor = rawCells.indices.map { cellIndex in
        attachedTopEffectFlags[cellIndex]
            || abs(rawDimensions[cellIndex] - medianFaceDimension)
                / max(1, medianFaceDimension) >= 0.025
    }
    let cells = rawCells.indices.map { cellIndex in
        let rawBounds = rawCells[cellIndex].faceBounds
        let column = cellIndex % gridDimension
        let row = cellIndex / gridDimension
        let stableColumnIndices = rawCells.indices.filter { candidate in
            candidate % gridDimension == column
                && !needsStableFaceAnchor[candidate]
        }
        let stableRowIndices = rawCells.indices.filter { candidate in
            candidate / gridDimension == row
                && !needsStableFaceAnchor[candidate]
        }
        let shouldStabilize = needsStableFaceAnchor[cellIndex]
        let faceCenterX = shouldStabilize && !stableColumnIndices.isEmpty
            ? median(stableColumnIndices.map { rawCells[$0].faceBounds.centerX })
            : rawBounds.centerX
        let faceCenterY = shouldStabilize && !stableRowIndices.isEmpty
            ? median(stableRowIndices.map { rawCells[$0].faceBounds.centerY })
            : rawBounds.centerY
        let sourceFaceDimension = shouldStabilize
            ? medianFaceDimension
            : rawDimensions[cellIndex]
        let faceComponent = components[orderedFaceIndices[cellIndex]]
        let hasAttachedTopEffect = attachedTopEffectFlags[cellIndex]
        let attachedTopEffectPixels = Set(hasAttachedTopEffect
            ? faceComponent.pixels.filter { pixel in
                Double(pixel / image.width) + 0.5
                    < faceCenterY - sourceFaceDimension * 0.58
            }
            : [])
        let attachedEffectCenterX: Double = {
            guard !attachedTopEffectPixels.isEmpty else { return faceCenterX }
            let horizontalPositions = attachedTopEffectPixels.map { $0 % image.width }
            guard let minimum = horizontalPositions.min(),
                  let maximum = horizontalPositions.max() else {
                return faceCenterX
            }
            return Double(minimum + maximum + 1) / 2
        }()
        let horizontalDirection = attachedEffectCenterX >= faceCenterX ? -1.0 : 1.0
        let attachedTopEffectShift = attachedTopEffectPixels.isEmpty
            ? (x: 0, y: 0)
            : (
                x: Int((horizontalDirection * sourceFaceDimension * 0.22).rounded()),
                y: Int((sourceFaceDimension * 0.28).rounded())
            )
        return CellAnalysis(
            faceCenterX: faceCenterX,
            faceCenterY: faceCenterY,
            sourceFaceDimension: sourceFaceDimension,
            componentIndices: rawCells[cellIndex].componentIndices,
            attachedTopEffectPixels: attachedTopEffectPixels,
            attachedTopEffectShift: attachedTopEffectShift
        )
    }
    if ProcessInfo.processInfo.environment["TAPTION_AVATAR_NORMALIZER_METRICS"] == "1" {
        for index in cells.indices {
            let raw = rawCells[index]
            let cell = cells[index]
            print(
                "cell=\(index + 1) outer=\(raw.faceBounds.width)x"
                    + "\(raw.faceBounds.height) center=(\(cell.faceCenterX),"
                    + "\(cell.faceCenterY)) dimension=\(cell.sourceFaceDimension)"
                    + " attachedTopEffect=\(!cell.attachedTopEffectPixels.isEmpty)"
            )
        }
    }

    var prepared = PixelBuffer(
        width: image.width,
        height: image.height,
        bytes: [UInt8](repeating: 0, count: image.width * image.height * 4)
    )
    var pixelOwners = [Int16](repeating: -1, count: image.width * image.height)
    for (cellIndex, cell) in cells.enumerated() {
        let scale = desiredFaceDimension / cell.sourceFaceDimension

        for componentIndex in cell.componentIndices {
            let component = components[componentIndex]
            let isFaceComponent = componentIndex == orderedFaceIndices[cellIndex]
            let shift = isFaceComponent
                ? (x: 0, y: 0)
                : sourceShiftForEffect(
                    component,
                    faceCenterX: cell.faceCenterX,
                    faceCenterY: cell.faceCenterY,
                    componentWidth: image.width,
                    scale: scale
                )
            for pixel in component.pixels {
                let sourceX = pixel % image.width
                let sourceY = pixel / image.width
                let pixelShift = isFaceComponent
                    && cell.attachedTopEffectPixels.contains(pixel)
                    ? cell.attachedTopEffectShift
                    : shift
                let destinationX = sourceX + pixelShift.x
                let destinationY = sourceY + pixelShift.y
                guard destinationX >= 0, destinationX < image.width,
                      destinationY >= 0, destinationY < image.height else {
                    continue
                }
                let destinationPixel = destinationY * image.width + destinationX
                compositePixel(
                    from: image,
                    sourceIndex: pixel * 4,
                    into: &prepared,
                    destinationIndex: destinationPixel * 4
                )
                pixelOwners[destinationPixel] = Int16(cellIndex)
            }
        }
    }
    return PreparedSheet(
        image: prepared,
        pixelOwners: pixelOwners,
        cells: cells
    )
}

private func bilinearSample(
    _ sheet: PreparedSheet,
    cellIndex: Int,
    x: Double,
    y: Double
) -> (Double, Double, Double, Double) {
    let image = sheet.image
    guard x >= 0, y >= 0, x <= Double(image.width - 1), y <= Double(image.height - 1) else {
        return (0, 0, 0, 0)
    }
    let x0 = Int(floor(x))
    let y0 = Int(floor(y))
    let x1 = min(image.width - 1, x0 + 1)
    let y1 = min(image.height - 1, y0 + 1)
    let fractionX = x - Double(x0)
    let fractionY = y - Double(y0)

    func channel(_ x: Int, _ y: Int, _ offset: Int) -> Double {
        guard sheet.pixelOwners[y * image.width + x] == Int16(cellIndex) else {
            return 0
        }
        return Double(image.bytes[(((y * image.width) + x) * 4) + offset]) / 255
    }
    func interpolate(_ offset: Int) -> Double {
        let top = channel(x0, y0, offset) * (1 - fractionX) + channel(x1, y0, offset) * fractionX
        let bottom = channel(x0, y1, offset) * (1 - fractionX) + channel(x1, y1, offset) * fractionX
        return top * (1 - fractionY) + bottom * fractionY
    }
    return (interpolate(0), interpolate(1), interpolate(2), interpolate(3))
}

private func normalize(_ sheet: PreparedSheet) -> (image: PixelBuffer, faceDimension: Double) {
    // Decorative effects never shrink the character. They move with the face
    // toward the tile center and the 360×360 destination is the hard clip, so
    // no heart, Z mark, punctuation, or other effect can leak into a neighbor.
    let faceDimension = desiredFaceDimension
    var output = PixelBuffer(
        width: sheetSide,
        height: sheetSide,
        bytes: [UInt8](repeating: 0, count: sheetSide * sheetSide * 4)
    )

    for (cellIndex, cell) in sheet.cells.enumerated() {
        let column = cellIndex % gridDimension
        let row = cellIndex / gridDimension
        let scale = faceDimension / cell.sourceFaceDimension
        for destinationY in 0..<tileSide {
            for destinationX in 0..<tileSide {
                let sourceX = cell.faceCenterX
                    + (Double(destinationX) + 0.5 - faceDestinationX) / scale
                    - 0.5
                let sourceY = cell.faceCenterY
                    + (Double(destinationY) + 0.5 - faceDestinationY) / scale
                    - 0.5
                let sample = bilinearSample(
                    sheet,
                    cellIndex: cellIndex,
                    x: sourceX,
                    y: sourceY
                )
                let outputX = column * tileSide + destinationX
                let outputY = row * tileSide + destinationY
                let outputIndex = ((outputY * sheetSide) + outputX) * 4
                output.bytes[outputIndex] = UInt8((clamp(sample.0) * 255).rounded())
                output.bytes[outputIndex + 1] = UInt8((clamp(sample.1) * 255).rounded())
                output.bytes[outputIndex + 2] = UInt8((clamp(sample.2) * 255).rounded())
                output.bytes[outputIndex + 3] = UInt8((clamp(sample.3) * 255).rounded())
            }
        }
    }
    return (sanitizeNormalizedSheet(output), faceDimension)
}

private func componentFitsSafeCircle(
    _ component: PixelComponent,
    shiftX: Int,
    shiftY: Int
) -> Bool {
    let center = Double(tileSide) / 2
    for pixel in component.pixels {
        let x = pixel % tileSide + shiftX
        let y = pixel / tileSide + shiftY
        guard x >= 0, x < tileSide, y >= 0, y < tileSide else { return false }
        let dx = Double(x) + 0.5 - center
        let dy = Double(y) + 0.5 - center
        if hypot(dx, dy) > artworkSafeRadius { return false }
    }
    return true
}

private func inwardShift(for component: PixelComponent) -> (x: Int, y: Int) {
    guard !componentFitsSafeCircle(component, shiftX: 0, shiftY: 0) else {
        return (0, 0)
    }
    let center = Double(tileSide) / 2
    let destinationX = center - component.bounds.centerX
    let destinationY = center - component.bounds.centerY
    for step in 1...200 {
        let fraction = Double(step) / 200
        let shiftX = Int((destinationX * fraction).rounded())
        let shiftY = Int((destinationY * fraction).rounded())
        if componentFitsSafeCircle(
            component,
            shiftX: shiftX,
            shiftY: shiftY
        ) {
            return (shiftX, shiftY)
        }
    }
    return (
        Int(destinationX.rounded()),
        Int(destinationY.rounded())
    )
}

private func compositePixel(
    from source: PixelBuffer,
    sourceIndex: Int,
    into destination: inout PixelBuffer,
    destinationIndex: Int
) {
    let sourceAlpha = Double(source.bytes[sourceIndex + 3]) / 255
    guard sourceAlpha > 0 else { return }
    let destinationAlpha = Double(destination.bytes[destinationIndex + 3]) / 255
    for channel in 0..<3 {
        let sourceValue = Double(source.bytes[sourceIndex + channel]) / 255
        let destinationValue = Double(destination.bytes[destinationIndex + channel]) / 255
        destination.bytes[destinationIndex + channel] = UInt8(
            (clamp(sourceValue + destinationValue * (1 - sourceAlpha)) * 255).rounded()
        )
    }
    destination.bytes[destinationIndex + 3] = UInt8(
        (clamp(sourceAlpha + destinationAlpha * (1 - sourceAlpha)) * 255).rounded()
    )
}

private func sanitizeNormalizedSheet(_ image: PixelBuffer) -> PixelBuffer {
    let source = image
    var result = image
    for row in 0..<gridDimension {
        for column in 0..<gridDimension {
            let originX = column * tileSide
            let originY = row * tileSide
            let components = connectedComponents(
                in: source,
                originX: originX,
                originY: originY,
                width: tileSide,
                height: tileSide,
                threshold: 4
            )
            guard let faceIndex = components.indices.max(
                by: { components[$0].area < components[$1].area }
            ) else { continue }

            for localY in 0..<tileSide {
                for localX in 0..<tileSide {
                    let index = (((originY + localY) * sheetSide) + originX + localX) * 4
                    result.bytes[index] = 0
                    result.bytes[index + 1] = 0
                    result.bytes[index + 2] = 0
                    result.bytes[index + 3] = 0
                }
            }

            let orderedIndices = [faceIndex]
                + components.indices.filter { $0 != faceIndex }
            for componentIndex in orderedIndices {
                let component = components[componentIndex]
                let isFace = componentIndex == faceIndex
                let isMeaningfulEffect = component.area >= minimumEffectComponentArea
                    && component.bounds.width >= 3
                    && component.bounds.height >= 3
                guard isFace || isMeaningfulEffect else { continue }
                let shift = isFace ? (x: 0, y: 0) : inwardShift(for: component)

                for pixel in component.pixels {
                    let sourceLocalX = pixel % tileSide
                    let sourceLocalY = pixel / tileSide
                    let destinationLocalX = sourceLocalX + shift.x
                    let destinationLocalY = sourceLocalY + shift.y
                    guard destinationLocalX >= 0, destinationLocalX < tileSide,
                          destinationLocalY >= 0, destinationLocalY < tileSide else {
                        continue
                    }
                    let dx = Double(destinationLocalX) + 0.5 - Double(tileSide) / 2
                    let dy = Double(destinationLocalY) + 0.5 - Double(tileSide) / 2
                    guard hypot(dx, dy) <= artworkSafeRadius else { continue }

                    let sourceIndex = (
                        ((originY + sourceLocalY) * sheetSide)
                            + originX + sourceLocalX
                    ) * 4
                    let destinationIndex = (
                        ((originY + destinationLocalY) * sheetSide)
                            + originX + destinationLocalX
                    ) * 4
                    compositePixel(
                        from: source,
                        sourceIndex: sourceIndex,
                        into: &result,
                        destinationIndex: destinationIndex
                    )
                }
            }
        }
    }
    return result
}

private func gridPreview(of image: PixelBuffer) -> PixelBuffer {
    var preview = image
    func blendGuidePixel(x: Int, y: Int, coverage: Double = 1) {
        guard x >= 0, x < preview.width, y >= 0, y < preview.height else { return }
        let lineAlpha = 0.5 * clamp(coverage)
        let linePremultipliedGray = 0.5 * lineAlpha
        let index = ((y * preview.width) + x) * 4
        let destinationAlpha = Double(preview.bytes[index + 3]) / 255
        for offset in 0..<3 {
            let destination = Double(preview.bytes[index + offset]) / 255
            let value = linePremultipliedGray + destination * (1 - lineAlpha)
            preview.bytes[index + offset] = UInt8((clamp(value) * 255).rounded())
        }
        let alpha = lineAlpha + destinationAlpha * (1 - lineAlpha)
        preview.bytes[index + 3] = UInt8((clamp(alpha) * 255).rounded())
    }

    for boundary in 0...gridDimension {
        let coordinate = min(sheetSide - 1, boundary * tileSide)
        for position in 0..<sheetSide {
            blendGuidePixel(x: coordinate, y: position)
            blendGuidePixel(x: position, y: coordinate)
        }
    }

    let circleRadius = Double(tileSide) / 2 - 0.5
    for row in 0..<gridDimension {
        for column in 0..<gridDimension {
            for localY in 0..<tileSide {
                for localX in 0..<tileSide {
                    let distance = hypot(
                        Double(localX) + 0.5 - Double(tileSide) / 2,
                        Double(localY) + 0.5 - Double(tileSide) / 2
                    )
                    let coverage = clamp(0.75 - abs(distance - circleRadius))
                    guard coverage > 0 else { continue }
                    blendGuidePixel(
                        x: column * tileSide + localX,
                        y: row * tileSide + localY,
                        coverage: coverage
                    )
                }
            }
        }
    }
    return preview
}

private func writePNG(_ image: PixelBuffer, to url: URL) throws {
    let data = image.bytes.withUnsafeBytes { Data($0) }
    guard let provider = CGDataProvider(data: data as CFData),
          let cgImage = CGImage(
              width: image.width,
              height: image.height,
              bitsPerComponent: 8,
              bitsPerPixel: 32,
              bytesPerRow: image.width * 4,
              space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGBitmapInfo(
                  rawValue: CGImageAlphaInfo.premultipliedLast.rawValue
                      | CGBitmapInfo.byteOrder32Big.rawValue
              ),
              provider: provider,
              decode: nil,
              shouldInterpolate: true,
              intent: .defaultIntent
          ),
          let destination = CGImageDestinationCreateWithURL(
              url as CFURL,
              UTType.png.identifier as CFString,
              1,
              nil
          ) else {
        throw NSError(domain: "AvatarSheetNormalizer", code: 30)
    }
    CGImageDestinationAddImage(destination, cgImage, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "AvatarSheetNormalizer", code: 31)
    }
}

private func run() throws {
    if CommandLine.arguments.count == 4,
       CommandLine.arguments[1] == "--preview-only" {
        let inputURL = URL(fileURLWithPath: CommandLine.arguments[2])
        let previewURL = URL(fileURLWithPath: CommandLine.arguments[3])
        let decoded = try decodePNG(at: inputURL)
        guard decoded.width == sheetSide, decoded.height == sheetSide else {
            throw NSError(domain: "AvatarSheetNormalizer", code: 40)
        }
        try writePNG(gridPreview(of: decoded), to: previewURL)
        print(
            "preview=\(previewURL.path) size=\(sheetSide)x\(sheetSide) "
                + "tile=\(tileSide)x\(tileSide)"
        )
        return
    }

    if CommandLine.arguments.count == 3,
       CommandLine.arguments[1] == "--blank-template" {
        let outputURL = URL(fileURLWithPath: CommandLine.arguments[2])
        let transparent = PixelBuffer(
            width: sheetSide,
            height: sheetSide,
            bytes: [UInt8](repeating: 0, count: sheetSide * sheetSide * 4)
        )
        try writePNG(gridPreview(of: transparent), to: outputURL)
        print(
            "template=\(outputURL.path) size=\(sheetSide)x\(sheetSide) "
                + "tile=\(tileSide)x\(tileSide)"
        )
        return
    }

    guard CommandLine.arguments.count == 4 else {
        FileHandle.standardError.write(
            Data(
                "usage: normalize_avatar_imagegen_sheet.swift INPUT OUTPUT GRID_PREVIEW\n"
                    .appending(
                        "   or: normalize_avatar_imagegen_sheet.swift "
                            + "--preview-only INPUT GRID_PREVIEW\n"
                    )
                    .appending(
                        "   or: normalize_avatar_imagegen_sheet.swift "
                            + "--blank-template OUTPUT\n"
                    )
                    .utf8
            )
        )
        exit(64)
    }

    let inputURL = URL(fileURLWithPath: CommandLine.arguments[1])
    let outputURL = URL(fileURLWithPath: CommandLine.arguments[2])
    let previewURL = URL(fileURLWithPath: CommandLine.arguments[3])
    let decoded = try decodePNG(at: inputURL)
    // An input that already carries transparency has authoritative alpha.
    // Chroma-keying it would erase legitimate green character artwork.
    let keyed = hasTransparency(decoded) ? decoded : removeChromaGreen(from: decoded)
    let prepared = try prepareSheet(from: keyed)
    let normalized = normalize(prepared)
    try writePNG(normalized.image, to: outputURL)
    try writePNG(gridPreview(of: normalized.image), to: previewURL)
    let faceDimensionText = String(format: "%.1f", normalized.faceDimension)
    print(
        "normalized=\(outputURL.path) size=\(sheetSide)x\(sheetSide) "
            + "tile=\(tileSide)x\(tileSide) faceDimension=\(faceDimensionText) "
            + "gridPreview=\(previewURL.path)"
    )
}

try run()
