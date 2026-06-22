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
    private var rectPrimitiveLayers: [CAShapeLayer] = []
    private var polygonPrimitiveLayers: [CAShapeLayer] = []
    private var segmentLayers: [UUID: CAShapeLayer] = [:]
    private var playheadLayers: [TimelineRenderPrimitiveRole: CAShapeLayer] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        backgroundColor = .clear
        layer.masksToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ packet: TimelineRenderPacket) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        updateRectPrimitiveLayers(packet.rectPrimitives)
        updatePolygonPrimitiveLayers(packet.polygonPrimitives)
        let visibleIDs = Set(packet.segments.map(\.id))
        for (id, layer) in segmentLayers where !visibleIDs.contains(id) {
            layer.removeFromSuperlayer()
            segmentLayers[id] = nil
        }

        for segment in packet.segments {
            let segmentLayer = segmentLayers[segment.id] ?? {
                let layer = CAShapeLayer()
                layer.zPosition = 0
                self.layer.addSublayer(layer)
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

        let visiblePlayheadRoles = Set(packet.playhead.rects.map(\.role))
        for (role, layer) in playheadLayers where !visiblePlayheadRoles.contains(role) {
            layer.removeFromSuperlayer()
            playheadLayers[role] = nil
        }
        for primitive in packet.playhead.rects {
            let primitiveLayer = playheadLayers[primitive.role] ?? {
                let layer = CAShapeLayer()
                layer.zPosition = 10
                self.layer.addSublayer(layer)
                self.playheadLayers[primitive.role] = layer
                return layer
            }()
            primitiveLayer.path = UIBezierPath(rect: primitive.rect).cgPath
            primitiveLayer.fillColor = primitive.fill.cgColor
            primitiveLayer.strokeColor = nil
            primitiveLayer.isHidden = !packet.playhead.isVisible
        }
        CATransaction.commit()
    }

    private func updateRectPrimitiveLayers(_ primitives: [TimelineRenderRectPrimitive]) {
        if rectPrimitiveLayers.count > primitives.count {
            for layer in rectPrimitiveLayers[primitives.count...] {
                layer.removeFromSuperlayer()
            }
            rectPrimitiveLayers.removeLast(rectPrimitiveLayers.count - primitives.count)
        }

        while rectPrimitiveLayers.count < primitives.count {
            let layer = CAShapeLayer()
            layer.zPosition = -10
            self.layer.addSublayer(layer)
            rectPrimitiveLayers.append(layer)
        }

        for (index, primitive) in primitives.enumerated() {
            let primitiveLayer = rectPrimitiveLayers[index]
            primitiveLayer.zPosition = primitive.role.drawsAboveSegments ? 14 : -10
            primitiveLayer.path = UIBezierPath(rect: primitive.rect).cgPath
            primitiveLayer.fillColor = primitive.fill.cgColor
            primitiveLayer.strokeColor = nil
            primitiveLayer.isHidden = false
        }
    }

    private func updatePolygonPrimitiveLayers(_ primitives: [TimelineRenderPolygonPrimitive]) {
        if polygonPrimitiveLayers.count > primitives.count {
            for layer in polygonPrimitiveLayers[primitives.count...] {
                layer.removeFromSuperlayer()
            }
            polygonPrimitiveLayers.removeLast(polygonPrimitiveLayers.count - primitives.count)
        }

        while polygonPrimitiveLayers.count < primitives.count {
            let layer = CAShapeLayer()
            layer.zPosition = 20
            self.layer.addSublayer(layer)
            polygonPrimitiveLayers.append(layer)
        }

        for (index, primitive) in primitives.enumerated() {
            let primitiveLayer = polygonPrimitiveLayers[index]
            primitiveLayer.path = Self.polygonPath(points: primitive.points)
            primitiveLayer.fillColor = primitive.fill.cgColor
            primitiveLayer.strokeColor = nil
            primitiveLayer.isHidden = false
        }
    }

    private static func polygonPath(points: [CGPoint]) -> CGPath? {
        guard let first = points.first else { return nil }
        let path = UIBezierPath()
        path.move(to: first)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        path.close()
        return path.cgPath
    }
}
