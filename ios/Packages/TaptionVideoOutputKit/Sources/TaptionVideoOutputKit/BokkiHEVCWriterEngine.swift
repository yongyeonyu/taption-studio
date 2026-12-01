import AVFoundation
import BokkiEncoderCore
import Foundation

/// The BOKKI Encoder HEVC writer rule, copied into FINALiER (CANVENC1201, owner
/// decision B1 on 2026-12-01).
///
/// Source: `yongyeonyu/taption-encoder` (the BOKKI Encoder app) at commit
/// `8034ef7`, `TaptionEncoder/Core/Codecs/HW_AppleHEVCCodecAlgorithm.swift`:
/// - `normalizedFrameRate(_:)`, lines 1089–1092;
/// - the sized-writer target bitrate, lines 796–797;
/// - the sized-writer compression properties, lines 799–809.
///
/// Only the code that decides what the encoder writes is copied. The engine's
/// file-to-file reader/transcoder paths are not: FINALiER encodes frames it has
/// already composited (canvas and subtitles), once. The FFmpeg/libVLC software
/// fallback (LGPL, legal approval pending in BOKKI Encoder) and the ads/Stars
/// gates are not part of this copy. Keep these lines identical to the source;
/// a change belongs in BOKKI Encoder first, then here with a new commit above.
public nonisolated enum BokkiHEVCWriterEngine {
    public static let sourceRepository = "yongyeonyu/taption-encoder"
    public static let sourceRevision = "8034ef7"
    public static let sourceFile = "TaptionEncoder/Core/Codecs/HW_AppleHEVCCodecAlgorithm.swift"

    /// BOKKI Encoder `normalizedFrameRate(_:)`.
    public static func normalizedFrameRate(_ value: Double) -> Double {
        guard value.isFinite, value >= 1, value <= 240 else { return 30 }
        return value
    }

    /// BOKKI Encoder sized-writer bitrate when no target is requested:
    /// `max(2_000_000, Int(Double(width * height) * frameRate * 0.25))`.
    public static func targetBitrate(width: Int, height: Int, frameRate: Double) -> Int {
        let frameRate = normalizedFrameRate(frameRate)
        return max(2_000_000, Int(Double(width * height) * frameRate * 0.25))
    }

    /// BOKKI Encoder keyframe interval: one keyframe per second of source.
    public static func maxKeyFrameInterval(frameRate: Double) -> Int {
        Int(normalizedFrameRate(frameRate).rounded())
    }

    /// BOKKI Encoder sized-writer compression properties.
    public static func compressionProperties(
        width: Int,
        height: Int,
        frameRate: Double,
        tenBit: Bool,
        targetBitrate: Int? = nil
    ) -> [String: Any] {
        let frameRate = normalizedFrameRate(frameRate)
        let targetBitrate = targetBitrate
            ?? Self.targetBitrate(width: width, height: height, frameRate: frameRate)
        return [
            AVVideoAverageBitRateKey: targetBitrate,
            AVVideoExpectedSourceFrameRateKey: Int(frameRate.rounded()),
            AVVideoMaxKeyFrameIntervalKey: Int(frameRate.rounded()),
            AVVideoProfileLevelKey: EncoderProfile.profileLevel(codec: .hevc, tenBit: tenBit)
        ]
    }
}
