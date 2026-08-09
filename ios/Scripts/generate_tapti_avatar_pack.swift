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
    case ownerCatOrange
    case ownerCatBrown

    // The owner-cat sheets are approved normalized masters, not procedural
    // outputs. Keeping this list explicit prevents this tool from overwriting
    // those bundled assets with the legacy drawing helpers below.
    static let procedurallyGenerated: [PackCharacter] = [.tapti]

    var filenameStem: String {
        switch self {
        case .tapti:
            return "taption_avatar_tapti_v1"
        case .ownerCat:
            return "taption_avatar_owner_cat_v1"
        case .ownerCatOrange:
            return "taption_avatar_owner_cat_orange_v1"
        case .ownerCatBrown:
            return "taption_avatar_owner_cat_brown_v1"
        }
    }
}

private enum CatEffectVariant {
    case hwaRang
    case chunHyang
    case yunBok
}

private struct CatStyle {
    let fringeColor: CGColor?
    let accentColor: CGColor
    let hasFang: Bool
    let faceWidthScale: CGFloat
    let feminine: Bool
    let effectVariant: CatEffectVariant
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
private let catOrange = CGColor(red: 1, green: 0.36, blue: 0.035, alpha: 1)
private let catBrown = CGColor(red: 0.34, green: 0.14, blue: 0.075, alpha: 1)
private let effectYellow = CGColor(red: 1, green: 0.76, blue: 0.02, alpha: 1)
private let effectBlue = CGColor(red: 0.15, green: 0.63, blue: 0.96, alpha: 1)
private let effectOrange = CGColor(red: 1, green: 0.40, blue: 0.04, alpha: 1)
private let effectRed = CGColor(red: 0.94, green: 0.14, blue: 0.18, alpha: 1)
private let effectPurple = CGColor(red: 0.55, green: 0.34, blue: 0.88, alpha: 1)
private let feminineBlush = CGColor(red: 1, green: 0.49, blue: 0.62, alpha: 0.58)

private extension PackCharacter {
    var catStyle: CatStyle? {
        switch self {
        case .tapti:
            return nil
        case .ownerCat:
            return CatStyle(
                fringeColor: nil,
                accentColor: catPink,
                hasFang: false,
                faceWidthScale: 1,
                feminine: false,
                effectVariant: .hwaRang
            )
        case .ownerCatOrange:
            return CatStyle(
                fringeColor: catOrange,
                accentColor: catOrange,
                hasFang: false,
                faceWidthScale: 0.92,
                feminine: true,
                effectVariant: .chunHyang
            )
        case .ownerCatBrown:
            return CatStyle(
                fringeColor: catBrown,
                accentColor: catBrown,
                hasFang: true,
                faceWidthScale: 0.98,
                feminine: true,
                effectVariant: .yunBok
            )
        }
    }
}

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
    path.move(to: CGPoint(x: center.x, y: center.y + 18 * scale))
    path.addCurve(
        to: CGPoint(x: center.x - 27 * scale, y: center.y - 5 * scale),
        control1: CGPoint(x: center.x - 11 * scale, y: center.y + 8 * scale),
        control2: CGPoint(x: center.x - 29 * scale, y: center.y + 11 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y - 14 * scale),
        control1: CGPoint(x: center.x - 28 * scale, y: center.y - 24 * scale),
        control2: CGPoint(x: center.x - 8 * scale, y: center.y - 25 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x + 27 * scale, y: center.y - 5 * scale),
        control1: CGPoint(x: center.x + 8 * scale, y: center.y - 25 * scale),
        control2: CGPoint(x: center.x + 28 * scale, y: center.y - 24 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y + 18 * scale),
        control1: CGPoint(x: center.x + 29 * scale, y: center.y + 11 * scale),
        control2: CGPoint(x: center.x + 11 * scale, y: center.y + 8 * scale)
    )
    context.setFillColor(coral)
    context.addPath(path)
    context.fillPath()
}

private func drawStar(
    _ context: CGContext,
    center: CGPoint,
    radius: CGFloat,
    color: CGColor = effectYellow
) {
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
    context.setFillColor(color)
    context.addPath(path)
    context.fillPath()
}

private func drawDrop(
    _ context: CGContext,
    center: CGPoint,
    scale: CGFloat = 1,
    color: CGColor = effectBlue
) {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x, y: center.y - 13 * scale))
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y + 13 * scale),
        control1: CGPoint(x: center.x - 15 * scale, y: center.y + 2 * scale),
        control2: CGPoint(x: center.x - 9 * scale, y: center.y + 13 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y - 13 * scale),
        control1: CGPoint(x: center.x + 9 * scale, y: center.y + 13 * scale),
        control2: CGPoint(x: center.x + 15 * scale, y: center.y + 2 * scale)
    )
    context.setFillColor(color)
    context.addPath(path)
    context.fillPath()
}

private func drawImpact(
    _ context: CGContext,
    center: CGPoint,
    color: CGColor
) {
    for angle in stride(from: 0.0, to: Double.pi * 2, by: Double.pi / 2) {
        let inner = CGPoint(
            x: center.x + cos(angle) * 8,
            y: center.y + sin(angle) * 8
        )
        let outer = CGPoint(
            x: center.x + cos(angle) * 19,
            y: center.y + sin(angle) * 19
        )
        strokePath(context, points: [inner, outer], color: color, width: 6)
    }
}

private func drawIrritation(
    _ context: CGContext,
    center: CGPoint,
    color: CGColor = effectRed
) {
    strokePath(
        context,
        points: [
            CGPoint(x: center.x - 12, y: center.y),
            CGPoint(x: center.x - 4, y: center.y - 8),
            CGPoint(x: center.x, y: center.y),
            CGPoint(x: center.x + 8, y: center.y - 8)
        ],
        color: color,
        width: 5
    )
    strokePath(
        context,
        points: [
            CGPoint(x: center.x - 12, y: center.y + 8),
            CGPoint(x: center.x - 4, y: center.y),
            CGPoint(x: center.x, y: center.y + 8),
            CGPoint(x: center.x + 8, y: center.y)
        ],
        color: color,
        width: 5
    )
}

private func drawExclamationMark(
    _ context: CGContext,
    center: CGPoint,
    color: CGColor = effectOrange
) {
    strokePath(
        context,
        points: [
            CGPoint(x: center.x, y: center.y - 12),
            CGPoint(x: center.x, y: center.y + 5)
        ],
        color: color,
        width: 6
    )
    fillEllipse(
        context,
        CGRect(x: center.x - 3, y: center.y + 11, width: 6, height: 6),
        color
    )
}

private func drawQuestionMark(
    _ context: CGContext,
    center: CGPoint,
    color: CGColor = effectPurple
) {
    let hook = CGMutablePath()
    hook.move(to: CGPoint(x: center.x - 9, y: center.y - 7))
    hook.addCurve(
        to: CGPoint(x: center.x + 1, y: center.y + 6),
        control1: CGPoint(x: center.x - 7, y: center.y - 17),
        control2: CGPoint(x: center.x + 11, y: center.y - 13)
    )
    hook.addLine(to: CGPoint(x: center.x, y: center.y + 10))
    context.setStrokeColor(color)
    context.setLineWidth(6)
    context.setLineCap(.round)
    context.addPath(hook)
    context.strokePath()
    fillEllipse(
        context,
        CGRect(x: center.x - 3, y: center.y + 16, width: 6, height: 6),
        color
    )
}

private func drawDiamondSparkle(
    _ context: CGContext,
    center: CGPoint,
    radius: CGFloat,
    color: CGColor
) {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x, y: center.y - radius))
    path.addLine(to: CGPoint(x: center.x + radius * 0.48, y: center.y))
    path.addLine(to: CGPoint(x: center.x, y: center.y + radius))
    path.addLine(to: CGPoint(x: center.x - radius * 0.48, y: center.y))
    path.closeSubpath()
    context.setFillColor(color)
    context.addPath(path)
    context.fillPath()
}

private func drawHeatWave(
    _ context: CGContext,
    center: CGPoint,
    height: CGFloat,
    color: CGColor
) {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x, y: center.y + height * 0.5))
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y),
        control1: CGPoint(x: center.x - 9, y: center.y + height * 0.34),
        control2: CGPoint(x: center.x + 9, y: center.y + height * 0.17)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y - height * 0.5),
        control1: CGPoint(x: center.x - 9, y: center.y - height * 0.17),
        control2: CGPoint(x: center.x + 9, y: center.y - height * 0.34)
    )
    context.setStrokeColor(color)
    context.setLineWidth(6)
    context.setLineCap(.round)
    context.addPath(path)
    context.strokePath()
}

private func drawSnowflake(
    _ context: CGContext,
    center: CGPoint,
    radius: CGFloat,
    color: CGColor
) {
    for index in 0..<3 {
        let angle = CGFloat(index) * .pi / 3
        let dx = cos(angle) * radius
        let dy = sin(angle) * radius
        strokePath(
            context,
            points: [
                CGPoint(x: center.x - dx, y: center.y - dy),
                CGPoint(x: center.x + dx, y: center.y + dy)
            ],
            color: color,
            width: 4
        )
    }
    fillEllipse(
        context,
        CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6),
        white
    )
}

private func drawFish(
    _ context: CGContext,
    center: CGPoint,
    scale: CGFloat,
    color: CGColor,
    facesRight: Bool
) {
    let direction: CGFloat = facesRight ? 1 : -1
    let bodyRect = CGRect(
        x: center.x - 18 * scale,
        y: center.y - 10 * scale,
        width: 36 * scale,
        height: 20 * scale
    )
    fillEllipse(context, bodyRect, color)

    let tail = CGMutablePath()
    tail.move(to: CGPoint(x: center.x - direction * 17 * scale, y: center.y))
    tail.addLine(to: CGPoint(x: center.x - direction * 30 * scale, y: center.y - 12 * scale))
    tail.addLine(to: CGPoint(x: center.x - direction * 30 * scale, y: center.y + 12 * scale))
    tail.closeSubpath()
    context.setFillColor(color)
    context.addPath(tail)
    context.fillPath()

    fillEllipse(
        context,
        CGRect(
            x: center.x + direction * 8 * scale - 2.5 * scale,
            y: center.y - 4 * scale,
            width: 5 * scale,
            height: 5 * scale
        ),
        white
    )
}

private func drawMusicNote(
    _ context: CGContext,
    center: CGPoint,
    color: CGColor
) {
    strokePath(
        context,
        points: [
            CGPoint(x: center.x + 5, y: center.y + 8),
            CGPoint(x: center.x + 5, y: center.y - 17),
            CGPoint(x: center.x + 18, y: center.y - 12)
        ],
        color: color,
        width: 5
    )
    fillEllipse(
        context,
        CGRect(x: center.x - 6, y: center.y + 3, width: 14, height: 10),
        color
    )
}

private func drawFace(
    _ context: CGContext,
    center: CGPoint,
    talkingColumn: Int?,
    talkingRow: Int?,
    expressionTile: Int?
) {
    let tile = expressionTile ?? 1
    let gazeOffset: CGFloat
    if let talkingRow {
        // Talking rows own eye/gaze state. Columns must affect only the mouth.
        let rowGaze: [CGFloat] = [0, 0.55, -0.55, 0, 0]
        gazeOffset = rowGaze[talkingRow]
    } else if tile == 8 {
        gazeOffset = -1.2
    } else if tile == 10 {
        gazeOffset = 1.2
    } else {
        gazeOffset = 0
    }
    let closedEyes = [2, 3, 17, 20, 22].contains(tile)
    let closesViewerLeftEye = (expressionTile != nil && tile == 6)
        || talkingRow == 4
    let closesViewerRightEye = (expressionTile != nil && tile == 7)
        || talkingRow == 3
    let angry = [10, 19].contains(tile)
    let sad = [9, 14, 15, 16].contains(tile)
    let talkingEyeHeight: CGFloat = 25

    func drawClosedEye(xOffset: CGFloat) {
        strokePath(
            context,
            points: [
                CGPoint(x: center.x + xOffset - 10, y: center.y - 2),
                CGPoint(x: center.x + xOffset, y: center.y + 5),
                CGPoint(x: center.x + xOffset + 10, y: center.y - 2)
            ],
            width: 6
        )
    }

    if closedEyes || closesViewerLeftEye {
        drawClosedEye(xOffset: -24)
    } else {
        fillEllipse(
            context,
            CGRect(
                x: center.x - 33 + gazeOffset,
                y: center.y - talkingEyeHeight / 2,
                width: 15,
                height: talkingEyeHeight
            ),
            navy
        )
    }
    if closedEyes || closesViewerRightEye {
        drawClosedEye(xOffset: 24)
    } else {
        fillEllipse(
            context,
            CGRect(
                x: center.x + 18 + gazeOffset,
                y: center.y - talkingEyeHeight / 2,
                width: 15,
                height: talkingEyeHeight
            ),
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
    } else if talkingRow != nil {
        let y = center.y - 26
        catStroke(
            context,
            [
                CGPoint(x: center.x - 38, y: y),
                CGPoint(x: center.x - 14, y: y)
            ],
            color: navy,
            width: 4
        )
        catStroke(
            context,
            [
                CGPoint(x: center.x + 14, y: y),
                CGPoint(x: center.x + 38, y: y)
            ],
            color: navy,
            width: 4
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
        case 0:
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
        case 3:
            fillEllipse(context, CGRect(x: mouthCenter.x - 15, y: mouthCenter.y - 9, width: 30, height: 29), navy)
            fillEllipse(context, CGRect(x: mouthCenter.x - 8, y: mouthCenter.y + 7, width: 16, height: 7), coral)
        default:
            fillEllipse(context, CGRect(x: mouthCenter.x - 10, y: mouthCenter.y - 7, width: 20, height: 20), navy)
        }
        return
    }

    switch tile {
    case 3, 8, 20, 23:
        fillEllipse(context, CGRect(x: mouthCenter.x - 15, y: mouthCenter.y - 9, width: 30, height: 30), navy)
        fillEllipse(context, CGRect(x: mouthCenter.x - 8, y: mouthCenter.y + 7, width: 16, height: 7), coral)
    case 7, 11, 12, 13, 17, 18, 24:
        fillEllipse(context, CGRect(x: mouthCenter.x - 7, y: mouthCenter.y - 4, width: 14, height: 14), navy)
    case 25:
        strokePath(
            context,
            points: [
                CGPoint(x: mouthCenter.x - 15, y: mouthCenter.y + 2),
                CGPoint(x: mouthCenter.x - 8, y: mouthCenter.y - 4),
                CGPoint(x: mouthCenter.x, y: mouthCenter.y + 2),
                CGPoint(x: mouthCenter.x + 8, y: mouthCenter.y - 4),
                CGPoint(x: mouthCenter.x + 15, y: mouthCenter.y + 2)
            ],
            width: 5
        )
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
    case 2:
        drawStar(
            context,
            center: CGPoint(x: center.x + 44, y: center.y - 56),
            radius: 9
        )
    case 3:
        drawStar(
            context,
            center: CGPoint(x: center.x - 45, y: center.y - 52),
            radius: 7
        )
        drawStar(
            context,
            center: CGPoint(x: center.x + 44, y: center.y - 56),
            radius: 9
        )
    case 4, 21:
        drawHeart(
            context,
            center: CGPoint(x: center.x + 43, y: center.y - 57),
            scale: 0.34
        )
    case 5, 12, 18:
        drawImpact(
            context,
            center: CGPoint(x: center.x + 43, y: center.y - 50),
            color: effectOrange
        )
    case 8, 13:
        drawExclamationMark(
            context,
            center: CGPoint(x: center.x + 45, y: center.y - 51)
        )
    case 9, 14, 16:
        drawDrop(
            context,
            center: CGPoint(x: center.x + 47, y: center.y - 32),
            scale: 0.62
        )
    case 10, 19:
        drawIrritation(
            context,
            center: CGPoint(x: center.x + 45, y: center.y - 52)
        )
    case 11:
        drawQuestionMark(
            context,
            center: CGPoint(x: center.x + 44, y: center.y - 52)
        )
    case 15:
        drawDrop(
            context,
            center: CGPoint(x: center.x - 41, y: center.y + 1),
            scale: 0.7
        )
        drawDrop(
            context,
            center: CGPoint(x: center.x + 41, y: center.y + 1),
            scale: 0.7
        )
    case 17:
        fillEllipse(
            context,
            CGRect(x: center.x + 28, y: center.y - 55, width: 8, height: 8),
            effectPurple
        )
        fillEllipse(
            context,
            CGRect(x: center.x + 39, y: center.y - 66, width: 11, height: 11),
            effectPurple
        )
        fillEllipse(
            context,
            CGRect(x: center.x + 53, y: center.y - 80, width: 14, height: 14),
            effectPurple
        )
    case 20:
        drawStar(
            context,
            center: CGPoint(x: center.x - 46, y: center.y - 48),
            radius: 8
        )
        drawStar(
            context,
            center: CGPoint(x: center.x + 46, y: center.y - 52),
            radius: 10
        )
    case 22:
        drawMusicNote(
            context,
            center: CGPoint(x: center.x + 42, y: center.y - 48),
            color: effectPurple
        )
    case 23:
        drawFish(
            context,
            center: CGPoint(x: center.x + 43, y: center.y - 48),
            scale: 0.6,
            color: effectOrange,
            facesRight: true
        )
    case 24:
        drawHeatWave(
            context,
            center: CGPoint(x: center.x + 38, y: center.y - 48),
            height: 30,
            color: effectRed
        )
        drawHeatWave(
            context,
            center: CGPoint(x: center.x + 53, y: center.y - 52),
            height: 27,
            color: effectOrange
        )
        drawDrop(
            context,
            center: CGPoint(x: center.x + 47, y: center.y - 12),
            scale: 0.55
        )
    case 25:
        drawSnowflake(
            context,
            center: CGPoint(x: center.x + 44, y: center.y - 51),
            radius: 15,
            color: effectBlue
        )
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
    let gesture = kind == .talking ? 0 : ((tile - 1) % gridSide)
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
        talkingRow: kind == .talking ? talkingRow : nil,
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
    scale: CGFloat = 0.34,
    color: CGColor
) {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x, y: center.y + 16 * scale))
    path.addCurve(
        to: CGPoint(x: center.x - 20 * scale, y: center.y - 4 * scale),
        control1: CGPoint(x: center.x - 8 * scale, y: center.y + 8 * scale),
        control2: CGPoint(x: center.x - 22 * scale, y: center.y + 7 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y - 11 * scale),
        control1: CGPoint(x: center.x - 21 * scale, y: center.y - 17 * scale),
        control2: CGPoint(x: center.x - 6 * scale, y: center.y - 18 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x + 20 * scale, y: center.y - 4 * scale),
        control1: CGPoint(x: center.x + 6 * scale, y: center.y - 18 * scale),
        control2: CGPoint(x: center.x + 21 * scale, y: center.y - 17 * scale)
    )
    path.addCurve(
        to: CGPoint(x: center.x, y: center.y + 16 * scale),
        control1: CGPoint(x: center.x + 22 * scale, y: center.y + 7 * scale),
        control2: CGPoint(x: center.x + 8 * scale, y: center.y + 8 * scale)
    )
    context.setFillColor(color)
    context.addPath(path)
    context.fillPath()
}

private func drawCatHeadShape(
    _ context: CGContext,
    center: CGPoint,
    style: CatStyle,
    motionPhase: Int
) {
    let earMotion = CGFloat(motionPhase) * 2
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

    if let fringeColor = style.fringeColor {
        let fringe = CGMutablePath()
        fringe.move(to: CGPoint(x: center.x - 84, y: center.y - 128 - earMotion))
        fringe.addLine(to: CGPoint(x: center.x - 74, y: center.y - 91))
        fringe.addLine(to: CGPoint(x: center.x - 56, y: center.y - 73))
        fringe.addLine(to: CGPoint(x: center.x - 43, y: center.y - 92))
        fringe.addLine(to: CGPoint(x: center.x - 24, y: center.y - 72))
        fringe.addLine(to: CGPoint(x: center.x - 8, y: center.y - 92))
        fringe.addLine(to: CGPoint(x: center.x + 10, y: center.y - 72))
        fringe.addLine(to: CGPoint(x: center.x + 27, y: center.y - 92))
        fringe.addLine(to: CGPoint(x: center.x + 45, y: center.y - 73))
        fringe.addLine(to: CGPoint(x: center.x + 59, y: center.y - 93))
        fringe.addLine(to: CGPoint(x: center.x + 75, y: center.y - 91))
        fringe.addLine(to: CGPoint(x: center.x + 85, y: center.y - 128 + earMotion))
        fringe.addLine(to: CGPoint(x: center.x + 48, y: center.y - 108))
        fringe.addCurve(
            to: CGPoint(x: center.x - 48, y: center.y - 108),
            control1: CGPoint(x: center.x + 16, y: center.y - 120),
            control2: CGPoint(x: center.x - 16, y: center.y - 120)
        )
        fringe.closeSubpath()
        context.setFillColor(fringeColor)
        context.addPath(fringe)
        context.fillPath()
    }

    let leftEar = CGMutablePath()
    leftEar.move(to: CGPoint(x: center.x - 82, y: center.y - 112 - earMotion))
    leftEar.addLine(to: CGPoint(x: center.x - 73, y: center.y - 86))
    leftEar.addLine(to: CGPoint(x: center.x - 58, y: center.y - 101 - earMotion * 0.5))
    leftEar.closeSubpath()
    context.setFillColor(style.accentColor)
    context.addPath(leftEar)
    context.fillPath()

    let rightEar = CGMutablePath()
    rightEar.move(to: CGPoint(x: center.x + 83, y: center.y - 112 + earMotion))
    rightEar.addLine(to: CGPoint(x: center.x + 73, y: center.y - 86))
    rightEar.addLine(to: CGPoint(x: center.x + 58, y: center.y - 101 + earMotion * 0.5))
    rightEar.closeSubpath()
    context.setFillColor(style.accentColor)
    context.addPath(rightEar)
    context.fillPath()

    let whiskerMotion = CGFloat(motionPhase) * 2
    for yOffset in [-11.0, 8.0, 27.0] {
        let leftWhisker = CGMutablePath()
        leftWhisker.move(to: CGPoint(x: center.x - 103, y: center.y + yOffset))
        leftWhisker.addQuadCurve(
            to: CGPoint(
                x: center.x - 151,
                y: center.y + yOffset - 8 - whiskerMotion
            ),
            control: CGPoint(
                x: center.x - 130,
                y: center.y + yOffset + 2 - whiskerMotion * 0.4
            )
        )
        context.setStrokeColor(catOutline)
        context.setLineWidth(6)
        context.setLineCap(.round)
        context.addPath(leftWhisker)
        context.strokePath()

        let rightWhisker = CGMutablePath()
        rightWhisker.move(to: CGPoint(x: center.x + 103, y: center.y + yOffset))
        rightWhisker.addQuadCurve(
            to: CGPoint(
                x: center.x + 151,
                y: center.y + yOffset - 8 + whiskerMotion
            ),
            control: CGPoint(
                x: center.x + 130,
                y: center.y + yOffset + 2 + whiskerMotion * 0.4
            )
        )
        context.addPath(rightWhisker)
        context.strokePath()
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
    expressionTile: Int?,
    style: CatStyle
) {
    func drawFang() {
        let fang = CGMutablePath()
        fang.move(to: CGPoint(x: center.x + 1, y: center.y - 2))
        fang.addLine(to: CGPoint(x: center.x + 12, y: center.y - 2))
        fang.addLine(to: CGPoint(x: center.x + 7, y: center.y + 10))
        fang.closeSubpath()
        context.setFillColor(white)
        context.setStrokeColor(catInk)
        context.setLineWidth(3)
        context.addPath(fang)
        context.drawPath(using: .fillStroke)
    }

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
            fillEllipse(
                context,
                CGRect(x: center.x - 7, y: center.y - 5, width: 14, height: 17),
                catInk
            )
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
            fillEllipse(
                context,
                CGRect(x: center.x - 15, y: center.y - 7, width: 30, height: 27),
                catInk
            )
            fillEllipse(
                context,
                CGRect(x: center.x - 8, y: center.y + 8, width: 16, height: 7),
                style.accentColor
            )
        default:
            fillEllipse(
                context,
                CGRect(x: center.x - 7, y: center.y - 5, width: 14, height: 17),
                catInk
            )
        }
        if style.hasFang {
            drawFang()
        }
        return
    }

    let tile = expressionTile ?? 1
    if tile == 24 {
        fillEllipse(
            context,
            CGRect(x: center.x - 15, y: center.y - 7, width: 30, height: 27),
            catInk
        )
        fillEllipse(
            context,
            CGRect(x: center.x - 8, y: center.y + 8, width: 16, height: 8),
            style.accentColor
        )
    } else if tile == 25 {
        catStroke(
            context,
            [
                CGPoint(x: center.x - 17, y: center.y + 3),
                CGPoint(x: center.x - 9, y: center.y - 4),
                CGPoint(x: center.x, y: center.y + 3),
                CGPoint(x: center.x + 9, y: center.y - 4),
                CGPoint(x: center.x + 17, y: center.y + 3)
            ],
            width: 5
        )
    } else if [8, 12, 17, 23].contains(tile) {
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
    } else if [3, 5, 20].contains(tile) {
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
            style.accentColor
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
    if style.hasFang, ![9, 10, 14, 15, 16, 18, 19].contains(tile) {
        drawFang()
    }
}

private func drawCatExpressionEffect(
    _ context: CGContext,
    tile: Int,
    center: CGPoint,
    style: CatStyle
) {
    switch tile {
    case 2:
        switch style.effectVariant {
        case .hwaRang:
            drawStar(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 48),
                radius: 10
            )
        case .chunHyang:
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 68, y: center.y - 50),
                radius: 13,
                color: effectYellow
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 82, y: center.y - 35),
                radius: 6,
                color: style.accentColor
            )
        case .yunBok:
            drawStar(
                context,
                center: CGPoint(x: center.x + 70, y: center.y - 46),
                radius: 8,
                color: effectYellow
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 83, y: center.y - 58),
                radius: 6,
                color: style.accentColor
            )
        }
    case 3:
        switch style.effectVariant {
        case .hwaRang:
            drawStar(
                context,
                center: CGPoint(x: center.x - 73, y: center.y - 43),
                radius: 8
            )
            drawStar(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 48),
                radius: 10
            )
        case .chunHyang:
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x - 68, y: center.y - 42),
                radius: 10,
                color: effectYellow
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 68, y: center.y - 50),
                radius: 13,
                color: style.accentColor
            )
        case .yunBok:
            drawStar(
                context,
                center: CGPoint(x: center.x - 70, y: center.y - 48),
                radius: 7,
                color: style.accentColor
            )
            drawStar(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 43),
                radius: 9,
                color: effectYellow
            )
        }
    case 5, 12, 18:
        switch style.effectVariant {
        case .hwaRang:
            drawImpact(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 43),
                color: effectOrange
            )
        case .chunHyang:
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 70, y: center.y - 43),
                radius: 13,
                color: effectOrange
            )
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x + 55, y: center.y - 61),
                    CGPoint(x: center.x + 49, y: center.y - 70)
                ],
                color: effectYellow,
                width: 4
            )
        case .yunBok:
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x + 57, y: center.y - 60),
                    CGPoint(x: center.x + 68, y: center.y - 48),
                    CGPoint(x: center.x + 61, y: center.y - 36),
                    CGPoint(x: center.x + 82, y: center.y - 43)
                ],
                color: effectRed,
                width: 7
            )
        }
    case 8, 13:
        switch style.effectVariant {
        case .hwaRang:
            drawExclamationMark(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 45)
            )
        case .chunHyang:
            drawExclamationMark(
                context,
                center: CGPoint(x: center.x + 67, y: center.y - 47),
                color: style.accentColor
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 82, y: center.y - 59),
                radius: 5,
                color: effectYellow
            )
        case .yunBok:
            drawExclamationMark(
                context,
                center: CGPoint(x: center.x + 75, y: center.y - 43),
                color: effectRed
            )
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x + 58, y: center.y - 60),
                    CGPoint(x: center.x + 64, y: center.y - 53)
                ],
                color: style.accentColor,
                width: 4
            )
        }
    case 9, 14, 16:
        switch style.effectVariant {
        case .hwaRang:
            drawDrop(
                context,
                center: CGPoint(x: center.x + 74, y: center.y - 13),
                scale: 0.72
            )
        case .chunHyang:
            drawDrop(
                context,
                center: CGPoint(x: center.x + 68, y: center.y - 18),
                scale: 0.58
            )
            drawDrop(
                context,
                center: CGPoint(x: center.x + 82, y: center.y - 6),
                scale: 0.34,
                color: effectBlue
            )
        case .yunBok:
            drawDrop(
                context,
                center: CGPoint(x: center.x + 77, y: center.y - 12),
                scale: 0.62,
                color: effectBlue
            )
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x + 62, y: center.y - 25),
                    CGPoint(x: center.x + 58, y: center.y - 15)
                ],
                color: style.accentColor,
                width: 4
            )
        }
    case 10, 19:
        switch style.effectVariant {
        case .hwaRang:
            drawIrritation(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 48)
            )
        case .chunHyang:
            drawIrritation(
                context,
                center: CGPoint(x: center.x + 68, y: center.y - 48),
                color: style.accentColor
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 83, y: center.y - 61),
                radius: 5,
                color: effectRed
            )
        case .yunBok:
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x + 56, y: center.y - 58),
                    CGPoint(x: center.x + 67, y: center.y - 49),
                    CGPoint(x: center.x + 60, y: center.y - 38),
                    CGPoint(x: center.x + 79, y: center.y - 45),
                    CGPoint(x: center.x + 86, y: center.y - 34)
                ],
                color: effectRed,
                width: 6
            )
        }
    case 11:
        switch style.effectVariant {
        case .hwaRang:
            drawQuestionMark(
                context,
                center: CGPoint(x: center.x + 71, y: center.y - 45)
            )
        case .chunHyang:
            drawQuestionMark(
                context,
                center: CGPoint(x: center.x + 67, y: center.y - 47),
                color: style.accentColor
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 82, y: center.y - 60),
                radius: 5,
                color: effectPurple
            )
        case .yunBok:
            drawQuestionMark(
                context,
                center: CGPoint(x: center.x + 75, y: center.y - 44),
                color: style.accentColor
            )
            drawDrop(
                context,
                center: CGPoint(x: center.x + 58, y: center.y - 31),
                scale: 0.3,
                color: effectBlue
            )
        }
    case 15:
        switch style.effectVariant {
        case .hwaRang:
            fillRoundedRect(
                context,
                CGRect(x: center.x - 55, y: center.y - 4, width: 11, height: 45),
                radius: 5,
                color: effectBlue
            )
            fillRoundedRect(
                context,
                CGRect(x: center.x + 44, y: center.y - 4, width: 11, height: 45),
                radius: 5,
                color: effectBlue
            )
        case .chunHyang:
            for yOffset in [4.0, 24.0] {
                drawDrop(
                    context,
                    center: CGPoint(x: center.x - 50, y: center.y + yOffset),
                    scale: 0.58,
                    color: effectBlue
                )
                drawDrop(
                    context,
                    center: CGPoint(x: center.x + 50, y: center.y + yOffset),
                    scale: 0.58,
                    color: effectBlue
                )
            }
        case .yunBok:
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x - 50, y: center.y - 2),
                    CGPoint(x: center.x - 55, y: center.y + 12),
                    CGPoint(x: center.x - 48, y: center.y + 25),
                    CGPoint(x: center.x - 53, y: center.y + 39)
                ],
                color: effectBlue,
                width: 8
            )
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x + 50, y: center.y - 2),
                    CGPoint(x: center.x + 55, y: center.y + 12),
                    CGPoint(x: center.x + 48, y: center.y + 25),
                    CGPoint(x: center.x + 53, y: center.y + 39)
                ],
                color: effectBlue,
                width: 8
            )
        }
    case 17:
        switch style.effectVariant {
        case .hwaRang:
            fillEllipse(
                context,
                CGRect(x: center.x + 46, y: center.y - 49, width: 8, height: 8),
                effectPurple
            )
            fillEllipse(
                context,
                CGRect(x: center.x + 58, y: center.y - 61, width: 11, height: 11),
                effectPurple
            )
            fillEllipse(
                context,
                CGRect(x: center.x + 73, y: center.y - 76, width: 14, height: 14),
                effectPurple
            )
        case .chunHyang:
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x + 53, y: center.y - 35),
                    CGPoint(x: center.x + 71, y: center.y - 35),
                    CGPoint(x: center.x + 54, y: center.y - 53),
                    CGPoint(x: center.x + 73, y: center.y - 53)
                ],
                color: style.accentColor,
                width: 5
            )
        case .yunBok:
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x + 52, y: center.y - 34),
                    CGPoint(x: center.x + 69, y: center.y - 34),
                    CGPoint(x: center.x + 53, y: center.y - 50),
                    CGPoint(x: center.x + 72, y: center.y - 50)
                ],
                color: effectPurple,
                width: 6
            )
            fillEllipse(
                context,
                CGRect(x: center.x + 76, y: center.y - 65, width: 10, height: 10),
                style.accentColor
            )
        }
    case 20:
        switch style.effectVariant {
        case .hwaRang:
            drawStar(
                context,
                center: CGPoint(x: center.x - 73, y: center.y - 43),
                radius: 8
            )
            drawStar(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 48),
                radius: 10
            )
        case .chunHyang:
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x - 68, y: center.y - 45),
                radius: 12,
                color: style.accentColor
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 69, y: center.y - 48),
                radius: 14,
                color: effectYellow
            )
        case .yunBok:
            drawStar(
                context,
                center: CGPoint(x: center.x - 70, y: center.y - 45),
                radius: 8,
                color: effectYellow
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 71, y: center.y - 48),
                radius: 11,
                color: style.accentColor
            )
        }
    case 22:
        switch style.effectVariant {
        case .hwaRang:
            drawMusicNote(
                context,
                center: CGPoint(x: center.x + 67, y: center.y - 42),
                color: style.accentColor
            )
        case .chunHyang:
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 64, y: center.y - 46),
                radius: 11,
                color: effectYellow
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 80, y: center.y - 32),
                radius: 6,
                color: style.accentColor
            )
        case .yunBok:
            drawMusicNote(
                context,
                center: CGPoint(x: center.x + 68, y: center.y - 43),
                color: style.accentColor
            )
            drawStar(
                context,
                center: CGPoint(x: center.x + 83, y: center.y - 59),
                radius: 5,
                color: effectYellow
            )
        }
    case 23:
        switch style.effectVariant {
        case .hwaRang:
            drawFish(
                context,
                center: CGPoint(x: center.x + 69, y: center.y - 43),
                scale: 0.72,
                color: style.accentColor,
                facesRight: true
            )
        case .chunHyang:
            drawFish(
                context,
                center: CGPoint(x: center.x + 65, y: center.y - 45),
                scale: 0.62,
                color: style.accentColor,
                facesRight: false
            )
            fillEllipse(
                context,
                CGRect(x: center.x + 80, y: center.y - 64, width: 7, height: 7),
                effectYellow
            )
        case .yunBok:
            drawFish(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 44),
                scale: 0.58,
                color: style.accentColor,
                facesRight: true
            )
            drawFish(
                context,
                center: CGPoint(x: center.x + 58, y: center.y - 63),
                scale: 0.32,
                color: effectOrange,
                facesRight: false
            )
        }
    case 24:
        switch style.effectVariant {
        case .hwaRang:
            drawHeatWave(
                context,
                center: CGPoint(x: center.x + 59, y: center.y - 48),
                height: 34,
                color: effectRed
            )
            drawHeatWave(
                context,
                center: CGPoint(x: center.x + 78, y: center.y - 45),
                height: 29,
                color: effectOrange
            )
            drawDrop(
                context,
                center: CGPoint(x: center.x + 70, y: center.y - 8),
                scale: 0.52
            )
        case .chunHyang:
            for offset in [55.0, 70.0, 85.0] {
                drawHeatWave(
                    context,
                    center: CGPoint(x: center.x + offset, y: center.y - 48),
                    height: 27,
                    color: offset == 70 ? effectRed : style.accentColor
                )
            }
            drawDrop(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 10),
                scale: 0.42
            )
        case .yunBok:
            drawHeatWave(
                context,
                center: CGPoint(x: center.x + 62, y: center.y - 51),
                height: 31,
                color: effectRed
            )
            drawHeatWave(
                context,
                center: CGPoint(x: center.x + 82, y: center.y - 41),
                height: 25,
                color: style.accentColor
            )
            drawDrop(
                context,
                center: CGPoint(x: center.x + 76, y: center.y - 8),
                scale: 0.6
            )
        }
    case 25:
        switch style.effectVariant {
        case .hwaRang:
            drawSnowflake(
                context,
                center: CGPoint(x: center.x + 72, y: center.y - 47),
                radius: 16,
                color: effectBlue
            )
        case .chunHyang:
            drawSnowflake(
                context,
                center: CGPoint(x: center.x + 62, y: center.y - 47),
                radius: 11,
                color: effectBlue
            )
            drawDiamondSparkle(
                context,
                center: CGPoint(x: center.x + 82, y: center.y - 57),
                radius: 8,
                color: CGColor(red: 0.55, green: 0.88, blue: 1, alpha: 1)
            )
        case .yunBok:
            drawSnowflake(
                context,
                center: CGPoint(x: center.x + 73, y: center.y - 49),
                radius: 14,
                color: effectBlue
            )
            strokePath(
                context,
                points: [
                    CGPoint(x: center.x + 55, y: center.y - 20),
                    CGPoint(x: center.x + 65, y: center.y - 16),
                    CGPoint(x: center.x + 55, y: center.y - 11)
                ],
                color: CGColor(red: 0.55, green: 0.88, blue: 1, alpha: 1),
                width: 4
            )
        }
    default:
        break
    }
}

private func drawOwnerCat(
    _ context: CGContext,
    center: CGPoint,
    tile: Int,
    kind: PackKind,
    style: CatStyle
) {
    let row = (tile - 1) / gridSide
    let column = (tile - 1) % gridSide
    let motionPhases = [0, 1, 0, -1, 0]
    let motionPhase: Int
    if kind == .talking {
        let rowMotion = [0, 0, -1, 1, 0][row]
        motionPhase = min(1, max(-1, motionPhases[column] + rowMotion))
    } else {
        motionPhase = motionPhases[(tile - 1) % motionPhases.count]
    }

    context.saveGState()
    let faceCenter = center
    context.translateBy(x: faceCenter.x, y: faceCenter.y)
    context.scaleBy(x: style.faceWidthScale, y: 1)
    context.translateBy(x: -faceCenter.x, y: -faceCenter.y)
    drawCatHeadShape(
        context,
        center: faceCenter,
        style: style,
        motionPhase: motionPhase
    )

    let expressionTile = kind == .expression ? tile : nil
    let leftEyeCenter = CGPoint(x: faceCenter.x - 46, y: faceCenter.y - 27)
    let rightEyeCenter = CGPoint(x: faceCenter.x + 46, y: faceCenter.y - 27)
    let gaze: CGFloat
    if kind == .talking {
        let columnGaze: [CGFloat] = [0, -0.55, 0, 0.55, 0]
        let rowGaze: [CGFloat] = [0, 0, -0.55, 0.55, 0]
        gaze = min(1.2, max(-1.2, columnGaze[column] + rowGaze[row]))
    } else if tile == 8 {
        gaze = -1.2
    } else if tile == 10 {
        gaze = 1.2
    } else {
        gaze = 0
    }
    let closedHappyTiles: Set<Int> = [2, 3, 4, 17, 20, 21, 22]
    let closedSadTiles: Set<Int> = [9, 15, 16, 18, 25]

    if let expressionTile, expressionTile == 4 {
        drawCatHeart(
            context,
            center: leftEyeCenter,
            scale: 0.82,
            color: style.accentColor
        )
        drawCatHeart(
            context,
            center: rightEyeCenter,
            scale: 0.82,
            color: style.accentColor
        )
    } else if let expressionTile, expressionTile == 6 {
        drawCatClosedEye(context, center: leftEyeCenter, happy: true)
        drawCatOpenEye(context, center: rightEyeCenter, gazeOffset: 0)
    } else if let expressionTile, expressionTile == 7 {
        drawCatOpenEye(context, center: leftEyeCenter, gazeOffset: 0)
        drawCatClosedEye(context, center: rightEyeCenter, happy: true)
    } else if let expressionTile, closedHappyTiles.contains(expressionTile) {
        drawCatClosedEye(context, center: leftEyeCenter, happy: true)
        drawCatClosedEye(context, center: rightEyeCenter, happy: true)
    } else if let expressionTile, closedSadTiles.contains(expressionTile) {
        drawCatClosedEye(context, center: leftEyeCenter, happy: false)
        drawCatClosedEye(context, center: rightEyeCenter, happy: false)
    } else if kind == .talking {
        let eyeScale: [CGFloat] = [1, 0.70, 0.90, 1.08, 0.78]
        drawCatOpenEye(
            context,
            center: leftEyeCenter,
            gazeOffset: gaze,
            scaleY: eyeScale[row]
        )
        drawCatOpenEye(
            context,
            center: rightEyeCenter,
            gazeOffset: gaze,
            scaleY: eyeScale[row]
        )
    } else {
        drawCatOpenEye(context, center: leftEyeCenter, gazeOffset: gaze)
        drawCatOpenEye(context, center: rightEyeCenter, gazeOffset: gaze)
    }

    if style.feminine {
        catStroke(
            context,
            [
                CGPoint(x: leftEyeCenter.x - 11, y: leftEyeCenter.y - 9),
                CGPoint(x: leftEyeCenter.x - 18, y: leftEyeCenter.y - 15)
            ],
            width: 3
        )
        catStroke(
            context,
            [
                CGPoint(x: rightEyeCenter.x + 11, y: rightEyeCenter.y - 9),
                CGPoint(x: rightEyeCenter.x + 18, y: rightEyeCenter.y - 15)
            ],
            width: 3
        )
        fillEllipse(
            context,
            CGRect(x: faceCenter.x - 81, y: faceCenter.y + 27, width: 18, height: 7),
            feminineBlush
        )
        fillEllipse(
            context,
            CGRect(x: faceCenter.x + 63, y: faceCenter.y + 27, width: 18, height: 7),
            feminineBlush
        )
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
        } else if [9, 14, 15, 16, 23, 24, 25].contains(expressionTile) {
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
        } else if [6, 7].contains(expressionTile) {
            let winkSide: CGFloat = expressionTile == 6 ? -1 : 1
            catStroke(
                context,
                [
                    CGPoint(x: faceCenter.x + winkSide * 67, y: faceCenter.y - 53),
                    CGPoint(x: faceCenter.x + winkSide * 30, y: faceCenter.y - 58)
                ],
                width: 6
            )
        }
    } else {
        let lift: [CGFloat] = [0, -3, 0, 0, 3]
        let slant: [CGFloat] = [0, 0, -3, 3, 0]
        let y = faceCenter.y - 56 + lift[row]
        catStroke(
            context,
            [
                CGPoint(x: faceCenter.x - 68, y: y + slant[row]),
                CGPoint(x: faceCenter.x - 30, y: y - slant[row])
            ],
            width: 5
        )
        catStroke(
            context,
            [
                CGPoint(x: faceCenter.x + 30, y: y + slant[row]),
                CGPoint(x: faceCenter.x + 68, y: y - slant[row])
            ],
            width: 5
        )
    }

    drawCatMouth(
        context,
        center: CGPoint(x: faceCenter.x, y: faceCenter.y + 29),
        talkingColumn: kind == .talking ? column : nil,
        expressionTile: expressionTile,
        style: style
    )

    if let expressionTile {
        if [2, 4, 13, 20, 21, 22, 24].contains(expressionTile) {
            fillEllipse(
                context,
                CGRect(x: faceCenter.x - 82, y: faceCenter.y + 25, width: 25, height: 10),
                style.accentColor
            )
            fillEllipse(
                context,
                CGRect(x: faceCenter.x + 57, y: faceCenter.y + 25, width: 25, height: 10),
                style.accentColor
            )
        }
        drawCatExpressionEffect(
            context,
            tile: expressionTile,
            center: faceCenter,
            style: style
        )
        if expressionTile == 21 {
            drawCatHeart(
                context,
                center: CGPoint(x: faceCenter.x + 69, y: faceCenter.y + 30),
                scale: 0.65,
                color: style.accentColor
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
        if case .talking = kind {
            context.saveGState()
        }
        switch character {
        case .tapti:
            drawMascot(context, center: center, tile: tile, kind: kind)
        case .ownerCat, .ownerCatOrange, .ownerCatBrown:
            guard let style = character.catStyle else {
                throw NSError(domain: "TaptiPack", code: 6)
            }
            drawOwnerCat(
                context,
                center: CGPoint(x: center.x, y: center.y + 14),
                tile: tile,
                kind: kind,
                style: style
            )
        }
        if case .talking = kind {
            context.restoreGState()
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
for character in PackCharacter.procedurallyGenerated {
    let talkingData = try makeSheet(kind: .talking, character: character)
    let expressionData = try makeSheet(kind: .expression, character: character)
    try validateSheet(talkingData)
    try validateSheet(expressionData)
    try talkingData.write(
        to: outputDirectory.appendingPathComponent(
            "\(character.filenameStem)_talking.png"
        ),
        options: .atomic
    )
    try expressionData.write(
        to: outputDirectory.appendingPathComponent(
            "\(character.filenameStem)_expression.png"
        ),
        options: .atomic
    )
}
