import Foundation

public struct TaptionEditingCommandEnvelope: Codable, Equatable, Sendable {
    public static let schemaVersion = 1

    public let schemaVersion: Int
    public let batchID: String
    public let generationID: String
    public let revision: Int
    public let commands: [Command]

    public init(batch: TaptionEditingCommandBatch) {
        schemaVersion = Self.schemaVersion
        batchID = batch.batchID
        generationID = batch.expectedIdentity.generationID
        revision = batch.expectedIdentity.revision
        commands = batch.commands.map(Command.init)
    }

    public func batch(maximumEncodedBytes: Int = 64 * 1024) throws -> TaptionEditingCommandBatch {
        guard schemaVersion == Self.schemaVersion,
              !batchID.isEmpty,
              !generationID.isEmpty,
              commands.count <= 64,
              try JSONEncoder().encode(self).count <= maximumEncodedBytes else {
            throw TransportError.invalidEnvelope
        }
        return TaptionEditingCommandBatch(
            batchID: batchID,
            expectedIdentity: .init(generationID: generationID, revision: revision),
            commands: try commands.map { try $0.command() }
        )
    }

    public enum TransportError: Error, Equatable, Sendable { case invalidEnvelope }

    public struct Command: Codable, Equatable, Sendable {
        public enum Operation: String, Codable, Sendable {
            case trim, addCut, move, moveToIndex, delete
            // FEAT-027. A batch that predates these cases cannot decode them,
            // which is the right failure: an old build that silently dropped a
            // visibility change would persist the wrong timeline.
            case markDeleted, restore
        }
        public let operation: Operation
        public let clipID: String
        public let edge: String?
        public let direction: String?
        public let frameValue: Int?
        public let minimumFrames: Int?

        init(_ command: NLESingleVideoTrackCommand) {
            switch command {
            case .trim(let id, let edge, let direction, let delta, let minimum):
                self.init(operation: .trim, clipID: id, edge: edge == .leading ? "leading" : "trailing", direction: direction == .shorten ? "shorten" : "lengthen", frameValue: delta, minimumFrames: minimum)
            case .addCut(let id, let frame, let minimum):
                self.init(operation: .addCut, clipID: id, frameValue: frame, minimumFrames: minimum)
            case .move(let id, let direction):
                self.init(operation: .move, clipID: id, direction: direction == .previous ? "previous" : "next")
            case .moveToIndex(let id, let index):
                self.init(operation: .moveToIndex, clipID: id, frameValue: index)
            case .delete(let id):
                self.init(operation: .delete, clipID: id)
            case .markDeleted(let id):
                self.init(operation: .markDeleted, clipID: id)
            case .restore(let id):
                self.init(operation: .restore, clipID: id)
            }
        }

        public init(operation: Operation, clipID: String, edge: String? = nil, direction: String? = nil, frameValue: Int? = nil, minimumFrames: Int? = nil) {
            self.operation = operation; self.clipID = clipID; self.edge = edge
            self.direction = direction; self.frameValue = frameValue; self.minimumFrames = minimumFrames
        }

        func command() throws -> NLESingleVideoTrackCommand {
            guard !clipID.isEmpty else { throw TransportError.invalidEnvelope }
            switch operation {
            case .trim:
                guard let frameValue, let minimumFrames,
                      let edge = edge.flatMap({ $0 == "leading" ? NLEClipEdge.leading : ($0 == "trailing" ? .trailing : nil) }),
                      let direction = direction.flatMap({ $0 == "shorten" ? NLEClipAdjustmentDirection.shorten : ($0 == "lengthen" ? .lengthen : nil) }) else { throw TransportError.invalidEnvelope }
                return .trim(clipID: clipID, edge: edge, direction: direction, frameDelta: frameValue, minimumFrameCount: minimumFrames)
            case .addCut:
                guard let frameValue, let minimumFrames else { throw TransportError.invalidEnvelope }
                return .addCut(clipID: clipID, timelineFrame: frameValue, minimumSideFrames: minimumFrames)
            case .move:
                guard let direction = direction.flatMap({ $0 == "previous" ? NLEClipMoveDirection.previous : ($0 == "next" ? .next : nil) }) else { throw TransportError.invalidEnvelope }
                return .move(clipID: clipID, direction: direction)
            case .moveToIndex:
                guard let frameValue else { throw TransportError.invalidEnvelope }
                return .moveToIndex(clipID: clipID, sameTrackIndex: frameValue)
            case .delete: return .delete(clipID: clipID)
            case .markDeleted: return .markDeleted(clipID: clipID)
            case .restore: return .restore(clipID: clipID)
            }
        }
    }
}

public enum TaptionEditingVisualVerificationPlan {
    public static func frames(
        for proposal: TaptionEditingProposal,
        currentIdentity: TaptionEditingDocumentIdentity
    ) -> [Int]? {
        guard proposal.sourceIdentity == currentIdentity else { return nil }
        return Set(proposal.receipt.changes.flatMap { change in
            [change.before, change.after].compactMap { $0 }.flatMap {
                [$0.timelineStartFrame, max($0.timelineStartFrame, $0.timelineEndFrame - 1)]
            }
        }).sorted()
    }

    public static func capture<Artifact: Sendable>(
        proposal: TaptionEditingProposal,
        currentIdentity: () -> TaptionEditingDocumentIdentity,
        renderer: (Int) throws -> Artifact
    ) rethrows -> [Artifact]? {
        guard let frames = frames(for: proposal, currentIdentity: currentIdentity()) else {
            return nil
        }
        var artifacts: [Artifact] = []
        artifacts.reserveCapacity(frames.count)
        for frame in frames {
            guard proposal.sourceIdentity == currentIdentity() else { return nil }
            artifacts.append(try renderer(frame))
        }
        guard proposal.sourceIdentity == currentIdentity() else { return nil }
        return artifacts
    }
}
