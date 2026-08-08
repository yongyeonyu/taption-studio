#!/usr/bin/env swift

import AppKit
import CoreGraphics
import Foundation
import ImageIO

private enum PackKind {
    case talking
    case expression
}

private enum PackCharacter {
    case tapti
    case ownerCat
}

private let sheetSide = 1_800
private let cellSide = 360
private let gridSide = 5

private let navy = CGColor(red: 0.035, green: 0.075, blue: 0.18, alpha: 1)
private let mint = CGColor(red: 0.28, green: 0.84, blue: 0.68, alpha: 1)
private let mintLight = CGColor(red: 0.79, green: 0.98, blue: 0.88, alpha: 1)
private let coral = CGColor(red: 1, green: 0.42, blue: 0.44, alpha: 1)
private let white = CGColor(gray: 1, alpha: 1)
private let catOutline = CGColor(red: 0.43, green: 0.44, blue: 0.45, alpha: 1)
private let catInk = CGColor(red: 0.035, green: 0.035, blue: 0.04, alpha: 1)
private let catPink = CGColor(red: 1, green: 0.38, blue: 0.59, alpha: 1)
private let catTear = CGColor(red: 0.31, green: 0.69, blue: 0.96, alpha: 1)

private func fillEllipse(_ context: CGContext, _ rect: CGRect, _ color: CGColor) {
    context.setFillColor(color)
    context.fillEllipse(in: rect)
}

private func fillRoundedRect(
    _ context: CGContext,
    _ rect: CGRect,
    radius: CGFloat,
    color: CGColor
) {
    context.setFillColor(color)
    context.addPath(
        CGPath(
            roundedRect: rect,
            cornerWidth: radius,
            cornerHeight: radius,
            transform: nil
        )
    )
    context.fillPath()
}

private func strokePath(
    _ context: CGContext,
    points: [CGPoint],
    color: CGColor = navy,
    width: CGFloat = 7
) {
    guard let first = points.first else { return }
    context.saveGState()
    context.setStrokeColor(color)
    context.setLineWidth(width)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.beginPath()
    context.move(to: first)
    for point in points.dropFirst() {
        context.addLine(to: point)
    }
    context.strokePath()
    context.restoreGState()
}

private func drawArm(
    _ context: CGContext,
    shoulder: CGPoint,
    hand: CGPoint,
    open: Bool = false
) {
    strokePath(context, points: [shoulder, hand], color: navy, width: 28)
    strokePath(context, points: [shoulder, hand], color: mint, width: 18)
    fillEllipse(
        context,
        CGRect(x: hand.x - 13, y: hand.y - 13, width: 26, height: 26),
        coral
    )
    context.setStrokeColor(navy)
    context.setLineWidth(5)
    context.strokeEllipse(in: CGRect(x: hand.x - 13, y: hand.y - 13, width: 26, height: 26))
    if open {
        for offset in [-10.0, 0, 10.0] {
            strokePath(
                context,
                points: [
                    CGPoint(x: hand.x + offset * 0.45, y: hand.y - 6),
                    CGPoint(x: hand.x + offset, y: hand.y - 20)
                ],
                color: navy,
                width: 4
            )
        }
    }
}

private func drawHeart(_ context: CGContext, center: CGPoint, scale: CGFloat = 1) {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x, y: center.y + 17 * scale))
    path.addCurve(
        to: CGPoint(x: center.x - 28 * scale, y: center.y - 5 * scale),
        control1: CGPoint(x: center.x - 8 * scale, y: center.y + 6 * scale),
        control2: CGPoint(x: center.x - 30 * scale, y: center.y + 13 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y - 31 * scale),
        control1: CGPoint(x: center.x - 28 * scale, y: center.y - 24 * scale),
        control2: CGPoint(x: center.x - 9 * scale, y: center.y - 32 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x + 28 * scale, y: center.y - 5 * scale),
        control1: CGPoint(x: center.x + 9 * scale, y: center.y - 32 * scale),
        control2: CGPoint(x: center.x + 28 * scale, y: center.y - 24 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y + 17 * scale),
        control1: CGPoint(x: center.x + 30 * scale, y: center.y + 13 * scale),
        control2: CGPoint(x: center.x + 8 * scale, y: center.y + 6 * scale)
    )
    context.setFillColor(coral)
    context.addPath(path)
    context.fillPath()
}

private func drawStar(_ context: CGContext, center: CGPoint, radius: CGFloat) {
    let path = CGMutablePath()
    for index in 0..<10 {
        let angle = (-CGFloat.pi / 2) + CGFloat(index) * CGFloat.pi / 5
        let pointRadius = index.isMultiple(of: 2) ? radius : radius * 0.44
        let point = CGPoint(
            x: center.x + cos(angle) * pointRadius,
            y: center.y + sin(angle) * pointRadius
        )
        index == 0 ? path.move(to: point) : path.addLine(to: point)
    }
    path.closeSubpath()
    context.setFillColor(coral)
    context.addPath(path)
    context.fillPath()
}

private func drawFace(
    _ context: CGContext,
    center: CGPoint,
    talkingColumn: Int?,
    expressionTile: Int?
) {
    let gazeOffset = talkingColumn.map { CGFloat($0 - 2) * 2.4 } ?? 0
    let tile = expressionTile ?? 1
    let closedEyes = [2, 3, 17, 20, 23].contains(tile)
    let angry = [10, 19].contains(tile)
    let sad = [9, 14, 15, 16].contains(tile)

    if closedEyes {
        strokePath(
            context,
            points: [
                CGPoint(x: center.x - 34, y: center.y - 2),
                CGPoint(x: center.x - 24, y: center.y + 5),
                CGPoint(x: center.x - 14, y: center.y - 2)
            ],
            width: 6
        )
        strokePath(
            context,
            points: [
                CGPoint(x: center.x + 14, y: center.y - 2),
                CGPoint(x: center.x + 24, y: center.y + 5),
                CGPoint(x: center.x + 34, y: center.y - 2)
            ],
            width: 6
        )
    } else {
        fillEllipse(
            context,
            CGRect(x: center.x - 33 + gazeOffset, y: center.y - 12, width: 15, height: 25),
            navy
        )
        fillEllipse(
            context,
            CGRect(x: center.x + 18 + gazeOffset, y: center.y - 12, width: 15, height: 25),
            navy
        )
    }

    if angry {
        strokePath(
            context,
            points: [CGPoint(x: center.x - 38, y: center.y - 28), CGPoint(x: center.x - 14, y: center.y - 20)],
            width: 6
        )
        strokePath(
            context,
            points: [CGPoint(x: center.x + 14, y: center.y - 20), CGPoint(x: center.x + 38, y: center.y - 28)],
            width: 6
        )
    } else if sad {
        strokePath(
            context,
            points: [CGPoint(x: center.x - 38, y: center.y - 20), CGPoint(x: center.x - 16, y: center.y - 28)],
            width: 5
        )
        strokePath(
            context,
            points: [CGPoint(x: center.x + 16, y: center.y - 28), CGPoint(x: center.x + 38, y: center.y - 20)],
            width: 5
        )
    }

    let mouthCenter = CGPoint(x: center.x, y: center.y + 27)
    if let talkingColumn {
        switch talkingColumn {
        case 0, 4:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: mouthCenter.x - 13, y: mouthCenter.y - 3))
            path.addQuadCurve(
                to: CGPoint(x: mouthCenter.x + 13, y: mouthCenter.y - 3),
                control: CGPoint(x: mouthCenter.x, y: mouthCenter.y + 12)
            )
            context.setStrokeColor(navy)
            context.setLineWidth(6)
            context.setLineCap(.round)
            context.addPath(path)
            context.strokePath()
        case 1:
            fillEllipse(context, CGRect(x: mouthCenter.x - 7, y: mouthCenter.y - 5, width: 14, height: 16), navy)
        case 2:
            fillEllipse(context, CGRect(x: mouthCenter.x - 11, y: mouthCenter.y - 7, width: 22, height: 23), navy)
        default:
            fillEllipse(context, CGRect(x: mouthCenter.x - 15, y: mouthCenter.y - 9, width: 30, height: 29), navy)
            fillEllipse(context, CGRect(x: mouthCenter.x - 8, y: mouthCenter.y + 7, width: 16, height: 7), coral)
        }
        return
    }

    switch tile {
    case 3, 8, 20, 23:
        fillEllipse(context, CGRect(x: mouthCenter.x - 15, y: mouthCenter.y - 9, width: 30, height: 30), navy)
        fillEllipse(context, CGRect(x: mouthCenter.x - 8, y: mouthCenter.y + 7, width: 16, height: 7), coral)
    case 7, 11, 12, 13, 17, 18, 24:
        fillEllipse(context, CGRect(x: mouthCenter.x - 7, y: mouthCenter.y - 4, width: 14, height: 14), navy)
    case 9, 10, 14, 15, 16, 19:
        let path = CGMutablePath()
        path.move(to: CGPoint(x: mouthCenter.x - 13, y: mouthCenter.y + 7))
        path.addQuadCurve(
            to: CGPoint(x: mouthCenter.x + 13, y: mouthCenter.y + 7),
            control: CGPoint(x: mouthCenter.x, y: mouthCenter.y - 7)
        )
        context.setStrokeColor(navy)
        context.setLineWidth(6)
        context.setLineCap(.round)
        context.addPath(path)
        context.strokePath()
    default:
        let path = CGMutablePath()
        path.move(to: CGPoint(x: mouthCenter.x - 13, y: mouthCenter.y - 3))
        path.addQuadCurve(
            to: CGPoint(x: mouthCenter.x + 13, y: mouthCenter.y - 3),
            control: CGPoint(x: mouthCenter.x, y: mouthCenter.y + 12)
        )
        context.setStrokeColor(navy)
        context.setLineWidth(6)
        context.setLineCap(.round)
        context.addPath(path)
        context.strokePath()
    }

    if tile == 15 {
        fillEllipse(context, CGRect(x: center.x - 47, y: center.y + 8, width: 10, height: 22), coral)
        fillEllipse(context, CGRect(x: center.x + 37, y: center.y + 8, width: 10, height: 22), coral)
    }
}

private func drawAccessory(_ context: CGContext, tile: Int, center: CGPoint) {
    switch tile {
    case 4, 21:
        drawHeart(context, center: CGPoint(x: center.x + 108, y: center.y - 78), scale: 0.65)
    case 7, 11, 12:
        strokePath(
            context,
            points: [
                CGPoint(x: center.x + 100, y: center.y - 92),
                CGPoint(x: center.x + 112, y: center.y - 105),
                CGPoint(x: center.x + 100, y: center.y - 118),
                CGPoint(x: center.x + 91, y: center.y - 111)
            ],
            color: coral,
            width: 7
        )
        fillEllipse(context, CGRect(x: center.x + 96, y: center.y - 92, width: 8, height: 8), coral)
    case 8:
        strokePath(
            context,
            points: [CGPoint(x: center.x + 102, y: center.y - 118), CGPoint(x: center.x + 102, y: center.y - 94)],
            color: coral,
            width: 7
        )
        fillEllipse(context, CGRect(x: center.x + 98, y: center.y - 88, width: 8, height: 8), coral)
    case 10, 19:
        strokePath(context, points: [CGPoint(x: center.x + 88, y: center.y - 103), CGPoint(x: center.x + 116, y: center.y - 119)], color: coral, width: 6)
        strokePath(context, points: [CGPoint(x: center.x + 89, y: center.y - 121), CGPoint(x: center.x + 115, y: center.y - 100)], color: coral, width: 6)
    case 17:
        strokePath(context, points: [CGPoint(x: center.x + 84, y: center.y - 94), CGPoint(x: center.x + 107, y: center.y - 94), CGPoint(x: center.x + 85, y: center.y - 116), CGPoint(x: center.x + 110, y: center.y - 116)], color: coral, width: 6)
    case 20, 23:
        drawStar(context, center: CGPoint(x: center.x - 108, y: center.y - 84), radius: 18)
        drawStar(context, center: CGPoint(x: center.x + 110, y: center.y - 74), radius: 15)
    case 24:
        strokePath(context, points: [CGPoint(x: center.x + 98, y: center.y - 15), CGPoint(x: center.x + 116, y: center.y - 25)], color: coral, width: 5)
        strokePath(context, points: [CGPoint(x: center.x + 98, y: center.y), CGPoint(x: center.x + 122, y: center.y)], color: coral, width: 5)
    default:
        break
    }
}

private func drawMascot(
    _ context: CGContext,
    center: CGPoint,
    tile: Int,
    kind: PackKind
) {
    let talkingRow = (tile - 1) / gridSide
    let talkingColumn = (tile - 1) % gridSide
    let gesture = kind == .talking ? talkingRow : ((tile - 1) % gridSide)
    let leftHand: CGPoint
    let rightHand: CGPoint
    switch gesture {
    case 0:
        leftHand = CGPoint(x: center.x - 76, y: center.y + 91)
        rightHand = CGPoint(x: center.x + 88, y: center.y + 54)
    case 1:
        leftHand = CGPoint(x: center.x - 104, y: center.y + 55)
        rightHand = CGPoint(x: center.x + 104, y: center.y + 55)
    case 2:
        leftHand = CGPoint(x: center.x - 76, y: center.y + 91)
        rightHand = CGPoint(x: center.x + 99, y: center.y + 22)
    case 3:
        leftHand = CGPoint(x: center.x - 76, y: center.y + 91)
        rightHand = CGPoint(x: center.x + 91, y: center.y + 9)
    default:
        leftHand = CGPoint(x: center.x - 88, y: center.y + 52)
        rightHand = CGPoint(x: center.x + 88, y: center.y + 52)
    }

    drawArm(
        context,
        shoulder: CGPoint(x: center.x - 48, y: center.y + 56),
        hand: leftHand,
        open: gesture == 1
    )
    drawArm(
        context,
        shoulder: CGPoint(x: center.x + 48, y: center.y + 56),
        hand: rightHand,
        open: gesture == 1 || gesture == 3
    )

    fillRoundedRect(
        context,
        CGRect(x: center.x - 47, y: center.y + 119, width: 36, height: 24),
        radius: 11,
        color: coral
    )
    fillRoundedRect(
        context,
        CGRect(x: center.x + 11, y: center.y + 119, width: 36, height: 24),
        radius: 11,
        color: coral
    )
    fillRoundedRect(
        context,
        CGRect(x: center.x - 65, y: center.y + 31, width: 130, height: 99),
        radius: 38,
        color: navy
    )
    fillRoundedRect(
        context,
        CGRect(x: center.x - 58, y: center.y + 38, width: 116, height: 85),
        radius: 32,
        color: mint
    )

    fillRoundedRect(
        context,
        CGRect(x: center.x - 27, y: center.y + 73, width: 54, height: 34),
        radius: 9,
        color: coral
    )
    strokePath(
        context,
        points: [CGPoint(x: center.x - 15, y: center.y + 84), CGPoint(x: center.x + 15, y: center.y + 84)],
        color: white,
        width: 4
    )
    strokePath(
        context,
        points: [CGPoint(x: center.x - 15, y: center.y + 94), CGPoint(x: center.x + 6, y: center.y + 94)],
        color: white,
        width: 4
    )

    fillEllipse(
        context,
        CGRect(x: center.x - 79, y: center.y - 98, width: 158, height: 158),
        navy
    )
    fillEllipse(
        context,
        CGRect(x: center.x - 72, y: center.y - 91, width: 144, height: 144),
        mint
    )
    fillEllipse(
        context,
        CGRect(x: center.x - 58, y: center.y - 72, width: 116, height: 111),
        mintLight
    )

    let sprout = CGMutablePath()
    sprout.move(to: CGPoint(x: center.x - 5, y: center.y - 91))
    sprout.addCurve(
        to: CGPoint(x: center.x - 31, y: center.y - 126),
        control1: CGPoint(x: center.x - 7, y: center.y - 118),
        control2: CGPoint(x: center.x - 24, y: center.y - 131)
    )
    sprout.addCurve(
        to: CGPoint(x: center.x + 4, y: center.y - 101),
        control1: CGPoint(x: center.x - 8, y: center.y - 129),
        control2: CGPoint(x: center.x + 2, y: center.y - 118)
    )
    context.setFillColor(mint)
    context.setStrokeColor(navy)
    context.setLineWidth(6)
    context.addPath(sprout)
    context.drawPath(using: .fillStroke)
    fillEllipse(
        context,
        CGRect(x: center.x + 1, y: center.y - 120, width: 31, height: 23),
        coral
    )
    context.setStrokeColor(navy)
    context.setLineWidth(5)
    context.strokeEllipse(in: CGRect(x: center.x + 1, y: center.y - 120, width: 31, height: 23))

    drawFace(
        context,
        center: CGPoint(x: center.x, y: center.y - 23),
        talkingColumn: kind == .talking ? talkingColumn : nil,
        expressionTile: kind == .expression ? tile : nil
    )
    fillEllipse(context, CGRect(x: center.x - 49, y: center.y + 2, width: 15, height: 8), coral)
    fillEllipse(context, CGRect(x: center.x + 34, y: center.y + 2, width: 15, height: 8), coral)

    if kind == .expression {
        drawAccessory(context, tile: tile, center: center)
    }
}

private func catStroke(
    _ context: CGContext,
    _ points: [CGPoint],
    color: CGColor = catInk,
    width: CGFloat = 7
) {
    strokePath(context, points: points, color: color, width: width)
}

private func drawCatHeart(
    _ context: CGContext,
    center: CGPoint,
    scale: CGFloat = 0.34
) {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x, y: center.y + 14 * scale))
    path.addCurve(
        to: CGPoint(x: center.x - 18 * scale, y: center.y - 3 * scale),
        control1: CGPoint(x: center.x - 6 * scale, y: center.y + 7 * scale),
        control2: CGPoint(x: center.x - 18 * scale, y: center.y + 6 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y - 16 * scale),
        control1: CGPoint(x: center.x - 18 * scale, y: center.y - 13 * scale),
        control2: CGPoint(x: center.x - 7 * scale, y: center.y - 18 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x + 18 * scale, y: center.y - 3 * scale),
        control1: CGPoint(x: center.x + 7 * scale, y: center.y - 18 * scale),
        control2: CGPoint(x: center.x + 18 * scale, y: center.y - 13 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y + 14 * scale),
        control1: CGPoint(x: center.x + 18 * scale, y: center.y + 6 * scale),
        control2: CGPoint(x: center.x + 6 * scale, y: center.y + 7 * scale)
    )
    context.setFillColor(catPink)
    context.addPath(path)
    context.fillPath()
}

private func drawCatHeadShape(_ context: CGContext, center: CGPoint) {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x - 132, y: center.y + 5))
    path.addCurve(
        to: CGPoint(x: center.x - 104, y: center.y - 62),
        control1: CGPoint(x: center.x - 132, y: center.y - 24),
        control2: CGPoint(x: center.x - 119, y: center.y - 52)
    )
    path.addLine(to: CGPoint(x: center.x - 87, y: center.y - 139))
    path.addQuadCurve(
        to: CGPoint(x: center.x - 48, y: center.y - 108),
        control: CGPoint(x: center.x - 79, y: center.y - 145)
    )
    path.addCurve(
        to: CGPoint(x: center.x + 49, y: center.y - 108),
        control1: CGPoint(x: center.x - 16, y: center.y - 120),
        control2: CGPoint(x: center.x + 16, y: center.y - 120)
    )
    path.addQuadCurve(
        to: CGPoint(x: center.x + 88, y: center.y - 139),
        control: CGPoint(x: center.x + 80, y: center.y - 145)
    )
    path.addLine(to: CGPoint(x: center.x + 105, y: center.y - 61))
    path.addCurve(
        to: CGPoint(x: center.x + 132, y: center.y + 9),
        control1: CGPoint(x: center.x + 120, y: center.y - 48),
        control2: CGPoint(x: center.x + 132, y: center.y - 20)
    )
    path.addCurve(
        to: CGPoint(x: center.x + 97, y: center.y + 79),
        control1: CGPoint(x: center.x + 132, y: center.y + 45),
        control2: CGPoint(x: center.x + 119, y: center.y + 67)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y + 111),
        control1: CGPoint(x: center.x + 66, y: center.y + 104),
        control2: CGPoint(x: center.x + 33, y: center.y + 111)
    )
    path.addCurve(
        to: CGPoint(x: center.x - 98, y: center.y + 78),
        control1: CGPoint(x: center.x - 34, y: center.y + 111),
        control2: CGPoint(x: center.x - 68, y: center.y + 104)
    )
    path.addCurve(
        to: CGPoint(x: center.x - 132, y: center.y + 5),
        control1: CGPoint(x: center.x - 121, y: center.y + 64),
        control2: CGPoint(x: center.x - 133, y: center.y + 37)
    )
    path.closeSubpath()
    context.setFillColor(white)
    context.setStrokeColor(catOutline)
    context.setLineWidth(8)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.addPath(path)
    context.drawPath(using: .fillStroke)

    let leftEar = CGMutablePath()
    leftEar.move(to: CGPoint(x: center.x - 82, y: center.y - 112))
    leftEar.addLine(to: CGPoint(x: center.x - 73, y: center.y - 86))
    leftEar.addLine(to: CGPoint(x: center.x - 58, y: center.y - 101))
    leftEar.closeSubpath()
    context.setFillColor(catPink)
    context.addPath(leftEar)
    context.fillPath()

    let rightEar = CGMutablePath()
    rightEar.move(to: CGPoint(x: center.x + 83, y: center.y - 112))
    rightEar.addLine(to: CGPoint(x: center.x + 73, y: center.y - 86))
    rightEar.addLine(to: CGPoint(x: center.x + 58, y: center.y - 101))
    rightEar.closeSubpath()
    context.setFillColor(catPink)
    context.addPath(rightEar)
    context.fillPath()

    for yOffset in [-11.0, 8.0, 27.0] {
        catStroke(
            context,
            [
                CGPoint(x: center.x - 103, y: center.y + yOffset),
                CGPoint(x: center.x - 151, y: center.y + yOffset - 8)
            ],
            color: catOutline,
            width: 6
        )
        catStroke(
            context,
            [
                CGPoint(x: center.x + 103, y: center.y + yOffset),
                CGPoint(x: center.x + 151, y: center.y + yOffset - 8)
            ],
            color: catOutline,
            width: 6
        )
    }
}

private func drawCatOpenEye(
    _ context: CGContext,
    center: CGPoint,
    gazeOffset: CGFloat,
    scaleY: CGFloat = 1
) {
    context.setFillColor(catInk)
    context.fillEllipse(
        in: CGRect(
            x: center.x - 8 + gazeOffset,
            y: center.y - 12 * scaleY,
            width: 16,
            height: 24 * scaleY
        )
    )
    fillEllipse(
        context,
        CGRect(x: center.x - 3 + gazeOffset, y: center.y - 8, width: 5, height: 6),
        white
    )
}

private func drawCatClosedEye(_ context: CGContext, center: CGPoint, happy: Bool) {
    let bend: CGFloat = happy ? -8 : 7
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x - 13, y: center.y))
    path.addQuadCurve(
        to: CGPoint(x: center.x + 13, y: center.y),
        control: CGPoint(x: center.x, y: center.y + bend)
    )
    context.setStrokeColor(catInk)
    context.setLineWidth(7)
    context.setLineCap(.round)
    context.addPath(path)
    context.strokePath()
}

private func drawCatMouth(
    _ context: CGContext,
    center: CGPoint,
    talkingColumn: Int?,
    expressionTile: Int?
) {
    if let talkingColumn {
        switch talkingColumn {
        case 0:
            catStroke(
                context,
                [
                    CGPoint(x: center.x - 16, y: center.y - 2),
                    CGPoint(x: center.x - 5, y: center.y + 9),
                    CGPoint(x: center.x, y: center.y - 4),
                    CGPoint(x: center.x + 6, y: center.y + 9),
                    CGPoint(x: center.x + 16, y: center.y - 2)
                ],
                width: 6
            )
        case 1:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: center.x - 15, y: center.y))
            path.addQuadCurve(
                to: CGPoint(x: center.x + 15, y: center.y),
                control: CGPoint(x: center.x, y: center.y + 15)
            )
            context.setStrokeColor(catInk)
            context.setLineWidth(6)
            context.setLineCap(.round)
            context.addPath(path)
            context.strokePath()
        case 2:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: center.x - 13, y: center.y - 4))
            path.addLine(to: CGPoint(x: center.x, y: center.y + 16))
            path.addLine(to: CGPoint(x: center.x + 13, y: center.y - 4))
            path.closeSubpath()
            context.setFillColor(catInk)
            context.addPath(path)
            context.fillPath()
        case 3:
            fillRoundedRect(
                context,
                CGRect(x: center.x - 15, y: center.y - 7, width: 30, height: 27),
                radius: 5,
                color: catInk
            )
        default:
            context.setStrokeColor(catInk)
            context.setLineWidth(6)
            context.strokeEllipse(
                in: CGRect(x: center.x - 11, y: center.y - 10, width: 22, height: 31)
            )
        }
        return
    }

    let tile = expressionTile ?? 1
    if [8, 12, 17, 24, 25].contains(tile) {
        context.setStrokeColor(catInk)
        context.setLineWidth(6)
        context.strokeEllipse(
            in: CGRect(x: center.x - 8, y: center.y - 7, width: 16, height: 22)
        )
    } else if [9, 10, 14, 15, 16, 18, 19].contains(tile) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x - 15, y: center.y + 11))
        path.addQuadCurve(
            to: CGPoint(x: center.x + 15, y: center.y + 11),
            control: CGPoint(x: center.x, y: center.y - 5)
        )
        context.setStrokeColor(catInk)
        context.setLineWidth(6)
        context.setLineCap(.round)
        context.addPath(path)
        context.strokePath()
    } else if [3, 5, 20, 23].contains(tile) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x - 17, y: center.y - 5))
        path.addQuadCurve(
            to: CGPoint(x: center.x + 17, y: center.y - 5),
            control: CGPoint(x: center.x, y: center.y + 26)
        )
        path.closeSubpath()
        context.setFillColor(catInk)
        context.addPath(path)
        context.fillPath()
        fillEllipse(
            context,
            CGRect(x: center.x - 8, y: center.y + 10, width: 16, height: 7),
            catPink
        )
    } else {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: center.x - 15, y: center.y))
        path.addQuadCurve(
            to: CGPoint(x: center.x + 15, y: center.y),
            control: CGPoint(x: center.x, y: center.y + 16)
        )
        context.setStrokeColor(catInk)
        context.setLineWidth(6)
        context.setLineCap(.round)
        context.addPath(path)
        context.strokePath()
    }
}

private func drawOwnerCat(
    _ context: CGContext,
    center: CGPoint,
    tile: Int,
    kind: PackKind
) {
    let row = (tile - 1) / gridSide
    let column = (tile - 1) % gridSide
    let angle: CGFloat = kind == .talking
        ? [-0.035, 0.025, -0.018, 0.038, 0][row]
        : 0
    let yOffset: CGFloat = kind == .talking ? [0, 2, -2, 1, 3][row] : 0

    context.saveGState()
    context.translateBy(x: center.x, y: center.y)
    context.rotate(by: angle)
    context.translateBy(x: -center.x, y: -center.y)
    let faceCenter = CGPoint(x: center.x, y: center.y + yOffset)
    drawCatHeadShape(context, center: faceCenter)

    let expressionTile = kind == .expression ? tile : nil
    let leftEyeCenter = CGPoint(x: faceCenter.x - 46, y: faceCenter.y - 27)
    let rightEyeCenter = CGPoint(x: faceCenter.x + 46, y: faceCenter.y - 27)
    let gaze = kind == .talking ? CGFloat(column - 2) * 2.3 : (tile == 25 ? 7 : 0)
    let closedHappyTiles: Set<Int> = [2, 3, 4, 6, 17, 20, 21, 22, 23]
    let closedSadTiles: Set<Int> = [9, 15, 16, 18]

    if let expressionTile, expressionTile == 4 {
        drawCatHeart(context, center: leftEyeCenter, scale: 0.82)
        drawCatHeart(context, center: rightEyeCenter, scale: 0.82)
    } else if let expressionTile, closedHappyTiles.contains(expressionTile) {
        drawCatClosedEye(context, center: leftEyeCenter, happy: true)
        drawCatClosedEye(context, center: rightEyeCenter, happy: true)
    } else if let expressionTile, closedSadTiles.contains(expressionTile) {
        drawCatClosedEye(context, center: leftEyeCenter, happy: false)
        drawCatClosedEye(context, center: rightEyeCenter, happy: false)
    } else if kind == .talking, row == 1 {
        drawCatClosedEye(context, center: leftEyeCenter, happy: true)
        drawCatClosedEye(context, center: rightEyeCenter, happy: true)
    } else {
        drawCatOpenEye(context, center: leftEyeCenter, gazeOffset: gaze)
        drawCatOpenEye(context, center: rightEyeCenter, gazeOffset: gaze)
    }

    if let expressionTile {
        if [10, 19].contains(expressionTile) {
            catStroke(
                context,
                [
                    CGPoint(x: faceCenter.x - 68, y: faceCenter.y - 56),
                    CGPoint(x: faceCenter.x - 28, y: faceCenter.y - 45)
                ],
                width: 7
            )
            catStroke(
                context,
                [
                    CGPoint(x: faceCenter.x + 28, y: faceCenter.y - 45),
                    CGPoint(x: faceCenter.x + 68, y: faceCenter.y - 56)
                ],
                width: 7
            )
        } else if [9, 14, 15, 16].contains(expressionTile) {
            catStroke(
                context,
                [
                    CGPoint(x: faceCenter.x - 69, y: faceCenter.y - 45),
                    CGPoint(x: faceCenter.x - 31, y: faceCenter.y - 56)
                ],
                width: 6
            )
            catStroke(
                context,
                [
                    CGPoint(x: faceCenter.x + 31, y: faceCenter.y - 56),
                    CGPoint(x: faceCenter.x + 69, y: faceCenter.y - 45)
                ],
                width: 6
            )
        }
    }

    drawCatMouth(
        context,
        center: CGPoint(x: faceCenter.x, y: faceCenter.y + 29),
        talkingColumn: kind == .talking ? column : nil,
        expressionTile: expressionTile
    )

    if let expressionTile {
        if [2, 4, 13, 20, 21, 22, 23].contains(expressionTile) {
            fillEllipse(
                context,
                CGRect(x: faceCenter.x - 82, y: faceCenter.y + 25, width: 25, height: 10),
                catPink
            )
            fillEllipse(
                context,
                CGRect(x: faceCenter.x + 57, y: faceCenter.y + 25, width: 25, height: 10),
                catPink
            )
        }
        if expressionTile == 15 {
            fillRoundedRect(
                context,
                CGRect(x: faceCenter.x - 56, y: faceCenter.y - 5, width: 11, height: 43),
                radius: 5,
                color: catTear
            )
            fillRoundedRect(
                context,
                CGRect(x: faceCenter.x + 45, y: faceCenter.y - 5, width: 11, height: 43),
                radius: 5,
                color: catTear
            )
        } else if expressionTile == 14 {
            fillEllipse(
                context,
                CGRect(x: faceCenter.x + 54, y: faceCenter.y - 5, width: 10, height: 19),
                catTear
            )
        } else if expressionTile == 21 {
            drawCatHeart(
                context,
                center: CGPoint(x: faceCenter.x + 69, y: faceCenter.y + 30),
                scale: 0.65
            )
        }
    }
    context.restoreGState()
}

private func makeSheet(kind: PackKind, character: PackCharacter = .tapti) throws -> Data {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let context = CGContext(
        data: nil,
        width: sheetSide,
        height: sheetSide,
        bitsPerComponent: 8,
        bytesPerRow: sheetSide * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            | CGBitmapInfo.byteOrder32Big.rawValue
    ) else {
        throw NSError(domain: "TaptiPack", code: 1)
    }
    context.setShouldAntialias(true)
    context.setAllowsAntialiasing(true)
    context.clear(CGRect(x: 0, y: 0, width: sheetSide, height: sheetSide))
    context.translateBy(x: 0, y: CGFloat(sheetSide))
    context.scaleBy(x: 1, y: -1)

    for tile in 1...(gridSide * gridSide) {
        let zeroBased = tile - 1
        let column = zeroBased % gridSide
        let row = zeroBased / gridSide
        let center = CGPoint(
            x: CGFloat(column * cellSide + cellSide / 2),
            y: CGFloat(row * cellSide + cellSide / 2)
        )
        switch character {
        case .tapti:
            drawMascot(context, center: center, tile: tile, kind: kind)
        case .ownerCat:
            drawOwnerCat(context, center: center, tile: tile, kind: kind)
        }
    }

    guard let image = context.makeImage() else {
        throw NSError(domain: "TaptiPack", code: 2)
    }
    let representation = NSBitmapImageRep(cgImage: image)
    guard let data = representation.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "TaptiPack", code: 3)
    }
    return data
}

private func validateSheet(_ data: Data) throws {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          image.width == sheetSide,
          image.height == sheetSide else {
        throw NSError(domain: "TaptiPack", code: 4)
    }
    let bytesPerRow = sheetSide * 4
    var pixels = [UInt8](repeating: 0, count: bytesPerRow * sheetSide)
    let rendered = pixels.withUnsafeMutableBytes { buffer -> Bool in
        guard let baseAddress = buffer.baseAddress,
              let context = CGContext(
                  data: baseAddress,
                  width: sheetSide,
                  height: sheetSide,
                  bitsPerComponent: 8,
                  bytesPerRow: bytesPerRow,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                      | CGBitmapInfo.byteOrder32Big.rawValue
              ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: sheetSide, height: sheetSide))
        return true
    }
    guard rendered else { throw NSError(domain: "TaptiPack", code: 5) }

    let safeRadiusSquared = 174.0 * 174.0
    for tile in 0..<(gridSide * gridSide) {
        let column = tile % gridSide
        let row = tile / gridSide
        var visiblePixelCount = 0
        for y in 0..<cellSide {
            for x in 0..<cellSide {
                let alphaIndex = ((row * cellSide + y) * bytesPerRow)
                    + ((column * cellSide + x) * 4)
                    + 3
                guard pixels[alphaIndex] > 4 else { continue }
                visiblePixelCount += 1
                let dx = Double(x) + 0.5 - 180
                let dy = Double(y) + 0.5 - 180
                guard (dx * dx) + (dy * dy) <= safeRadiusSquared else {
                    throw NSError(domain: "TaptiPack", code: 100 + tile)
                }
            }
        }
        guard visiblePixelCount > 0 else {
            throw NSError(domain: "TaptiPack", code: 200 + tile)
        }
    }
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: generate_tapti_avatar_pack.swift OUTPUT_DIRECTORY\n".utf8))
    exit(64)
}

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
let talkingData = try makeSheet(kind: .talking)
let expressionData = try makeSheet(kind: .expression)
let ownerCatTalkingData = try makeSheet(kind: .talking, character: .ownerCat)
let ownerCatExpressionData = try makeSheet(kind: .expression, character: .ownerCat)
try validateSheet(talkingData)
try validateSheet(expressionData)
try validateSheet(ownerCatTalkingData)
try validateSheet(ownerCatExpressionData)
try talkingData.write(
    to: outputDirectory.appendingPathComponent("taption_avatar_tapti_v1_talking.png"),
    options: .atomic
)
try expressionData.write(
    to: outputDirectory.appendingPathComponent("taption_avatar_tapti_v1_expression.png"),
    options: .atomic
)
try ownerCatTalkingData.write(
    to: outputDirectory.appendingPathComponent("taption_avatar_owner_cat_v1_talking.png"),
    options: .atomic
)
try ownerCatExpressionData.write(
    to: outputDirectory.appendingPathComponent("taption_avatar_owner_cat_v1_expression.png"),
    options: .atomic
)
