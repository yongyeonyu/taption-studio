import AVFoundation
import Foundation

final class AudioSessionVolumeObserver: NSObject {
    static let shared = AudioSessionVolumeObserver()

    private let session = AVAudioSession.sharedInstance()
    private var observation: NSKeyValueObservation?
    private var handlers: [UUID: (Float) -> Void] = [:]

    var currentVolume: Float { session.outputVolume }

    private override init() {
        super.init()
    }

    @discardableResult
    func addObserver(_ handler: @escaping (Float) -> Void) -> UUID {
        let id = UUID()
        handlers[id] = handler
        if observation == nil {
            startObserving()
        } else {
            handler(session.outputVolume)
        }
        return id
    }

    func removeObserver(_ id: UUID) {
        handlers[id] = nil
        if handlers.isEmpty {
            observation = nil
        }
    }

    private func startObserving() {
        observation = session.observe(\.outputVolume, options: [.initial, .new]) { [weak self] _, change in
            guard let self = self, let newVolume = change.newValue else { return }
            DispatchQueue.main.async {
                for handler in self.handlers.values {
                    handler(newVolume)
                }
            }
        }
    }
}
