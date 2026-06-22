import SwiftUI

struct TimelineRenderSurfaceView: View {
    let packet: TimelineRenderPacket

    var body: some View {
        switch Self.resolvedBackend(packet.backend) {
        case .swiftui:
            EmptyView()
        case .layer:
            TimelineLayerSurfaceView(packet: packet)
        case .metal:
            TimelineMetalSurfaceView(packet: packet)
        }
    }

    static func resolvedBackend(_ requestedBackend: TimelineRenderBackend) -> TimelineRenderBackend {
        switch requestedBackend {
        case .metal:
            return resolveBackend(
                requestedBackend,
                metalDeviceAvailable: TimelineMetalSurfaceView.isSupported
            )
        case .swiftui, .layer:
            return requestedBackend
        }
    }

    static func resolveBackend(
        _ requestedBackend: TimelineRenderBackend,
        metalDeviceAvailable: Bool
    ) -> TimelineRenderBackend {
        guard requestedBackend == .metal else { return requestedBackend }
        return metalDeviceAvailable ? .metal : .swiftui
    }
}
