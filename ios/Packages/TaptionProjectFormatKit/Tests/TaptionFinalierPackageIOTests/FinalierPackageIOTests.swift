import Foundation
import Synchronization
import Testing
import TaptionFinalierPackageIO
import TaptionProjectFormatKit

final class Counter: @unchecked Sendable {
    private let value = Mutex(0)
    func next() -> Int { value.withLock { $0 += 1; return $0 } }
}

private func makeBlobSource(in scratch: Scratch, bytes: Int, name: String = "blob-source.bin") throws -> URL {
    let url = scratch.root.appendingPathComponent(name)
    var data = Data(count: bytes)
    for index in 0..<bytes { data[index] = UInt8(truncatingIfNeeded: index &* 31 &+ index >> 8) }
    try data.write(to: url)
    return url
}

// MARK: - Publish

@Test func completePublishCreatesImmutableLinkedGenerations() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let packageURL = scratch.url("Demo.finalier")
    let (package, first) = try FinalierPackage.create(
        at: packageURL, input: makeInput("one", blobs: [dataBlob("vad", "vad-bytes")])
    )
    #expect(first.generation.sequence == 1)
    #expect(first.generation.parentGenerationIDs.isEmpty)
    #expect(package.url == packageURL)

    let second = try package.publish(makeInput("two", blobs: [dataBlob("vad", "vad-bytes"), dataBlob("speaker", "spk")]))
    #expect(second.generation.sequence == 2)
    #expect(second.generation.parentGenerationIDs == [first.generation.generationID])
    #expect(second.maintenanceFailure == nil)

    let opened = try package.open(verifyBlobHashes: true)
    #expect(opened.head.generation == second.generation)
    #expect(opened.head.document == makeDocument("two"))
    #expect(opened.conflictHeads.isEmpty && opened.quarantined.isEmpty)
    #expect(try generationNames(package).count == 2)
    #expect(entries(package.url.appendingPathComponent(".staging")).isEmpty)
    #expect(entries(package.url).sorted() == [".staging", "Blobs", "Generations", "Quarantine", "package.json"])
    let ref = try #require(opened.head.generation.blobs.first { $0.role == "speaker" })
    #expect(try package.readBlob(ref) == Data("spk".utf8))
    #expect(blobFiles(package).sorted() == [sha("spk"), sha("vad-bytes")].sorted())
    // Open is read-only for a healthy package.
    let before = try snapshot(package.url)
    _ = try package.open()
    #expect(try snapshot(package.url) == before)
    // Package manifest is write-once: identity survives every publish.
    #expect(try package.readManifest() == opened.manifest)
}

@Test func createRefusesExistingDestinationAndCancelledCreateLeavesNothing() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let packageURL = scratch.url("Demo.finalier")
    _ = try FinalierPackage.create(at: packageURL, input: makeInput("one"))
    #expect(throws: FinalierPackageError.destinationExists(packageURL)) {
        try FinalierPackage.create(at: packageURL, input: makeInput("again"))
    }
    let other = scratch.url("Other.finalier")
    let fs = FaultFileSystem()
    #expect(throws: FinalierPackageError.cancelled) {
        try FinalierPackage.create(
            at: other, input: makeInput("x"), environment: makeEnvironment(fs),
            isCancelled: { fs.log.contains { $0.hasPrefix("synchronize generation.json") } }
        )
    }
    #expect(!FileManager.default.fileExists(atPath: other.path))
    #expect(entries(scratch.root) == ["Demo.finalier"])
}

@Test func killAtEveryPublishStepLeavesAReadableGeneration() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let baselineURL = scratch.url("base.finalier")
    let (_, first) = try FinalierPackage.create(
        at: baselineURL, input: makeInput("one", blobs: [dataBlob("vad", "blob-one")])
    )
    let firstSnapshot = try snapshot(first.directoryURL)
    let source = try makeBlobSource(in: scratch, bytes: 300_000)
    let input = makeInput("two", blobs: [
        dataBlob("vad", "blob-one"), dataBlob("avatar", "blob-two"),
        FinalierBlobInput(role: "audio", source: .file(source)),
    ])

    var killedBeforeCommit = 0, killedAfterCommit = 0, plans = 0
    for afterEffect in [false, true] {
        var step = 1
        while true {
            let target = scratch.url("run-\(afterEffect)-\(step).finalier")
            try FileManager.default.copyItem(at: baselineURL, to: target)
            let fs = FaultFileSystem(plan: afterEffect ? .crashAfter(step) : .crashBefore(step))
            let package = FinalierPackage(url: target, environment: makeEnvironment(fs))
            let outcome = Result { try package.publish(input) }
            if case .failure(let error) = outcome { #expect(error is InjectedCrash) }
            if !fs.crashed {
                #expect((try? outcome.get()) != nil, "an uncrashed run must publish")
                break
            }
            plans += 1

            // New process, clean file system: whatever the kill left must open.
            let reopened = try FinalierPackage(url: target).open(verifyBlobHashes: true)
            #expect(reopened.conflictHeads.isEmpty)
            if fs.commitDone {
                killedAfterCommit += 1
                #expect(reopened.head.generation.sequence == 2)
                #expect(reopened.head.document == makeDocument("two"))
                #expect(try generationNames(package).count == 2)
            } else {
                killedBeforeCommit += 1
                #expect(reopened.head.generation == first.generation, "step \(step) afterEffect=\(afterEffect)")
                #expect(reopened.head.document == makeDocument("one"))
                #expect(try generationNames(package).count == 1)
            }
            // The previous generation is byte-identical.
            #expect(try snapshot(target.appendingPathComponent("Generations/\(first.generation.directoryName)")) == firstSnapshot)
            // And the package stays writable.
            let again = try FinalierPackage(url: target).publish(makeInput("three"))
            #expect(again.generation.sequence == (fs.commitDone ? 3 : 2))
            step += 1
        }
    }
    #expect(plans > 40, "fault matrix too small: \(plans)")
    #expect(killedBeforeCommit > 20 && killedAfterCommit > 0)
}

@Test func writeAndIOFailuresAtEveryOperationKeepThePreviousGeneration() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let baselineURL = scratch.url("base.finalier")
    let (_, first) = try FinalierPackage.create(
        at: baselineURL, input: makeInput("one", blobs: [dataBlob("vad", "blob-one")])
    )
    let source = try makeBlobSource(in: scratch, bytes: 100_000)
    let input = makeInput("two", blobs: [
        dataBlob("vad", "blob-one"), dataBlob("avatar", "blob-two"),
        FinalierBlobInput(role: "audio", source: .file(source)),
    ])
    let ops: [(FileOp, POSIXErrorCode)] = [
        (.writeFile, .ENOSPC), (.copyFile, .ENOSPC), (.synchronize, .EIO), (.moveItem, .EIO),
        (.readFile, .EIO), (.hashFile, .EIO), (.createDirectory, .EIO), (.attributes, .EIO),
        (.setModificationDate, .EIO), (.contents, .EIO), (.removeItem, .EIO),
    ]
    var injected = 0
    for (op, code) in ops {
        var occurrence = 1
        while true {
            let target = scratch.url("fail-\(op.rawValue)-\(occurrence).finalier")
            try FileManager.default.copyItem(at: baselineURL, to: target)
            let fs = FaultFileSystem(plan: .fail(op: op, occurrence: occurrence, errno: code))
            let package = FinalierPackage(url: target, environment: makeEnvironment(fs))
            let outcome = Result { try package.publish(input) }
            if fs.occurrences(op) < occurrence {
                #expect((try? outcome.get()) != nil, "no fault reached; publish must succeed")
                break
            }
            injected += 1
            let reopened = try FinalierPackage(url: target).open(verifyBlobHashes: true)
            switch outcome {
            case .failure(let error):
                #expect((error as? POSIXError)?.code == code, "\(op) #\(occurrence): \(error)")
                #expect(reopened.head.generation == first.generation)
                #expect(try generationNames(package).count == 1)
                if op != .removeItem {
                    #expect(entries(target.appendingPathComponent(".staging")).isEmpty, "\(op) #\(occurrence)")
                }
            case .success(let result):
                // Only a post-commit fault (prune/GC or best-effort sync) may be survived.
                #expect(fs.commitDone, "\(op) #\(occurrence)")
                #expect(reopened.head.generation == result.generation)
            }
            occurrence += 1
        }
    }
    #expect(injected > 40, "fault matrix too small: \(injected)")
}

@Test func lowStorageFailsBeforeAnyWrite() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let (package, first) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
    let before = try snapshot(package.url)
    let fs = FaultFileSystem()
    fs.setCapacity(1_000_000)
    let constrained = FinalierPackage(url: package.url, environment: makeEnvironment(fs))
    let big = try makeBlobSource(in: scratch, bytes: 2_000_000)
    let input = makeInput("two", blobs: [FinalierBlobInput(role: "audio", source: .file(big))])
    do {
        _ = try constrained.publish(input)
        Issue.record("publish must fail with insufficientStorage")
    } catch FinalierPackageError.insufficientStorage(let required, let available) {
        #expect(required >= Int64(2_000_000 * 1.25) + 32 * 1_048_576)
        #expect(available == 1_000_000)
    }
    #expect(fs.log.allSatisfy { !$0.hasPrefix("writeFile") && !$0.hasPrefix("copyFile") && !$0.hasPrefix("moveItem") })
    #expect(try snapshot(package.url) == before)
    #expect(try package.open().head.generation == first.generation)
    // Control: with enough space the same input publishes.
    fs.setCapacity(10_000_000_000)
    #expect(try constrained.publish(input).generation.sequence == 2)
}

@Test func cancellationHonouredOnlyBeforeCommit() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let (package, first) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
    let beforeFS = FaultFileSystem()
    let cancellable = FinalierPackage(url: package.url, environment: makeEnvironment(beforeFS))
    #expect(throws: FinalierPackageError.cancelled) {
        try cancellable.publish(makeInput("two"), isCancelled: {
            beforeFS.log.contains { $0.hasPrefix("synchronize generation.json") }
        })
    }
    #expect(try package.open().head.generation == first.generation)
    #expect(entries(package.url.appendingPathComponent(".staging")).isEmpty)
    #expect(try generationNames(package).count == 1)

    let afterFS = FaultFileSystem()
    let late = FinalierPackage(url: package.url, environment: makeEnvironment(afterFS))
    let result = try late.publish(makeInput("two"), isCancelled: { afterFS.commitDone })
    #expect(try package.open().head.generation == result.generation)
}

// MARK: - Recovery

private enum Damage: CaseIterable {
    case flipByte, deleteTimeline, truncateSettings, deleteLedger, garbageLedger
    case ledgerRootHashFlip, missingBlob, zeroLengthSubtitles
}

private func damage(_ kind: Damage, generation: TaptionFinalierGeneration, in package: FinalierPackage) throws {
    let directory = package.url.appendingPathComponent("Generations/\(generation.directoryName)")
    func file(_ name: String) -> URL { directory.appendingPathComponent(name) }
    switch kind {
    case .flipByte:
        var data = try Data(contentsOf: file("subtitles.json"))
        data[data.startIndex + 3] ^= 0x01  // same size, different byte
        try data.write(to: file("subtitles.json"))
    case .deleteTimeline:
        try FileManager.default.removeItem(at: file("timeline.json"))
    case .truncateSettings:
        let data = try Data(contentsOf: file("settings.json"))
        try data.dropLast(2).write(to: file("settings.json"))
    case .deleteLedger:
        try FileManager.default.removeItem(at: file("generation.json"))
    case .garbageLedger:
        try Data("\u{0}\u{1}garbage".utf8).write(to: file("generation.json"))
    case .ledgerRootHashFlip:
        let text = try String(contentsOf: file("generation.json"), encoding: .utf8)
        try text.replacingOccurrences(of: generation.rootHash, with: String(repeating: "0", count: 64))
            .write(to: file("generation.json"), atomically: false, encoding: .utf8)
    case .missingBlob:
        let ref = try #require(generation.blobs.first { $0.role == "only-two" })
        try FileManager.default.removeItem(at: package.blobURL(sha256: ref.sha256))
    case .zeroLengthSubtitles:
        try Data().write(to: file("subtitles.json"))
    }
}

@Test func corruptNewestGenerationIsQuarantinedAndPreviousOpens() throws {
    for kind in Damage.allCases {
        let scratch = try Scratch(); defer { scratch.cleanup() }
        let (package, first) = try FinalierPackage.create(
            at: scratch.url("Demo.finalier"), input: makeInput("one", blobs: [dataBlob("vad", "shared")])
        )
        let second = try package.publish(makeInput("two", blobs: [dataBlob("vad", "shared"), dataBlob("only-two", "only-two")]))
        let beforeDamage = try package.open()
        #expect(beforeDamage.head.generation == second.generation, "control: undamaged opens newest")

        try damage(kind, generation: second.generation, in: package)
        let opened = try package.open()
        #expect(opened.head.generation == first.generation, "\(kind)")
        #expect(opened.head.document == makeDocument("one"))
        #expect(opened.quarantined.count == 1, "\(kind)")
        #expect(opened.quarantined.first?.directoryName == second.generation.directoryName)
        #expect(entries(package.url.appendingPathComponent("Quarantine")) == [second.generation.directoryName])
        #expect(try generationNames(package) == [first.generation.directoryName])

        // Reported once; the sequence number is never reused.
        #expect(try package.open().quarantined.isEmpty)
        let third = try package.publish(makeInput("three"))
        #expect(third.generation.sequence == 3)
        #expect(third.generation.parentGenerationIDs == [first.generation.generationID])
    }
}

@Test func zeroValidGenerationsNamesQuarantine() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let (package, first) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
    try damage(.flipByte, generation: first.generation, in: package)
    do {
        _ = try package.open()
        Issue.record("must not open")
    } catch FinalierPackageError.noValidGeneration(let quarantine) {
        #expect(quarantine == package.url.appendingPathComponent("Quarantine"))
        #expect(entries(package.url.appendingPathComponent("Quarantine")).count == 1)
    }
}

@Test func discriminatingNegativeControlCorruptedGenerationMustFailValidation() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let (package, first) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
    let directory = package.url.appendingPathComponent("Generations/\(first.generation.directoryName)")
    // Positive control: untouched generation validates (size, hash, blobs).
    #expect(try package.open(verifyBlobHashes: true).head.generation == first.generation)
    // Corrupt exactly one byte, keeping the size: validation MUST reject it.
    let url = directory.appendingPathComponent("timeline.json")
    var data = try Data(contentsOf: url)
    data[data.startIndex + 2] = data[data.startIndex + 2] == 0x41 ? 0x42 : 0x41
    try data.write(to: url)
    #expect(throws: FinalierPackageError.self) { try package.open() }
}

@Test func unsupportedNewerSchemaIsRejectedWithoutAnyModification() throws {
    for target in ["package", "generation"] {
        let scratch = try Scratch(); defer { scratch.cleanup() }
        let (package, _) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
        let second = try package.publish(makeInput("two"))
        if target == "package" {
            let text = #"{"format":"finalier.project","formatVersion":2,"minReaderVersion":2,"projectID":"?","future":true}"#
            try Data(text.utf8).write(to: package.url.appendingPathComponent("package.json"))
        } else {
            let ledger = package.url.appendingPathComponent("Generations/\(second.generation.directoryName)/generation.json")
            let text = #"{"format":"finalier.generation","formatVersion":2,"minReaderVersion":2,"unknownShape":[1,2]}"#
            try Data(text.utf8).write(to: ledger)
        }
        let before = try snapshot(package.url)
        let expected = FinalierPackageError.newerFormat(found: 2, supported: 1)
        #expect(throws: expected) { try package.open() }
        #expect(throws: expected) { try package.publish(makeInput("three")) }
        #expect(throws: expected) { try package.maintain() }
        #expect(throws: expected) { try package.retireConflictHead(UUID()) }
        #expect(try snapshot(package.url) == before, "\(target): newer schema must not alter anything")
        #expect(entries(package.url.appendingPathComponent("Quarantine")).isEmpty)
    }
}

@Test func notDownloadedItemsAreRetriableNotCorrupt() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let (package, _) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
    let second = try package.publish(makeInput("two"))
    let before = try snapshot(package.url)
    let fs = FaultFileSystem()
    fs.setNotDownloaded(suffixes: ["\(second.generation.directoryName)/subtitles.json"])
    let partial = FinalierPackage(url: package.url, environment: makeEnvironment(fs))
    do {
        _ = try partial.open()
        Issue.record("must be unavailable")
    } catch FinalierPackageError.unavailable(let names) {
        #expect(names == [second.generation.directoryName])
    }
    #expect(throws: FinalierPackageError.self) { try partial.publish(makeInput("three")) }
    #expect(try snapshot(package.url) == before)
    // The newest head is not silently skipped; once downloaded it opens normally.
    fs.setNotDownloaded(suffixes: [])
    #expect(try partial.open().head.generation == second.generation)

    // A head directory that has not arrived yet simply leaves the older one open.
    let arrived = scratch.url("Arrived.finalier")
    try FileManager.default.copyItem(at: package.url, to: arrived)
    try FileManager.default.removeItem(at: arrived.appendingPathComponent("Generations/\(second.generation.directoryName)"))
    #expect(try FinalierPackage(url: arrived).open().head.generation.sequence == 1)
}

// RV-A A1: a dataless iCloud item is listed only as `.<name>.icloud`. It is
// "not yet downloaded" (retriable), never "missing" (corrupt), so the head is
// neither skipped nor moved to Quarantine.
@Test func icloudPlaceholderFilesAreNotDownloadedAndNeverQuarantined() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let (package, first) = try FinalierPackage.create(
        at: scratch.url("Demo.finalier"), input: makeInput("one", blobs: [dataBlob("vad", "shared")])
    )
    let second = try package.publish(makeInput("two", blobs: [dataBlob("vad", "shared"), dataBlob("only-two", "two")]))
    let directory = package.url.appendingPathComponent("Generations/\(second.generation.directoryName)")
    let ledger = directory.appendingPathComponent("generation.json")
    let placeholder = directory.appendingPathComponent(".generation.json.icloud")
    try FileManager.default.moveItem(at: ledger, to: placeholder)
    let before = try snapshot(package.url)

    #expect(FinalierLocalFileSystem().availability(at: ledger) == .notDownloaded)
    do {
        _ = try package.open()
        Issue.record("must be unavailable, not quarantined")
    } catch FinalierPackageError.unavailable(let names) {
        #expect(names == [second.generation.directoryName])
    }
    #expect(entries(package.url.appendingPathComponent("Quarantine")).isEmpty)
    #expect(throws: FinalierPackageError.self) { try package.publish(makeInput("three")) }
    #expect(try snapshot(package.url) == before)

    // A placeholder blob of the head behaves the same way.
    try FileManager.default.moveItem(at: placeholder, to: ledger)
    let blob = try #require(second.generation.blobs.first { $0.role == "only-two" })
    let blobURL = package.blobURL(sha256: blob.sha256)
    let blobPlaceholder = blobURL.deletingLastPathComponent().appendingPathComponent(".\(blob.sha256).icloud")
    try FileManager.default.moveItem(at: blobURL, to: blobPlaceholder)
    #expect(throws: FinalierPackageError.unavailable([second.generation.directoryName])) { try package.open() }
    #expect(entries(package.url.appendingPathComponent("Quarantine")).isEmpty)
    try FileManager.default.moveItem(at: blobPlaceholder, to: blobURL)
    #expect(try package.open().head.generation == second.generation)

    // Every generation still arriving is `unavailable`, never `noValidGeneration`.
    let firstLedger = package.url.appendingPathComponent("Generations/\(first.generation.directoryName)/generation.json")
    try FileManager.default.moveItem(at: firstLedger, to: firstLedger.deletingLastPathComponent().appendingPathComponent(".generation.json.icloud"))
    try FileManager.default.moveItem(at: ledger, to: placeholder)
    #expect(throws: FinalierPackageError.unavailable([second.generation.directoryName, first.generation.directoryName])) {
        try package.open()
    }
    #expect(try generationNames(package) == [first.generation.directoryName, second.generation.directoryName].sorted())

    // Negative control: a ledger that is really gone (no placeholder) is invalid.
    try FileManager.default.removeItem(at: placeholder)
    try FileManager.default.moveItem(at: firstLedger.deletingLastPathComponent().appendingPathComponent(".generation.json.icloud"), to: firstLedger)
    let opened = try package.open()
    #expect(opened.head.generation == first.generation)
    #expect(opened.quarantined.map(\.directoryName) == [second.generation.directoryName])
}

// RV-A A6: when the newer corrupt generation cannot be moved (read-only
// location), the previous valid generation still opens and the failure is
// reported instead of failing the open.
@Test func aFailedQuarantineMoveStillOpensThePreviousValidGeneration() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let (package, first) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
    let second = try package.publish(makeInput("two"))
    try damage(.flipByte, generation: second.generation, in: package)
    let fs = FaultFileSystem(plan: .fail(op: .moveItem, occurrence: 1, errno: .EROFS))
    let readOnly = FinalierPackage(url: package.url, environment: makeEnvironment(fs))
    let opened = try readOnly.open()
    #expect(opened.head.generation == first.generation)
    #expect(opened.head.document == makeDocument("one"))
    #expect(opened.quarantined.isEmpty)
    #expect(opened.quarantineFailed == [second.generation.directoryName])
    #expect(fs.occurrences(.moveItem) == 1)
    #expect(try generationNames(package) == [first.generation.directoryName, second.generation.directoryName].sorted())
    #expect(entries(package.url.appendingPathComponent("Quarantine")).isEmpty)
    // A writable open afterwards quarantines it as usual.
    #expect(try package.open().quarantined.map(\.directoryName) == [second.generation.directoryName])
}

// MARK: - Sibling heads

private func mergeGeneration(_ generation: TaptionFinalierGeneration, from source: FinalierPackage, into destination: FinalierPackage) throws {
    try FileManager.default.copyItem(
        at: source.url.appendingPathComponent("Generations/\(generation.directoryName)"),
        to: destination.url.appendingPathComponent("Generations/\(generation.directoryName)")
    )
    for ref in generation.blobs where !FileManager.default.fileExists(atPath: destination.blobURL(sha256: ref.sha256).path) {
        let target = destination.blobURL(sha256: ref.sha256)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source.blobURL(sha256: ref.sha256), to: target)
    }
}

@Test func siblingHeadsAreReportedAndNeverMergedOrPrunedSilently() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let base = Date()
    let clock = TestClock(base)
    let env = makeEnvironment(clock: clock)
    let (deviceA, first) = try FinalierPackage.create(at: scratch.url("A.finalier"), input: makeInput("one"), environment: env)
    try FileManager.default.copyItem(at: deviceA.url, to: scratch.url("B.finalier"))
    try FileManager.default.copyItem(at: deviceA.url, to: scratch.url("C.finalier"))
    let deviceB = FinalierPackage(url: scratch.url("B.finalier"), environment: env)
    let deviceC = FinalierPackage(url: scratch.url("C.finalier"), environment: env)

    clock.set(base.addingTimeInterval(10))
    let fromA = try deviceA.publish(makeInput("fromA", blobs: [dataBlob("x", "a-blob")]))
    clock.set(base.addingTimeInterval(30))
    let fromB = try deviceB.publish(makeInput("fromB", blobs: [dataBlob("x", "b-blob")]))
    clock.set(base.addingTimeInterval(20))
    let fromC = try deviceC.publish(makeInput("fromC", blobs: [dataBlob("x", "c-blob")]))
    #expect([fromA, fromB, fromC].allSatisfy { $0.generation.parentGenerationIDs == [first.generation.generationID] })

    try mergeGeneration(fromB.generation, from: deviceB, into: deviceA)
    try mergeGeneration(fromC.generation, from: deviceC, into: deviceA)

    let opened = try deviceA.open()
    #expect(opened.head.generation.generationID == fromB.generation.generationID, "newer savedAt wins")
    #expect(Set(opened.conflictHeads.map(\.generationID)) == [fromA.generation.generationID, fromC.generation.generationID])
    #expect(opened.conflictHeads.map(\.generationID) == [fromC.generation.generationID, fromA.generation.generationID])
    #expect(try generationNames(deviceA).count == 4)

    // Maintenance and further saves keep every sibling head; nothing is merged.
    clock.set(base.addingTimeInterval(100))
    #expect(try deviceA.maintain().removedGenerationIDs.isEmpty)
    var last = fromB.generation
    for index in 0..<4 {
        let result = try deviceA.publish(makeInput("next-\(index)"))
        #expect(result.conflictHeads.count == 2)
        last = result.generation
    }
    let later = try deviceA.open()
    #expect(later.head.generation == last)
    #expect(later.conflictHeads.count == 2)
    let names = try generationNames(deviceA)
    #expect(names.contains(fromA.generation.directoryName) && names.contains(fromC.generation.directoryName))
    #expect(blobFiles(deviceA).contains(sha("a-blob")) && blobFiles(deviceA).contains(sha("c-blob")))
    #expect(later.head.document.timeline != makeDocument("fromA").timeline)

    // Only an explicit user decision retires a sibling, and it goes to Quarantine.
    let record = try deviceA.retireConflictHead(fromA.generation.generationID)
    #expect(FileManager.default.fileExists(atPath: record.quarantineURL.path))
    #expect(try deviceA.open().conflictHeads.map(\.generationID) == [fromC.generation.generationID])
    #expect(throws: FinalierPackageError.conflictHeadNotFound(last.generationID)) {
        try deviceA.retireConflictHead(last.generationID)
    }
}

// MARK: - Retention and GC

@Test func retentionKeepsHeadPlusTwoAncestorsAndSharedBlobsSurvive() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let clock = TestClock()
    let env = makeEnvironment(clock: clock)
    let (package, first) = try FinalierPackage.create(
        at: scratch.url("Demo.finalier"),
        input: makeInput("g1", blobs: [dataBlob("shared", "S"), dataBlob("unique", "U1")]), environment: env
    )
    var results = [first]
    for index in 2...5 {
        results.append(try package.publish(
            makeInput("g\(index)", blobs: [dataBlob("shared", "S"), dataBlob("unique", "U\(index)")])
        ))
    }
    let names = try generationNames(package)
    #expect(names == results.suffix(3).map(\.generation.directoryName).sorted())
    #expect(Set(results.dropLast(3).flatMap { [$0.generation.generationID] })
        .isDisjoint(with: try package.open().head.generation.parentGenerationIDs))
    // Pruned generations' blobs are unreferenced but still inside the grace period.
    #expect(Set(blobFiles(package)) == Set(["S", "U1", "U2", "U3", "U4", "U5"].map(sha)))

    clock.advance(by: 23 * 3600)
    #expect(try package.maintain().removedBlobSHA256.isEmpty)
    clock.advance(by: 2 * 3600)
    let swept = try package.maintain()
    #expect(Set(swept.removedBlobSHA256) == Set(["U1", "U2"].map(sha)))
    #expect(Set(blobFiles(package)) == Set(["S", "U3", "U4", "U5"].map(sha)))
    #expect(try package.open(verifyBlobHashes: true).head.generation == results.last?.generation)
}

@Test func blobAndStagingGarbageCollectionRespectsTheGracePeriod() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let clock = TestClock()
    let env = makeEnvironment(clock: clock)
    let (package, _) = try FinalierPackage.create(
        at: scratch.url("Demo.finalier"), input: makeInput("g1", blobs: [dataBlob("kept", "kept")]), environment: env
    )
    // An orphan blob (e.g. from a crashed publish) and two staging leftovers.
    let orphan = package.blobURL(sha256: sha("orphan"))
    try FileManager.default.createDirectory(at: orphan.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("orphan".utf8).write(to: orphan)
    let staging = package.url.appendingPathComponent(".staging")
    let staleStaging = staging.appendingPathComponent("stale-\(UUID().uuidString)")
    let freshStaging = staging.appendingPathComponent("fresh-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: staleStaging, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: freshStaging, withIntermediateDirectories: true)
    try FileManager.default.setAttributes([.modificationDate: clock.now.addingTimeInterval(-30 * 3600)], ofItemAtPath: staleStaging.path)

    var report = try package.maintain()
    #expect(report.removedBlobSHA256.isEmpty, "orphan is younger than 24h")
    #expect(FileManager.default.fileExists(atPath: orphan.path))
    #expect(report.removedStagingEntries == [staleStaging.lastPathComponent])
    #expect(FileManager.default.fileExists(atPath: freshStaging.path))

    clock.advance(by: 23 * 3600 + 1800)
    report = try package.maintain()
    #expect(report.removedBlobSHA256.isEmpty && FileManager.default.fileExists(atPath: orphan.path))

    clock.advance(by: 3600)  // 24.5 h
    report = try package.maintain()
    #expect(report.removedBlobSHA256 == [sha("orphan")])
    #expect(!FileManager.default.fileExists(atPath: orphan.path))
    #expect(report.removedStagingEntries == [freshStaging.lastPathComponent])
    // Referenced blobs are never collected, however old.
    clock.advance(by: 90 * 24 * 3600)
    _ = try package.maintain()
    #expect(blobFiles(package) == [sha("kept")])
    #expect(try package.open(verifyBlobHashes: true).head.document == makeDocument("g1"))
}

// MARK: - Managed media and derived caches

@Test func managedMediaIsCopiedVerifiedAndExcludedFromSync() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let source = try makeBlobSource(in: scratch, bytes: 3_000_000, name: "clip.mov")
    let original = try Data(contentsOf: source)
    let (package, _) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
    let mediaID = UUID()
    let record = try package.addManagedMedia(
        FinalierManagedMediaRequest(
            sourceURL: source, mediaID: mediaID, originBookmark: Data([7, 7]),
            lastKnownPath: source.path, durationFrames: 720, fpsNumerator: 24000, fpsDenominator: 1001
        )
    )
    try record.validate()
    let managedURL = try package.managedMediaURL(for: record)
    #expect(managedURL.path.hasSuffix("Media/\(mediaID.uuidString.lowercased())/clip.mov"))
    #expect(try Data(contentsOf: managedURL) == original)
    #expect(try Data(contentsOf: source) == original, "original untouched")
    #expect(record.mode == .managed && record.originBookmark == Data([7, 7]) && record.bookmark == nil)
    let sample = TaptionFinalierMediaFingerprint.sampleLength
    #expect(record.fingerprint == TaptionFinalierMediaFingerprint(
        byteSize: 3_000_000, head: original.prefix(sample), tail: original.suffix(sample)
    ))
    let fs = FinalierLocalFileSystem()
    #expect(fs.isExcludedFromSync(at: managedURL))
    #expect(fs.isExcludedFromSync(at: managedURL.deletingLastPathComponent()))
    #expect(fs.isExcludedFromSync(at: package.url.appendingPathComponent("Media")))
    // Control: synced content is not excluded.
    #expect(!fs.isExcludedFromSync(at: package.url.appendingPathComponent("Generations")))
    #expect(!fs.isExcludedFromSync(at: try package.open().head.directoryURL.appendingPathComponent("timeline.json")))
    #expect(entries(managedURL.deletingLastPathComponent()) == ["clip.mov"])

    // One generation records it; it survives reopen losslessly.
    let published = try package.publish(makeInput("two", media: [record]))
    #expect(try package.open().head.document.media.records == [record])
    #expect(published.generation.sequence == 2)
    #expect(throws: FinalierPackageError.managedMediaDestinationExists("clip.mov")) {
        try package.addManagedMedia(FinalierManagedMediaRequest(sourceURL: source, mediaID: mediaID))
    }
}

@Test func managedMediaCancelAndLowStorageLeaveNoPartialFile() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let source = try makeBlobSource(in: scratch, bytes: 9_000_000, name: "clip.mov")
    let (package, _) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
    var cancelled = 0, completed = 0
    for limit in 1...20 {
        let mediaID = UUID()
        let polls = Counter()
        do {
            _ = try package.addManagedMedia(
                FinalierManagedMediaRequest(sourceURL: source, mediaID: mediaID),
                isCancelled: { polls.next() > limit }
            )
            completed += 1
        } catch FinalierPackageError.cancelled {
            cancelled += 1
            let directory = package.url.appendingPathComponent("Media/\(mediaID.uuidString.lowercased())")
            #expect(entries(directory).isEmpty, "limit \(limit): no partial or final file may remain")
        }
    }
    #expect(cancelled > 5 && completed > 0, "cancelled \(cancelled) completed \(completed)")

    let fs = FaultFileSystem()
    fs.setCapacity(2_000_000)
    let constrained = FinalierPackage(url: package.url, environment: makeEnvironment(fs))
    let before = try snapshot(package.url)
    #expect(throws: FinalierPackageError.self) {
        try constrained.addManagedMedia(FinalierManagedMediaRequest(sourceURL: source))
    }
    #expect(try snapshot(package.url) == before)
}

@Test func derivedCachesLiveOutsideThePackage() throws {
    let scratch = try Scratch(); defer { scratch.cleanup() }
    let (package, _) = try FinalierPackage.create(at: scratch.url("Demo.finalier"), input: makeInput("one"))
    let caches = scratch.url("Caches")
    let derived = try package.derivedCacheDirectory(cachesRoot: caches)
    let projectID = try package.readManifest().projectID.uuidString.lowercased()
    #expect(derived.path.hasSuffix("Caches/Finalier/\(projectID)"))
    #expect(FileManager.default.fileExists(atPath: derived.path))
    #expect(!derived.resolvingSymlinksInPath().path.hasPrefix(package.url.resolvingSymlinksInPath().path + "/"))
    #expect(!entries(package.url).contains("Derived"))
    #expect(throws: FinalierPackageError.derivedLocationInsidePackage) {
        try package.derivedCacheDirectory(cachesRoot: package.url.appendingPathComponent("Anything"))
    }
    #expect(throws: FinalierPackageError.derivedLocationInsidePackage) {
        try package.derivedCacheDirectory(cachesRoot: package.url)
    }
}

// MARK: - Boundary

@Test func packageTargetsKeepTheirImportAndFileSystemBoundaries() throws {
    let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources", isDirectory: true)
    func tokens(in directory: String) throws -> [(String, String)] {
        let root = sources.appendingPathComponent(directory)
        let files = try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0.hasSuffix(".swift") }
        #expect(!files.isEmpty)
        return try files.map { ($0, try String(contentsOf: root.appendingPathComponent($0), encoding: .utf8)) }
    }
    let common = ["import SwiftUI", "import UIKit", "import AppKit", "import AVFoundation", "import Photos",
                  "import Taption\n", "ContentViewModel", "UndoManager", "NSFileCoordinator"]
    for (name, text) in try tokens(in: "TaptionFinalierPackageIO") {
        for token in common where text.contains(token) { Issue.record("\(name) uses \(token)") }
    }
    for (name, text) in try tokens(in: "TaptionProjectFormatKit") {
        for token in common + ["FileManager", "securityScoped", "Photos"] where text.contains(token) {
            Issue.record("\(name) uses \(token)")
        }
    }
    // Only the local file system implementation may name FileManager in the I/O target.
    for (name, text) in try tokens(in: "TaptionFinalierPackageIO") where text.contains("FileManager") {
        #expect(name == "FinalierLocalFileSystem.swift", "\(name) bypasses the injectable file system")
    }
}
