import Foundation
import Photos

/// Explicit ownership of disposable Documents files. A filename, extension or
/// old request ID alone never grants deletion authority. Native projects,
/// exports, downloaded models and queue truth are not registered here.
nonisolated struct TaptionGeneratedDocumentStore {
    enum Kind: String, Codable { case analysisInputCopy, analysisDerivative }
    struct CleanupResult {
        let removed: TaptionTemporaryWorkspaceUsage
        let failedFileCount: Int
        static let empty = CleanupResult(removed: .empty, failedFileCount: 0)
    }
    struct Record: Codable, Equatable {
        let relativePath: String
        let kind: Kind
        let byteCount: Int64
        let modifiedAt: Double
        var fileIdentifier: UInt64? = nil
        var originalSourceURL: URL? = nil
        var originalPhotoIdentifier: String? = nil
    }
    struct Registry: Codable {
        var schemaVersion = 1
        var files: [Record] = []
    }
    let documents: URL
    let applicationSupport: URL
    let fileManager: FileManager

    init(documents: URL? = nil, applicationSupport: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.documents = documents ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.applicationSupport = applicationSupport
            ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    var registryURL: URL {
        applicationSupport.appendingPathComponent("TaptionGeneratedDocuments/registry.json")
    }

    /// Called by the producer only after publishing an app-owned working copy.
    /// Never call this for a user import, original, native document or export.
    func register(_ url: URL, kind: Kind, originalSourceURL: URL? = nil, originalPhotoIdentifier: String? = nil) throws {
        let root = documents.standardizedFileURL.path + "/"
        guard url.standardizedFileURL.path.hasPrefix(root) else { throw invalidOwnership() }
        let relative = String(url.standardizedFileURL.path.dropFirst(root.count))
        let candidate = try ownedURL(relative)
        if kind == .analysisInputCopy {
            guard originalSourceURL != nil || originalPhotoIdentifier?.isEmpty == false else { throw invalidOwnership() }
            guard originalSourceURL?.resolvingSymlinksInPath().standardizedFileURL != candidate.resolvingSymlinksInPath().standardizedFileURL else {
                throw invalidOwnership()
            }
        }
        let values = try candidate.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey])
        guard values.isRegularFile == true, let size = values.fileSize,
              let modified = values.contentModificationDate else { throw invalidOwnership() }
        var registry = try load()
        registry.files.removeAll { $0.relativePath == relative }
        registry.files.append(Record(relativePath: relative, kind: kind,
            byteCount: Int64(size), modifiedAt: modified.timeIntervalSince1970,
            fileIdentifier: try fileIdentifier(candidate), originalSourceURL: originalSourceURL,
            originalPhotoIdentifier: originalPhotoIdentifier))
        try fileManager.createDirectory(at: registryURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(registry).write(to: registryURL, options: .atomic)
    }

    func usage(preserving urls: [URL], projectURLs: [URL], workActive: Bool) throws -> TaptionTemporaryWorkspaceUsage {
        let records = try load().files
        guard !records.isEmpty else { return .empty }
        let strictReferences = workActive ? nil : try? sourceReferences(
            preserving: urls, projectURLs: projectURLs)
        return try records.reduce(.empty) { total, record in
            guard let file = try existingFile(record) else { return total }
            // A broken provider bookmark may be unrelated to one Photos-backed
            // copy yet relevant to another record. Evaluate each candidate
            // independently; unreadable documents/queues still fail closed.
            let references = strictReferences ?? (workActive ? nil : photoCopyCandidate(record, file: file)
                .flatMap { candidate in try? sourceReferences(preserving: urls,
                    projectURLs: projectURLs, photoCopyCandidate: candidate) })
            let reclaimable = references.map { !isProtected(file.url, by: $0) && file.matches && originalAvailable(for: record) } ?? false
            return total.adding(TaptionTemporaryWorkspaceUsage(byteCount: file.logical,
                fileCount: 1, allocatedByteCount: file.allocated,
                reclaimableByteCount: reclaimable ? file.allocated : 0))
        }
    }

    /// Synchronous transaction, called on the UI owner's actor while idle:
    /// reference admission and unlink have no await between them. A modified
    /// file is retained for inspection rather than silently becoming a cache.
    func clear(preserving urls: [URL], projectURLs: [URL], workActive: Bool) throws -> CleanupResult {
        let registry = try load()
        guard !registry.files.isEmpty, !workActive else { return .empty }
        let strictReferences: Result<Set<String>, Error> = Result { try sourceReferences(
            preserving: urls, projectURLs: projectURLs) }
        var removed = TaptionTemporaryWorkspaceUsage.empty
        var failed = 0
        for record in registry.files {
            let file: File?
            do { file = try existingFile(record) }
            catch { failed += 1; continue }
            guard let file, file.matches else { continue }
            let references: Set<String>
            switch strictReferences {
            case .success(let resolved): references = resolved
            case .failure(let error):
                guard let candidate = photoCopyCandidate(record, file: file) else { throw error }
                references = try sourceReferences(preserving: urls, projectURLs: projectURLs,
                    photoCopyCandidate: candidate)
            }
            guard originalAvailable(for: record),
                  !isProtected(file.url, by: references) else { continue }
            do {
                // Revalidate identity immediately before changing filesystem bytes.
                guard let current = try existingFile(record), current.matches else { continue }
                try fileManager.removeItem(at: current.url)
                removed = removed.adding(TaptionTemporaryWorkspaceUsage(byteCount: current.logical,
                    fileCount: 1, allocatedByteCount: current.allocated))
            } catch { failed += 1 }
        }
        // Receipts are intentionally retained: a partial failure is retryable,
        // and a later unrelated file at the same path must still pass identity.
        return CleanupResult(removed: removed, failedFileCount: failed)
    }

    private struct File {
        let url: URL
        let logical: Int64
        let allocated: Int64
        let matches: Bool
    }

    private func photoCopyCandidate(_ record: Record, file: File) -> URL? {
        record.kind == .analysisInputCopy && record.originalPhotoIdentifier?.isEmpty == false
            ? file.url : nil
    }

    private func existingFile(_ record: Record) throws -> File? {
        let url = try ownedURL(record.relativePath)
        do {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey,
                .totalFileAllocatedSizeKey, .contentModificationDateKey])
            guard values.isRegularFile == true else { return nil }
            let logical = Int64(values.fileSize ?? 0)
            let identity = try fileIdentifier(url)
            return File(url: url, logical: logical,
                allocated: Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0),
                matches: logical == record.byteCount
                    && abs((values.contentModificationDate?.timeIntervalSince1970 ?? 0) - record.modifiedAt) < 0.001
                    && (record.fileIdentifier == nil || record.fileIdentifier == identity))
        } catch {
            if isMissing(error) { return nil }
            throw error
        }
    }

    private func ownedURL(_ relative: String) throws -> URL {
        let parts = relative.split(separator: "/", omittingEmptySubsequences: false)
        let reserved = ["project", "WhisperModels", "SpeakerDiarizationModels", "Avatars", ".Trash"]
        guard parts.count > 1, !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }),
              !reserved.contains(String(parts[0])), !relative.contains("\\"),
              ["mp4", "mov", "m4a", "caf", "wav", "json", "tpwpeak"].contains(
                URL(fileURLWithPath: relative).pathExtension.lowercased()) else { throw invalidOwnership() }
        var current = documents
        for part in parts {
            current.appendPathComponent(String(part))
            do {
                if try current.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
                    throw invalidOwnership()
                }
            } catch {
                if !isMissing(error) { throw error }
            }
        }
        guard current.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(
            documents.resolvingSymlinksInPath().standardizedFileURL.path + "/") else { throw invalidOwnership() }
        return current
    }

    private func load() throws -> Registry {
        let data: Data
        do { data = try Data(contentsOf: registryURL) }
        catch { if isMissing(error) { return Registry() }; throw error }
        let registry = try JSONDecoder().decode(Registry.self, from: data)
        guard registry.schemaVersion == 1,
              Set(registry.files.map(\.relativePath)).count == registry.files.count else { throw invalidOwnership() }
        for record in registry.files {
            guard record.byteCount >= 0, record.modifiedAt.isFinite else { throw invalidOwnership() }
            _ = try ownedURL(record.relativePath)
        }
        return registry
    }

    private func sourceReferences(preserving urls: [URL], projectURLs: [URL],
                                  photoCopyCandidate: URL? = nil) throws -> Set<String> {
        let queueRoot = applicationSupport.appendingPathComponent("BatchCaptionQueue")
        let previousRootsURL = queueRoot.appendingPathComponent("app-document-roots.json")
        let previousRoots: [URL]
        do { previousRoots = try JSONDecoder().decode([URL].self, from: Data(contentsOf: previousRootsURL)) }
        catch { if isMissing(error) { previousRoots = [] } else { throw error } }
        func canonical(_ url: URL) -> String {
            BatchCaptionQueueDocumentLocations.currentAppDocumentsURL(for: url,
                documents: documents, knownPreviousDocuments: previousRoots)
                .resolvingSymlinksInPath().standardizedFileURL.path
        }
        var references = Set(urls.filter(\.isFileURL).map(canonical))
        var documentsToRead = Set(projectURLs.filter { $0.pathExtension.lowercased() == "fcpxml" })
        var collectionsToRead = Set(projectURLs.filter { $0.lastPathComponent == "collection.json" })
        for root in [documents, queueRoot] {
            do { _ = try fileManager.attributesOfItem(atPath: root.path) }
            catch { if isMissing(error) { continue }; throw error }
            var scanError: Error?
            guard let enumerator = fileManager.enumerator(at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [],
                errorHandler: { _, error in scanError = error; return false }) else { throw invalidOwnership() }
            for case let url as URL in enumerator {
                let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
                if values.isDirectory == true {
                    if ["WhisperModels", "SpeakerDiarizationModels", "Avatars", ".Trash"].contains(url.lastPathComponent) {
                        enumerator.skipDescendants()
                    }
                    if url.pathExtension.lowercased() == "taptionproj" { throw invalidOwnership() }
                    continue
                }
                if url.pathExtension.lowercased() == "fcpxml" { documentsToRead.insert(url) }
                if url.pathExtension.lowercased() == "aissproj" { throw invalidOwnership() }
                if url.lastPathComponent == "queue.json", root == queueRoot {
                    let job = try JSONDecoder().decode(BatchCaptionQueueJob.self, from: Data(contentsOf: url))
                    references.formUnion(try queueSourceReferences(job,
                        knownPreviousDocuments: previousRoots,
                        photoCopyCandidate: photoCopyCandidate).map(canonical))
                }
                if url.lastPathComponent == "collection.json", root == documents {
                    collectionsToRead.insert(url)
                }
            }
            if let scanError { throw scanError }
        }
        for manifest in collectionsToRead {
            let collection = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
                from: Data(contentsOf: manifest))
            references.formUnion(try queueSourceReferences(collection.queue,
                knownPreviousDocuments: previousRoots,
                photoCopyCandidate: photoCopyCandidate).map(canonical))
        }
        for document in documentsToRead {
            let data = try Data(contentsOf: document, options: .mappedIfSafe)
            guard data.count <= 16 * 1_024 * 1_024 else { throw invalidOwnership() }
            let delegate = TaptionGeneratedDocumentReferenceParser()
            let parser = XMLParser(data: data)
            parser.shouldResolveExternalEntities = false
            parser.delegate = delegate
            guard parser.parse(), delegate.isFCPXML else { throw invalidOwnership() }
            for source in delegate.sources {
                guard let url = URL(string: source, relativeTo: document.deletingLastPathComponent()), url.isFileURL else { continue }
                references.insert(canonical(url.absoluteURL))
            }
            // Fast native reopen also restores source bindings from frame and
            // asset sidecars. An empty FCPXML resource table is not proof that
            // a registered copy is unreferenced by that native project.
            let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: document)
            do { _ = try fileManager.attributesOfItem(atPath: assets.path) }
            catch { if isMissing(error) { continue }; throw error }
            var metadataError: Error?
            guard let metadata = fileManager.enumerator(at: assets,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [],
                errorHandler: { _, error in metadataError = error; return false }) else { throw invalidOwnership() }
            for case let url as URL in metadata {
                let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
                // A symlinked asset tree has unknown reference ownership.
                guard values.isSymbolicLink != true else { throw invalidOwnership() }
                guard values.isDirectory != true, url.pathExtension.lowercased() == "json" else { continue }
                // Speech units/decision traces can be tens of MB. Primary
                // source bindings live in taption-project and clip sidecars;
                // this result-only trace is not an input-media authority.
                if url.lastPathComponent == "speech-timeline-analysis.json" { continue }
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                guard data.count <= 16 * 1_024 * 1_024 else { throw invalidOwnership() }
                let object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
                references.formUnion(try metadataReferences(object, relativeTo: url.deletingLastPathComponent()).map(canonical))
            }
            if let metadataError { throw metadataError }
        }
        return references
    }

    private func queueSourceReferences(_ job: BatchCaptionQueueJob,
                                       knownPreviousDocuments: [URL],
                                       photoCopyCandidate: URL?) throws -> [URL] {
        for item in job.allItems {
            var accesses: [BatchCaptionQueueAccessReference] = []
            if case .file(let reference) = item.source { accesses.append(reference) }
            if let original = item.originalSource { accesses.append(original) }
            for access in accesses {
                let resolved: URL
                do {
                    resolved = try access.resolve()
                } catch {
                    // An app-created Photos working copy is a distinct file,
                    // not a moved provider original. A failed bookmark whose
                    // recorded location is unrelated cannot point to this
                    // candidate. Keep every other candidate fail-closed, and
                    // keep a matching/ancestor path protected even here.
                    guard let photoCopyCandidate,
                          unrelatedRecordedSource(access.url, to: photoCopyCandidate,
                              knownPreviousDocuments: knownPreviousDocuments) else { throw error }
                    continue
                }
                guard resolved.isFileURL else { throw invalidOwnership() }
            }
        }
        return BatchCaptionCollectionStore.sourceURLs(in: job,
            documents: documents, knownPreviousDocuments: knownPreviousDocuments)
    }

    private func unrelatedRecordedSource(_ stored: URL, to candidate: URL,
                                         knownPreviousDocuments: [URL]) -> Bool {
        guard stored.isFileURL else { return false }
        func canonical(_ url: URL) -> String {
            BatchCaptionQueueDocumentLocations.currentAppDocumentsURL(for: url,
                documents: documents, knownPreviousDocuments: knownPreviousDocuments)
                .resolvingSymlinksInPath().standardizedFileURL.path
        }
        let source = canonical(stored)
        let target = canonical(candidate)
        return source != target && !target.hasPrefix(source + "/") && !source.hasPrefix(target + "/")
    }

    private func metadataReferences(_ object: Any, key: String = "", relativeTo directory: URL) throws -> [URL] {
        if let dictionary = object as? [String: Any] {
            return try dictionary.flatMap { entry in
                let keyReferences = try metadataReferences(entry.key, relativeTo: directory)
                let valueKey = key.lowercased().contains("bookmark") ? key : entry.key
                return keyReferences + (try metadataReferences(entry.value, key: valueKey, relativeTo: directory))
            }
        }
        if let array = object as? [Any] {
            return try array.flatMap { try metadataReferences($0, key: key, relativeTo: directory) }
        }
        guard let value = object as? String else { return [] }
        if value.hasPrefix("file:"), let url = URL(string: value), url.isFileURL { return [url] }
        if value.hasPrefix("/") { return [URL(fileURLWithPath: value)] }
        if key.lowercased().contains("bookmark") {
            guard let data = Data(base64Encoded: value) else { throw invalidOwnership() }
            var stale = false
            let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            guard url.isFileURL else { throw invalidOwnership() }
            return [url]
        }
        if ["url", "src", "path", "sourceurl", "relativepath", "relative_path", "mediapath"].contains(key.lowercased()),
           !value.isEmpty, let url = URL(string: value, relativeTo: directory), url.isFileURL {
            return [url.absoluteURL]
        }
        return []
    }

    private func isProtected(_ url: URL, by references: Set<String>) -> Bool {
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        return references.contains { $0 == path || path.hasPrefix($0 + "/") }
    }
    private func isMissing(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain && [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(error.code)
    }
    private func fileIdentifier(_ url: URL) throws -> UInt64? {
        (try fileManager.attributesOfItem(atPath: url.path)[.systemFileNumber] as? NSNumber)?.uint64Value
    }
    private func originalAvailable(for record: Record) -> Bool {
        guard record.kind == .analysisInputCopy else { return true }
        if let original = record.originalSourceURL, original.isFileURL,
           (try? fileManager.attributesOfItem(atPath: original.path)[.type] as? FileAttributeType) == .typeRegular { return true }
        guard let identifier = record.originalPhotoIdentifier else { return false }
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { return false }
        return PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).count == 1
    }
    private func invalidOwnership() -> NSError {
        NSError(domain: "TaptionGeneratedDocumentOwnership", code: 1)
    }
}

private nonisolated final class TaptionGeneratedDocumentReferenceParser: NSObject, XMLParserDelegate {
    var sources: [String] = []
    var isFCPXML = false
    private var hasSeenRootElement = false
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String]) {
        if !hasSeenRootElement {
            hasSeenRootElement = true
            isFCPXML = elementName == "fcpxml"
        }
        if let source = attributeDict["src"] { sources.append(source) }
    }
}
