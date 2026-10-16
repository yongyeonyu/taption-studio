import Foundation

/// Opaque dip color. Components are clamped to `0...1`; a translucent color is
/// defined as composited over black, so `alpha` premultiplies the RGB values.
@frozen
public struct NLETransitionRGBColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = Self.unit(red)
        self.green = Self.unit(green)
        self.blue = Self.unit(blue)
    }

    public static let black = Self(red: 0, green: 0, blue: 0)

    /// Parses the persisted `"r,g,b,a"` wire value. Invalid values return nil.
    public init?(wireValue: String?) {
        guard let parts = wireValue?.split(
            separator: ",",
            omittingEmptySubsequences: false
        ), parts.count == 4 else { return nil }
        let numbers = parts.compactMap {
            Double($0.trimmingCharacters(in: .whitespaces))
        }
        guard numbers.count == 4, numbers.allSatisfy(\.isFinite) else {
            return nil
        }
        let alpha = Self.unit(numbers[3])
        self.init(
            red: Self.unit(numbers[0]) * alpha,
            green: Self.unit(numbers[1]) * alpha,
            blue: Self.unit(numbers[2]) * alpha
        )
    }

    private static func unit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(1, max(0, value))
    }
}

/// Placement of one source picture inside the output frame.
///
/// Offsets are fractions of the output width/height in a top-left-origin
/// space (`+x` right, `+y` down). `scale` is uniform about the frame center
/// and is applied before the offset.
@frozen
public struct NLETransitionLayerPlacement: Equatable, Sendable {
    public let offsetX: Double
    public let offsetY: Double
    public let scale: Double

    public init(offsetX: Double = 0, offsetY: Double = 0, scale: Double = 1) {
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.scale = scale
    }

    public static let identity = Self()
}

/// The scalar field a mask effect sweeps. Every field maps a pixel center to
/// `s` in `0...1` (top-left-origin pixel space):
///
/// - `directional`: projection onto the pixel-space unit vector, normalized so
///   the starting edge/corner is `0` and the opposite one is `1`.
/// - `centerSplit`: `|x / W - 0.5| * 2` for a vertical seam, `|y / H - 0.5| * 2`
///   for a horizontal seam.
/// - `radial`: Euclidean distance to the center divided by the distance from
///   the center to the farthest frame corner.
/// - `rectangular`: `max(|x - cx| / hx, |y - cy| / hy)` with `hx`/`hy` the
///   distance from the center to the farther vertical/horizontal frame edge.
///
/// Centers are normalized with `centerY = 0` at the bottom edge, matching the
/// persisted iris parameter convention.
@frozen
public enum NLETransitionMaskField: Equatable, Sendable {
    case directional(unitX: Double, unitY: Double)
    case centerSplit(verticalSeam: Bool)
    case radial(centerX: Double, centerY: Double)
    case rectangular(centerX: Double, centerY: Double)

    public func value(x: Double, y: Double, width: Double, height: Double) -> Double {
        let w = max(1e-9, width)
        let h = max(1e-9, height)
        switch self {
        case .directional(let ux, let uy):
            let originX = ux >= 0 ? 0 : w
            let originY = uy >= 0 ? 0 : h
            let span = w * abs(ux) + h * abs(uy)
            guard span > 0 else { return 0 }
            return ((x - originX) * ux + (y - originY) * uy) / span
        case .centerSplit(let verticalSeam):
            return verticalSeam
                ? abs(x / w - 0.5) * 2
                : abs(y / h - 0.5) * 2
        case .radial(let centerX, let centerY):
            let cx = w * centerX
            let cy = h * (1 - centerY)
            let farthest = [
                hypot(cx, cy),
                hypot(w - cx, cy),
                hypot(cx, h - cy),
                hypot(w - cx, h - cy)
            ].max() ?? 1
            guard farthest > 0 else { return 0 }
            return hypot(x - cx, y - cy) / farthest
        case .rectangular(let centerX, let centerY):
            let cx = w * centerX
            let cy = h * (1 - centerY)
            let hx = max(cx, w - cx)
            let hy = max(cy, h - cy)
            guard hx > 0, hy > 0 else { return 0 }
            return max(abs(x - cx) / hx, abs(y - cy) / hy)
        }
    }
}

/// One frame of a mask effect. Picture B is shown where the (optionally
/// inverted) field value is below `edge`; `feather` is the half-width of the
/// linear ramp in field units. A zero feather is a hard edge.
@frozen
public struct NLETransitionMaskPlan: Equatable, Sendable {
    public let field: NLETransitionMaskField
    public let edge: Double
    public let feather: Double
    public let invertsField: Bool

    public init(
        field: NLETransitionMaskField,
        edge: Double,
        feather: Double,
        invertsField: Bool
    ) {
        self.field = field
        self.edge = edge
        self.feather = max(0, feather)
        self.invertsField = invertsField
    }

    /// Weight of picture B at one pixel center.
    public func rightWeight(
        x: Double,
        y: Double,
        width: Double,
        height: Double
    ) -> Double {
        let raw = field.value(x: x, y: y, width: width, height: height)
        let s = invertsField ? 1 - raw : raw
        guard feather > 0 else { return s < edge ? 1 : 0 }
        return min(1, max(0, (edge - s) / (2 * feather) + 0.5))
    }
}

/// One frame of the luma fade: B weight is
/// `clamp(0.5 + (Y(A) - threshold) * slope)` where `Y` is the Rec. 709 luma
/// `0.2126 R + 0.7152 G + 0.0722 B` of picture A, evaluated on the renderer's
/// linear-light working values.
@frozen
public struct NLETransitionLumaKeyPlan: Equatable, Sendable {
    public static let lumaWeights = (red: 0.2126, green: 0.7152, blue: 0.0722)

    public let threshold: Double
    public let slope: Double

    public init(threshold: Double, slope: Double) {
        self.threshold = threshold
        self.slope = slope
    }

    public func rightWeight(red: Double, green: Double, blue: Double) -> Double {
        let luma = Self.lumaWeights.red * red
            + Self.lumaWeights.green * green
            + Self.lumaWeights.blue * blue
        return min(1, max(0, 0.5 + (luma - threshold) * slope))
    }
}

/// The renderer-independent recipe for one composed transition frame. Every
/// weight and opacity is applied to linear-light values.
@frozen
public enum NLETransitionFrameComposite: Equatable, Sendable {
    /// Exactly picture A (`false`) or picture B (`true`).
    case source(showsRight: Bool)
    /// `A * (1 - w) + B * w`.
    case crossBlend(rightWeight: Double)
    /// `A * l + color * c + B * r` with `l + c + r == 1`; one of `l`/`r` is 0.
    case dip(
        color: NLETransitionRGBColor,
        leftWeight: Double,
        colorWeight: Double,
        rightWeight: Double
    )
    case mask(NLETransitionMaskPlan)
    case lumaKey(NLETransitionLumaKeyPlan)
    /// Both pictures placed over black; the top layer is blended over the
    /// bottom one with `topOpacity`.
    case layers(
        left: NLETransitionLayerPlacement,
        right: NLETransitionLayerPlacement,
        rightOnTop: Bool,
        topOpacity: Double
    )
    /// Both pictures blurred by a Gaussian of radius
    /// `blurRadiusFractionOfShortSide * min(W, H)` pixels, then cross-blended.
    case blurredCrossBlend(
        rightWeight: Double,
        blurRadiusFractionOfShortSide: Double
    )
}

/// One exact frame of the shared transition video plan. Preview, playback,
/// burned export, external flattening and the picker artwork all consume this
/// value, so no consumer re-derives an effect curve.
@frozen
public struct NLETransitionVideoFramePlan: Equatable, Sendable {
    public let frameOffset: Int
    public let durationFrames: Int
    /// Linear discrete progress: `offset / (duration - 1)`, `0.5` for a
    /// one-frame transition.
    public let progress: Double
    /// Progress after the effect's easing parameter.
    public let easedProgress: Double
    public let composite: NLETransitionFrameComposite

    public init(
        frameOffset: Int,
        durationFrames: Int,
        progress: Double,
        easedProgress: Double,
        composite: NLETransitionFrameComposite
    ) {
        self.frameOffset = frameOffset
        self.durationFrames = durationFrames
        self.progress = progress
        self.easedProgress = easedProgress
        self.composite = composite
    }
}

public extension NLETransitionEffectDispatch {
    /// Reference blur strength unit: `blurStrength` is the peak radius in
    /// pixels for a picture whose short side is 1080 pixels.
    static let blurReferenceShortSidePixels: Double = 1080

    /// Discrete frame progress shared by video and audio plans.
    static func discreteProgress(
        frameOffset: Int,
        durationFrames: Int
    ) -> (offset: Int, progress: Double) {
        let duration = max(0, durationFrames)
        guard duration > 1 else {
            return (0, duration == 0 ? 0 : 0.5)
        }
        let offset = min(max(0, frameOffset), duration - 1)
        return (offset, Double(offset) / Double(duration - 1))
    }

    /// Frame plan for an executable effect at one overlap frame. Returns nil
    /// when the kind or parameters are not executable; callers then use
    /// `hardCutFrame(frameOffset:durationFrames:framesBeforeEditPoint:)`.
    static func videoFrame(
        kind: NLEClipTransition.Kind,
        parameters: [NLETransitionEffectParameter],
        frameOffset: Int,
        durationFrames: Int
    ) -> NLETransitionVideoFramePlan? {
        let discrete = discreteProgress(
            frameOffset: frameOffset,
            durationFrames: durationFrames
        )
        guard let resolved = videoFrame(
            kind: kind,
            parameters: parameters,
            progress: discrete.progress
        ) else { return nil }
        return NLETransitionVideoFramePlan(
            frameOffset: discrete.offset,
            durationFrames: max(0, durationFrames),
            progress: resolved.progress,
            easedProgress: resolved.easedProgress,
            composite: resolved.composite
        )
    }

    /// Continuous variant used by the effect artwork. `progress` is clamped to
    /// `0...1`; `0` is always exactly A and `1` exactly B.
    static func videoFrame(
        kind: NLEClipTransition.Kind,
        parameters: [NLETransitionEffectParameter],
        progress rawProgress: Double
    ) -> NLETransitionVideoFramePlan? {
        guard let descriptor = effectDescriptor(for: kind) else { return nil }
        var values = Dictionary(
            descriptor.defaultParameters.map { ($0.key, $0.value) },
            uniquingKeysWith: { first, _ in first }
        )
        for parameter in parameters {
            guard descriptor.allowedParameterKeys.contains(parameter.key) else {
                return nil
            }
            values[parameter.key] = parameter.value
        }
        let complete = descriptor.allowedParameterKeys.compactMap { key in
            values[key].flatMap {
                NLETransitionEffectParameter(key: key, value: $0)
            }
        }
        guard complete.count == descriptor.allowedParameterKeys.count,
              parametersAreValid(complete, for: kind) else { return nil }
        let progress = rawProgress.isFinite ? min(1, max(0, rawProgress)) : 0
        let eased = values["easing"] == "smooth"
            ? progress * progress * (3 - 2 * progress)
            : progress
        let composite: NLETransitionFrameComposite
        if progress <= 0 {
            composite = .source(showsRight: false)
        } else if progress >= 1 {
            composite = .source(showsRight: true)
        } else {
            guard let interior = interiorComposite(
                strategy: descriptor.videoStrategy,
                values: values,
                progress: eased
            ) else { return nil }
            composite = interior
        }
        return NLETransitionVideoFramePlan(
            frameOffset: 0,
            durationFrames: 0,
            progress: progress,
            easedProgress: eased,
            composite: composite
        )
    }

    /// Hard-cut plan for a transition whose effect cannot execute: A through
    /// the frame before the edit point, B from the edit point.
    static func hardCutFrame(
        frameOffset: Int,
        durationFrames: Int,
        framesBeforeEditPoint: Int
    ) -> NLETransitionVideoFramePlan {
        let discrete = discreteProgress(
            frameOffset: frameOffset,
            durationFrames: durationFrames
        )
        return NLETransitionVideoFramePlan(
            frameOffset: discrete.offset,
            durationFrames: max(0, durationFrames),
            progress: discrete.progress,
            easedProgress: discrete.progress,
            composite: .source(
                showsRight: discrete.offset >= max(0, framesBeforeEditPoint)
            )
        )
    }

    private static func interiorComposite(
        strategy: NLETransitionVideoStrategy,
        values: [String: String],
        progress p: Double
    ) -> NLETransitionFrameComposite? {
        switch strategy {
        case .linearCrossDissolve:
            return .crossBlend(rightWeight: p)
        case .dipToColor:
            guard let color = NLETransitionRGBColor(wireValue: values["color"]),
                  let midpoint = number(values["midpoint"]) else { return nil }
            if p <= midpoint {
                let local = midpoint > 0 ? p / midpoint : 1
                return .dip(
                    color: color,
                    leftWeight: 1 - local,
                    colorWeight: local,
                    rightWeight: 0
                )
            }
            let local = midpoint < 1 ? (p - midpoint) / (1 - midpoint) : 1
            return .dip(
                color: color,
                leftWeight: 0,
                colorWeight: 1 - local,
                rightWeight: local
            )
        case .linearWipe:
            guard var unit = axisUnit(values["direction"]),
                  let softness = number(values["softness"]) else { return nil }
            if values["reverse"] == "true" {
                unit = (-unit.x, -unit.y)
            }
            return .mask(sweep(
                .directional(unitX: unit.x, unitY: unit.y),
                progress: p,
                feather: softness,
                inverts: false
            ))
        case .diagonalWipe:
            guard let unit = diagonalUnit(values["direction"]),
                  let softness = number(values["softness"]) else { return nil }
            return .mask(sweep(
                .directional(unitX: unit.x, unitY: unit.y),
                progress: p,
                feather: softness,
                inverts: false
            ))
        case .splitWipe:
            guard let softness = number(values["softness"]) else { return nil }
            return .mask(sweep(
                .centerSplit(verticalSeam: values["orientation"] != "horizontal"),
                progress: p,
                feather: softness,
                inverts: values["reverse"] == "true"
            ))
        case .circleIris:
            guard let centerX = number(values["centerX"]),
                  let centerY = number(values["centerY"]),
                  let softness = number(values["softness"]) else { return nil }
            return .mask(sweep(
                .radial(centerX: centerX, centerY: centerY),
                progress: p,
                feather: softness,
                inverts: values["reverse"] == "true"
            ))
        case .boxIris:
            guard let centerX = number(values["centerX"]),
                  let centerY = number(values["centerY"]) else { return nil }
            return .mask(sweep(
                .rectangular(centerX: centerX, centerY: centerY),
                progress: p,
                feather: 0,
                inverts: values["reverse"] == "true"
            ))
        case .lumaFade:
            guard let softness = number(values["softness"]) else { return nil }
            let half = softness / 2
            let slope = 1 / max(0.001, softness)
            if values["order"] == "darkToLight" {
                return .lumaKey(.init(
                    threshold: -half + p * (1 + softness),
                    slope: -slope
                ))
            }
            return .lumaKey(.init(
                threshold: 1 + half - p * (1 + softness),
                slope: slope
            ))
        case .push, .slide, .reveal:
            guard let vector = motionVector(values["direction"]) else {
                return nil
            }
            let outgoing = NLETransitionLayerPlacement(
                offsetX: vector.x * p,
                offsetY: vector.y * p
            )
            let incoming = NLETransitionLayerPlacement(
                offsetX: vector.x * (p - 1),
                offsetY: vector.y * (p - 1)
            )
            switch strategy {
            case .push:
                return .layers(
                    left: outgoing,
                    right: incoming,
                    rightOnTop: true,
                    topOpacity: 1
                )
            case .slide:
                return .layers(
                    left: .identity,
                    right: incoming,
                    rightOnTop: true,
                    topOpacity: 1
                )
            default:
                return .layers(
                    left: outgoing,
                    right: .identity,
                    rightOnTop: false,
                    topOpacity: 1
                )
            }
        case .crossZoom:
            guard let amount = number(values["zoomAmount"]) else { return nil }
            let emphasis = values["emphasis"] ?? "both"
            return .layers(
                left: .init(scale: emphasis == "in" ? 1 : 1 + amount * p),
                right: .init(
                    scale: emphasis == "out" ? 1 : 1 + amount * (1 - p)
                ),
                rightOnTop: true,
                topOpacity: p
            )
        case .blurDissolve:
            guard let strength = number(values["blurStrength"]) else {
                return nil
            }
            return .blurredCrossBlend(
                rightWeight: p,
                blurRadiusFractionOfShortSide: sin(.pi * p) * strength
                    / blurReferenceShortSidePixels
            )
        default:
            return nil
        }
    }

    /// Edge travels from `-feather` to `1 + feather` so the ramp never leaves
    /// a partial picture at the endpoints.
    private static func sweep(
        _ field: NLETransitionMaskField,
        progress: Double,
        feather: Double,
        inverts: Bool
    ) -> NLETransitionMaskPlan {
        let f = max(0, feather)
        return NLETransitionMaskPlan(
            field: field,
            edge: progress * (1 + 2 * f) - f,
            feather: f,
            invertsField: inverts
        )
    }

    private static func number(_ value: String?) -> Double? {
        guard let value, let parsed = Double(value), parsed.isFinite else {
            return nil
        }
        return parsed
    }

    /// Unit vector of the sweep for the axis-aligned wipe, top-left origin.
    private static func axisUnit(_ direction: String?) -> (x: Double, y: Double)? {
        switch direction {
        case "leftToRight": return (1, 0)
        case "rightToLeft": return (-1, 0)
        case "topToBottom": return (0, 1)
        case "bottomToTop": return (0, -1)
        default: return nil
        }
    }

    private static func diagonalUnit(_ direction: String?) -> (x: Double, y: Double)? {
        let component = 1 / 2.0.squareRoot()
        switch direction {
        case "topLeftToBottomRight": return (component, component)
        case "topRightToBottomLeft": return (-component, component)
        case "bottomLeftToTopRight": return (component, -component)
        case "bottomRightToTopLeft": return (-component, -component)
        default: return nil
        }
    }

    /// Direction the pictures travel, as a fraction of the frame, top-left
    /// origin. `left` moves content toward the left edge.
    private static func motionVector(_ direction: String?) -> (x: Double, y: Double)? {
        switch direction {
        case "left": return (-1, 0)
        case "right": return (1, 0)
        case "up": return (0, -1)
        case "down": return (0, 1)
        default: return nil
        }
    }
}
