import QuartzCore
import SwiftUI
import UIKit

struct TimelineLayerSurfaceView: UIViewRepresentable, TimelineRenderableSurface {
    static let supportedBackend: TimelineRenderBackend = .layer

    let packet: TimelineRenderPacket

    func makeUIView(context: Context) -> TimelineLayerSurfaceUIView {
        TimelineLayerSurfaceUIView()
    }

    func updateUIView(_ uiView: TimelineLayerSurfaceUIView, context: Context) {
        uiView.update(packet)
    }
}

final class TimelineLayerSurfaceUIView: UIView {
    private var segmentLayers: [UUID: CAShapeLayer] = [:]
    private let playheadLayer = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        backgroundColor = .clear
        layer.masksToBounds = false
        playheadLayer.strokeColor = UIColor.red.cgColor
        playheadLayer.lineWidth = 2
        layer.addSublayer(playheadLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ packet: TimelineRenderPacket) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let visibleIDs = Set(packet.segments.map(\.id))
        for (id, layer) in segmentLayers where !visibleIDs.contains(id) {
            layer.removeFromSuperlayer()
            segmentLayers[id] = nil
        }

        for segment in packet.segments {
            let segmentLayer = segmentLayers[segment.id] ?? {
                let layer = CAShapeLayer()
                self.layer.insertSublayer(layer, below: self.playheadLayer)
                self.segmentLayers[segment.id] = layer
                return layer
            }()
            segmentLayer.path = UIBezierPath(rect: segment.rect).cgPath
            segmentLayer.fillColor = segment.fill.cgColor
            segmentLayer.strokeColor = segment.stroke.cgColor
            segmentLayer.lineWidth = segment.lineWidth
            if segment.usesDashedStroke {
                segmentLayer.lineDashPattern = [4, 3]
            } else {
                segmentLayer.lineDashPattern = nil
            }
        }

        let playheadPath = UIBezierPath()
        playheadPath.move(to: CGPoint(x: packet.playhead.contentX, y: 0))
        playheadPath.addLine(to: CGPoint(x: packet.playhead.contentX, y: bounds.height))
        playheadLayer.path = playheadPath.cgPath
        playheadLayer.isHidden = !packet.playhead.isVisible
        CATransaction.commit()
    }
}
