import Foundation

/// The queue actor persists these transitions only after the corresponding
/// preflight/remove steps. Keep the legacy JSON keys and optional pending field.
nonisolated struct BatchCaptionProjectDeletionState: Codable {
    struct Pending: Codable {
        var group = false
        var childEditGenerations: [String: Int] = [:]
    }
    var groupDeleted = false
    var childEditGenerations: [String: Int] = [:]
    var pending: Pending?

    func requirePublicationAllowed() throws {
        guard !groupDeleted else { throw CancellationError() }
        guard pending == nil else { throw BatchCaptionQueueError.interrupted }
    }

    mutating func beginChild(_ id: UUID, generation: Int) {
        var intent = pending ?? Pending()
        intent.childEditGenerations[id.uuidString] = max(intent.childEditGenerations[id.uuidString] ?? 0, generation)
        pending = intent
    }

    mutating func completeChild(_ id: UUID) {
        guard var intent = pending else { return }
        childEditGenerations[id.uuidString] = max(childEditGenerations[id.uuidString] ?? 0,
            intent.childEditGenerations[id.uuidString] ?? 0)
        intent.childEditGenerations.removeValue(forKey: id.uuidString)
        pending = intent.group || !intent.childEditGenerations.isEmpty ? intent : nil
    }

    mutating func beginGroup() {
        var intent = pending ?? Pending()
        intent.group = true
        pending = intent
    }

    mutating func completeGroup() {
        groupDeleted = true
        pending = nil
    }

    func retainingUndeletedProjects(in job: BatchCaptionQueueJob) throws -> BatchCaptionQueueJob {
        guard !groupDeleted else { throw CancellationError() }
        func retained(_ item: BatchCaptionQueueItem) -> BatchCaptionQueueItem {
            guard let deletedGeneration = childEditGenerations[item.id.uuidString],
                  (item.editGeneration ?? 0) <= deletedGeneration else { return item }
            var result = item
            result.hasUserEdits = false
            result.lastUserEditAt = nil
            return result
        }
        var result = job
        result.items = job.items.map(retained)
        result.archivedItems = job.archivedItems?.map(retained)
        return result
    }
}
