import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation

struct AV1TranscodeVideoProfile {
    let videoTrack: AVAssetTrack
    let preferredTransform: CGAffineTransform
    let encodedSize: CGSize
    let renderSize: CGSize
    let duration: CMTime
    let fps: Double
    let frameDuration: CMTime

    var renderWidth: Int {
        max(2, Int(renderSize.width.rounded()))
    }

    var renderHeight: Int {
        max(2, Int(renderSize.height.rounded()))
    }

    func makeVideoComposition(for asset: AVAsset) -> AVMutableVideoComposition {
        let composition = AVMutableVideoComposition()
        composition.renderSize = CGSize(
            width: CGFloat(renderWidth),
            height: CGFloat(renderHeight)
        )
        composition.frameDuration = frameDuration

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)

        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
        layerInstruction.setTransform(preferredTransform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        composition.instructions = [instruction]
        return composition
    }
}

struct AV1HEVCExportSessionConfiguration {
    let session: AVAssetExportSession
    let outputURL: URL
    let outputFileType: AVFileType
}

struct AV1HEVCReaderWriterConfiguration {
    let asset: AVAsset
    let videoTrack: AVAssetTrack
    let audioTrack: AVAssetTrack?
    let audioFormatHint: CMFormatDescription?
    let preferredTransform: CGAffineTransform
    let encodedSize: CGSize
    let renderSize: CGSize
    let duration: CMTime
    let fps: Double
    let outputURL: URL
    let outputFileType: AVFileType
}

struct AV1HEVCFrameConfiguration: @unchecked Sendable {
    let preferredTransform: CGAffineTransform
    let targetSize: CGSize
    let frameDuration: CMTime
    let fps: Double
    let expectedFrameCount: Int
    let duration: CMTime
    let includesAudio: Bool
    let videoOnlyOutputURL: URL
    let outputURL: URL
    let outputFileType: AVFileType
}
