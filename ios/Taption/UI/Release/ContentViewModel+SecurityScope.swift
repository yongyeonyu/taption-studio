import Foundation

// MARK: - Security Scope & Companion Folder Extension
extension ContentViewModel {
    func replaceActiveImportSecurityScopes(with urls: [URL]) {
        clearActiveImportSecurityScopes()
        addActiveImportSecurityScopes(for: urls)
    }

    func addActiveImportSecurityScopes(for urls: [URL]) {
        var activeKeys = Set(activeImportSecurityScopedURLs.map(Self.securityScopeKey))
        for url in PairedFileResolver.securityScopeCandidates(for: urls) {
            guard activeKeys.insert(Self.securityScopeKey(for: url)).inserted else { continue }
            guard url.startAccessingSecurityScopedResource() else { continue }
            activeImportSecurityScopedURLs.append(url)
        }
    }

    func clearActiveImportSecurityScopes() {
        activeImportSecurityScopedURLs.forEach { $0.stopAccessingSecurityScopedResource() }
        activeImportSecurityScopedURLs = []
    }

    static func securityScopeKey(for url: URL) -> String {
        url.standardizedFileURL.path
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    static func securityScopeKey(forPath path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.path
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    static func fileListDescription(_ urls: [URL]) -> String {
        urls.map(\.lastPathComponent).joined(separator: ",")
    }

    static func directoryURL(from url: URL) -> URL? {
        let standardizedURL = url.standardizedFileURL
        if standardizedURL.hasDirectoryPath {
            return standardizedURL
        }
        if (try? standardizedURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return URL(fileURLWithPath: standardizedURL.path, isDirectory: true).standardizedFileURL
        }
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: standardizedURL.path, isDirectory: &isDirectory),
           isDirectory.boolValue {
            return URL(fileURLWithPath: standardizedURL.path, isDirectory: true).standardizedFileURL
        }
        return nil
    }

    func accessBridgeURL(for url: URL) -> URL? {
        let fileKey = PairedFileResolver.normalizedFileKey(for: url)
        if let bridgeURL = importAccessBridgeURLByFileKey[fileKey] {
            return bridgeURL
        }

        let fallbackBridgeURL = (activeImportSecurityScopedURLs + [selectedVideoURL, selectedSrtURL].compactMap { $0 })
            .first { candidateURL in
                PairedFileResolver.normalizedFileKey(for: candidateURL) != fileKey &&
                PairedFileResolver.isVideoFile(candidateURL) &&
                baseName(for: candidateURL) == baseName(for: url)
            }
        if let fallbackBridgeURL {
            importAccessBridgeURLByFileKey[fileKey] = fallbackBridgeURL
        }
        return fallbackBridgeURL
    }

    func companionFolderCandidateURL(
        for subtitleURL: URL,
        preferredFolderPath: String? = nil
    ) -> URL? {
        let normalizedPreferredFolderPath = preferredFolderPath.map(Self.securityScopeKey(forPath:))
        var folderURLs = activeCompanionFolderAccesses.map(\.url) +
            activeImportSecurityScopedURLs.compactMap(Self.directoryURL(from:))
        if let normalizedPreferredFolderPath,
           let preferredIndex = folderURLs.firstIndex(where: {
               Self.securityScopeKey(for: $0) == normalizedPreferredFolderPath
           }) {
            let preferredFolderURL = folderURLs.remove(at: preferredIndex)
            folderURLs.insert(preferredFolderURL, at: 0)
        }

        let subtitleFilenameKey = Self.bridgedFilenameKey(for: subtitleURL)
        var visitedFolderKeys = Set<String>()
        for folderURL in folderURLs {
            let folderKey = Self.securityScopeKey(for: folderURL)
            guard visitedFolderKeys.insert(folderKey).inserted else { continue }

            let directCandidateURL = folderURL.appendingPathComponent(
                subtitleURL.lastPathComponent,
                isDirectory: false
            )
            if FileManager.default.fileExists(atPath: directCandidateURL.path) {
                return directCandidateURL
            }

            let directoryCandidates = (try? FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
            if let matchedCandidateURL = directoryCandidates.first(where: {
                Self.bridgedFilenameKey(for: $0) == subtitleFilenameKey
            }) {
                return matchedCandidateURL
            }
        }

        return nil
    }

    func isPermissionDeniedError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain,
           nsError.code == CocoaError.fileReadNoPermission.rawValue {
            return true
        }

        let normalizedDescription = nsError.localizedDescription
            .precomposedStringWithCanonicalMapping
            .lowercased()
        return normalizedDescription.contains("don't have permission") ||
            normalizedDescription.contains("do not have permission") ||
            normalizedDescription.contains("permission")
    }

    func prepareCompanionFolderFallbackIfNeeded(for url: URL, error: Error) -> Bool {
        guard isPermissionDeniedError(error),
              PairedFileResolver.isSRTFile(url),
              let bridgeURL = accessBridgeURL(for: url),
              PairedFileResolver.isVideoFile(bridgeURL) else {
            return false
        }

        companionImportSession.requestFolderAccess(for: PendingCompanionFolderImport(
            subtitleURL: url,
            bridgeURL: bridgeURL
        ))
        statusMessage = AppUIStrings.matchingSubtitleFolderAccessMessage(url.lastPathComponent)
        logAutomation(
            "companion_folder_access_requested",
            fields: [
                "subtitle_filename": .string(AutomationLogger.pathTail(url)),
                "bridge_filename": .string(AutomationLogger.pathTail(bridgeURL)),
                "reason": .string("permission_denied"),
                "status": .string("requested")
            ]
        )
        presentCompanionAccessPicker()
        return true
    }

    func presentCompanionAccessPicker() {
        let requestID = UUID()
        companionImportSession.beginPickerRequest(requestID)
        importPickerMode = .companionFolder
        isImportPickerPresented = false
        isCompanionAccessPickerPresented = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self, requestID] in
            Task { @MainActor in
                guard let self,
                      self.companionImportSession.pickerRequestID == requestID,
                      self.companionImportSession.pendingImport != nil,
                      self.importPickerMode == .companionFolder else {
                    return
                }
                self.isCompanionAccessPickerPresented = true
                self.logAutomation(
                    "companion_access_picker_presented",
                    fields: [
                        "initial_directory": .string(
                            self.companionAccessInitialDirectoryURL.map(AutomationLogger.pathTail) ?? ""
                        ),
                        "status": .string("presented")
                    ]
                )
            }
        }
    }

    func matchingPendingSubtitleAccessURL(
        _ accessURL: URL,
        pendingImport: PendingCompanionFolderImport
    ) -> URL? {
        guard PairedFileResolver.isSRTFile(accessURL) else { return nil }
        let selectedSubtitleKey = Self.bridgedFilenameKey(for: accessURL)
        let pendingSubtitleKey = Self.bridgedFilenameKey(for: pendingImport.subtitleURL)
        guard selectedSubtitleKey == pendingSubtitleKey ||
              baseName(for: accessURL) == baseName(for: pendingImport.subtitleURL) ||
              baseName(for: accessURL) == baseName(for: pendingImport.bridgeURL) else {
            return nil
        }
        return accessURL
    }

    func clearCompanionFolderImportState(resetImportPickerMode: Bool = false) {
        companionImportSession.clear()
        isCompanionAccessPickerPresented = false
        if resetImportPickerMode {
            importPickerMode = .files
        }
    }

    func reacquireSelectedFileSecurityScopes() {
        let selectedURLs = [
            selectedVideoURL,
            selectedSrtURL,
            loadedAISSProjectURL,
            projectEditableFinalTrackURL
        ].compactMap { $0 }
        guard !selectedURLs.isEmpty else { return }
        replaceActiveImportSecurityScopes(with: selectedURLs)
    }

    func persistGrantedCompanionFolders(for urls: [URL]) {
        let directoryURLs = (urls + activeImportSecurityScopedURLs)
            .map { Self.directoryURL(from: $0) ?? $0.deletingLastPathComponent().standardizedFileURL }
        guard !directoryURLs.isEmpty else { return }

        var recordedKeys = Set<String>()
        directoryURLs.forEach { url in
            let key = Self.securityScopeKey(for: url)
            guard recordedKeys.insert(key).inserted else { return }
            _ = companionFolderAccessStore.recordFolder(url: url)
        }
    }

    func reacquireCompanionFolderSecurityScopes() {
        clearActiveCompanionFolderSecurityScopes()
        activeCompanionFolderAccesses = companionFolderAccessStore.resolvedAccesses()
    }

    func clearActiveCompanionFolderSecurityScopes() {
        activeCompanionFolderAccesses.forEach { $0.stopAccessingIfNeeded() }
        activeCompanionFolderAccesses = []
    }
}
