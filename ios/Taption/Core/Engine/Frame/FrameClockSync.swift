import CoreMedia
import Foundation

nonisolated struct FrameClockSegmentProjection: Equatable, Sendable {
    let id: UUID
    let sourceOrder: Int
    let segmentIndex: Int
    let lowerBound: Int
    let upperBound: Int
    let segment: SubtitleSegment

    @inline(__always)
    func contains(frame: Int) -> Bool {
        frame >= lowerBound && frame < upperBound
    }
}

nonisolated struct FrameClockSegmentIndex: Equatable, Sendable {
    nonisolated struct Entry: Equatable, Sendable {
        let id: UUID
        let sourceOrder: Int
        let segmentIndex: Int
        let lowerBound: Int
        let upperBound: Int

        @inline(__always)
        func contains(frame: Int) -> Bool {
            frame >= lowerBound && frame < upperBound
        }

        func projection(segment: SubtitleSegment) -> FrameClockSegmentProjection {
            FrameClockSegmentProjection(
                id: id,
                sourceOrder: sourceOrder,
                segmentIndex: segmentIndex,
                lowerBound: lowerBound,
                upperBound: upperBound,
                segment: segment
            )
        }
    }

    /// Canonical source rows are retained once. Entries store only the frame
    /// search keys and source offset, avoiding a second full copy of every
    /// subtitle value while building each cold index.
    private let subtitlesBySourceOrder: [SubtitleSegment]
    private let entriesByLowerBound: [Entry]
    private let prefixMaxUpperBound: [Int]
    private let prefixMaxRawEnd: [TimeInterval]
    private let firstEntry: Entry?
    private let lastEntry: Entry?
    /// Current maximum persistent subtitle index. Count-changing splices rebuild
    /// their tail and must match a fresh index exactly after deleting or moving
    /// the previous maximum.
    private let maximumSegmentIndex: Int
    /// True when canonical source offsets match both lower-bound index order
    /// and raw subtitle start-time order. Local warning maintenance indexes
    /// both snapshots by offset and must fail open for legacy unordered input.
    private let sortedOffsetsMatchSourceOrder: Bool
    /// Exact sorted offsets keep ID lookups O(1) without duplicating every
    /// `Entry` (including subtitle text) in a second dictionary. Timing-only
    /// splices preserve IDs and offsets, so they can retain this map unchanged.
    private let sortedOffsetsByID: [UUID: Int]

    static func == (lhs: FrameClockSegmentIndex, rhs: FrameClockSegmentIndex) -> Bool {
        guard lhs.subtitlesBySourceOrder == rhs.subtitlesBySourceOrder,
              lhs.entriesByLowerBound == rhs.entriesByLowerBound,
              lhs.prefixMaxUpperBound == rhs.prefixMaxUpperBound,
              lhs.prefixMaxRawEnd == rhs.prefixMaxRawEnd,
              lhs.firstEntry == rhs.firstEntry,
              lhs.lastEntry == rhs.lastEntry,
              lhs.maximumSegmentIndex == rhs.maximumSegmentIndex,
              lhs.sortedOffsetsMatchSourceOrder == rhs.sortedOffsetsMatchSourceOrder,
              lhs.sortedOffsetsByID == rhs.sortedOffsetsByID else {
            return false
        }
        return true
    }

    nonisolated struct Builder {
        private var entries: [Entry] = []
        private var offsetMap: [UUID: Int] = [:]
        private var prefix: [Int] = []
        private var rawEndPrefix: [TimeInterval] = []
        private var alreadyOrdered = true
        private var rawTimesAlreadyOrdered = true
        private var previousEntry: Entry?
        private var previousSegment: SubtitleSegment?
        private var latestEntry: Entry?
        private var maxUpper = Int.min
        private var maxRawEnd = -TimeInterval.greatestFiniteMagnitude
        private var maximumSegmentIndex = 0

        init(capacity: Int) {
            entries.reserveCapacity(capacity)
            offsetMap.reserveCapacity(capacity)
            prefix.reserveCapacity(capacity)
            rawEndPrefix.reserveCapacity(capacity)
        }

        mutating func append(
            segment: SubtitleSegment,
            frameRange: ClosedRange<Int>
        ) {
            let sourceOrder = entries.count
            let entry = Entry(
                id: segment.id,
                sourceOrder: sourceOrder,
                segmentIndex: segment.index,
                lowerBound: frameRange.lowerBound,
                upperBound: frameRange.upperBound
            )
            entries.append(entry)
            maximumSegmentIndex = max(maximumSegmentIndex, entry.segmentIndex)
            if let existingOffset = offsetMap.updateValue(
                sourceOrder,
                forKey: entry.id
            ) {
                offsetMap[entry.id] = existingOffset
            }
            maxUpper = max(maxUpper, entry.upperBound)
            prefix.append(maxUpper)
            maxRawEnd = FrameClockSegmentIndex.accumulatedRawEndMaximum(
                maxRawEnd,
                segment: segment
            )
            rawEndPrefix.append(maxRawEnd)
            if let previousEntry {
                if FrameClockSegmentIndex.entryOrder(entry, previousEntry) {
                    alreadyOrdered = false
                }
            }
            if let previousSegment {
                if FrameClockSegmentIndex.rawStartTimeOrderViolated(
                    earlier: previousSegment,
                    later: segment
                ) {
                    rawTimesAlreadyOrdered = false
                }
            }
            previousEntry = entry
            previousSegment = segment
            if let currentLatest = latestEntry {
                if FrameClockSegmentIndex.latestEndOrder(currentLatest, entry) {
                    latestEntry = entry
                }
            } else {
                latestEntry = entry
            }
        }

        mutating func build(
            subtitles: [SubtitleSegment]
        ) -> FrameClockSegmentIndex {
            precondition(
                subtitles.count == entries.count,
                "Frame projections must match the subtitle snapshot."
            )
            if !alreadyOrdered {
                entries.sort(by: FrameClockSegmentIndex.entryOrder)
                offsetMap.removeAll(keepingCapacity: true)
                prefix.removeAll(keepingCapacity: true)
                rawEndPrefix.removeAll(keepingCapacity: true)
                maxUpper = Int.min
                maxRawEnd = -TimeInterval.greatestFiniteMagnitude
                for (offset, entry) in entries.enumerated() {
                    if let existingOffset = offsetMap.updateValue(
                        offset,
                        forKey: entry.id
                    ) {
                        offsetMap[entry.id] = existingOffset
                    }
                    maxUpper = max(maxUpper, entry.upperBound)
                    prefix.append(maxUpper)
                    maxRawEnd = FrameClockSegmentIndex.accumulatedRawEndMaximum(
                        maxRawEnd,
                        segment: subtitles[entry.sourceOrder]
                    )
                    rawEndPrefix.append(maxRawEnd)
                }
            }
            return FrameClockSegmentIndex(
                subtitlesBySourceOrder: subtitles,
                entriesByLowerBound: entries,
                prefixMaxUpperBound: prefix,
                prefixMaxRawEnd: rawEndPrefix,
                firstEntry: entries.first,
                lastEntry: latestEntry,
                maximumSegmentIndex: maximumSegmentIndex,
                sortedOffsetsMatchSourceOrder:
                    alreadyOrdered && rawTimesAlreadyOrdered,
                sortedOffsetsByID: offsetMap
            )
        }
    }

    init(subtitles: [SubtitleSegment], fps: Double) {
        let rate = FrameTimeQuantizer.rate(for: fps)
        self.init(
            subtitles: subtitles,
            frameRanges: subtitles.map {
                FrameClockSync.segmentFrameRange(for: $0, rate: rate)
            }
        )
    }

    /// Builds the immutable index from projections already produced by the
    /// cold timeline-cache pass. The count precondition is internal: callers
    /// must keep the segment snapshot and its projections positionally paired.
    init(
        subtitles: [SubtitleSegment],
        frameRanges: [ClosedRange<Int>]
    ) {
        precondition(
            subtitles.count == frameRanges.count,
            "Frame projections must match the subtitle snapshot."
        )
        var builder = Builder(capacity: subtitles.count)
        for (sourceOrder, segment) in subtitles.enumerated() {
            builder.append(
                segment: segment,
                frameRange: frameRanges[sourceOrder]
            )
        }
        self = builder.build(subtitles: subtitles)
    }

    /// Sorted-array order: (lowerBound, segmentIndex, sourceOrder). Extracted so
    /// the timing-splice path applies the exact ordering the initializer uses.
    private nonisolated static let entryOrder: (Entry, Entry) -> Bool = { lhs, rhs in
        if lhs.lowerBound != rhs.lowerBound {
            return lhs.lowerBound < rhs.lowerBound
        }
        if lhs.segmentIndex != rhs.segmentIndex {
            return lhs.segmentIndex < rhs.segmentIndex
        }
        return lhs.sourceOrder < rhs.sourceOrder
    }

    /// Raw subtitle order used by overlap detection. Frame projection can put
    /// two distinct starts on the same lower bound, so frame/index order alone
    /// cannot prove that a raw interval sweep is safe.
    @inline(__always)
    private static func rawStartTimeOrderViolated(
        earlier: SubtitleSegment,
        later: SubtitleSegment
    ) -> Bool {
        guard earlier.start.isFinite,
              earlier.end.isFinite,
              later.start.isFinite,
              later.end.isFinite else {
            return true
        }
        if earlier.start != later.start {
            return earlier.start > later.start
        }
        if earlier.end != later.end {
            return earlier.end > later.end
        }
        return earlier.index > later.index
    }

    /// `lastEntry` order: (upperBound, segmentIndex, sourceOrder). Total over
    /// distinct sourceOrders, so any-order scans pick the same unique maximum.
    private nonisolated static let latestEndOrder: (Entry, Entry) -> Bool = { lhs, rhs in
        if lhs.upperBound != rhs.upperBound {
            return lhs.upperBound < rhs.upperBound
        }
        if lhs.segmentIndex != rhs.segmentIndex {
            return lhs.segmentIndex < rhs.segmentIndex
        }
        return lhs.sourceOrder < rhs.sourceOrder
    }

    @inline(__always)
    private static func accumulatedRawEndMaximum(
        _ current: TimeInterval,
        segment: SubtitleSegment
    ) -> TimeInterval {
        guard current.isFinite,
              segment.start.isFinite,
              segment.end.isFinite,
              segment.end > segment.start else {
            return .infinity
        }
        return max(current, segment.end)
    }

    /// Running max of entry upper bounds through the given sorted offset — the
    /// timeline-row "cursor" the row builder would hold entering the next row.
    /// Used by the timing splice to rebuild a row neighborhood without walking
    /// the whole document.
    func maxUpperBound(throughSortedOffset offset: Int) -> Int? {
        guard prefixMaxUpperBound.indices.contains(offset) else { return nil }
        return prefixMaxUpperBound[offset]
    }

    /// Exact running maximum of unquantized segment ends through the given
    /// sorted offset. Invalid timing returns nil so local overlap maintenance
    /// falls back to the cold source of truth instead of guessing.
    func maxRawEnd(throughSortedOffset offset: Int) -> TimeInterval? {
        guard sortedOffsetsMatchSourceOrder,
              prefixMaxRawEnd.indices.contains(offset) else {
            return nil
        }
        let value = prefixMaxRawEnd[offset]
        return value.isFinite ? value : nil
    }

    /// Splices `newSegments` over the contiguous sorted offsets `range` with
    /// positions and count preserved (the topology-preserving retime splice).
    /// Rebuilds only the touched entries, the prefix-max suffix and the touched
    /// ID-map keys; returns nil when the replacements would violate the
    /// surrounding order invariants so callers fall back to a full rebuild.
    func replacingContiguousEntries(
        atSortedOffsets range: ClosedRange<Int>,
        with newSegments: [SubtitleSegment],
        fps: Double
    ) -> FrameClockSegmentIndex? {
        guard !entriesByLowerBound.isEmpty,
              sortedOffsetsMatchSourceOrder,
              range.lowerBound >= 0,
              range.upperBound < entriesByLowerBound.count,
              newSegments.count == range.count,
              // Positional sourceOrder is the fresh-build invariant for ordered
              // input; bail to a full rebuild if this cache predates it.
              entriesByLowerBound[range.lowerBound].sourceOrder == range.lowerBound,
              entriesByLowerBound[range.upperBound].sourceOrder == range.upperBound else {
            return nil
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var replacements: [Entry] = []
        replacements.reserveCapacity(newSegments.count)
        for (offsetIndex, segment) in newSegments.enumerated() {
            let position = range.lowerBound + offsetIndex
            let frameRange = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            replacements.append(
                Entry(
                    id: segment.id,
                    sourceOrder: position,
                    segmentIndex: segment.index,
                    lowerBound: frameRange.lowerBound,
                    upperBound: frameRange.upperBound
                )
            )
        }
        if replacements.count > 1 {
            for index in 1..<replacements.count
            where Self.entryOrder(replacements[index], replacements[index - 1])
                || Self.rawStartTimeOrderViolated(
                    earlier: newSegments[index - 1],
                    later: newSegments[index]
                ) {
                return nil
            }
        }
        if range.lowerBound > 0,
           let first = replacements.first,
           (Self.entryOrder(first, entriesByLowerBound[range.lowerBound - 1])
            || Self.rawStartTimeOrderViolated(
                earlier: subtitlesBySourceOrder[range.lowerBound - 1],
                later: newSegments[0]
            )) {
            return nil
        }
        if range.upperBound < entriesByLowerBound.count - 1,
           let last = replacements.last,
           (Self.entryOrder(entriesByLowerBound[range.upperBound + 1], last)
            || Self.rawStartTimeOrderViolated(
                earlier: newSegments[newSegments.count - 1],
                later: subtitlesBySourceOrder[range.upperBound + 1]
            )) {
            return nil
        }

        var sortedEntries = entriesByLowerBound
        let preservesIDsAndOffsets = zip(
            sortedEntries[range],
            replacements
        ).allSatisfy { previous, replacement in
            previous.id == replacement.id
        }
        for (offsetIndex, replacement) in replacements.enumerated() {
            let position = range.lowerBound + offsetIndex
            sortedEntries[position] = replacement
        }
        var updatedSubtitles = subtitlesBySourceOrder
        updatedSubtitles.replaceSubrange(range, with: newSegments)
        var offsetMap = sortedOffsetsByID
        if !preservesIDsAndOffsets {
            let previousIDCounts = entriesByLowerBound[range].reduce(
                into: [UUID: Int]()
            ) { counts, entry in
                counts[entry.id, default: 0] += 1
            }
            let replacementIDCounts = replacements.reduce(
                into: [UUID: Int]()
            ) { counts, entry in
                counts[entry.id, default: 0] += 1
            }
            if previousIDCounts == replacementIDCounts {
                // Reorder: membership and every remote offset are unchanged.
                // Patch only IDs whose first occurrence was inside the local
                // range. A malformed duplicate may have an earlier remote
                // occurrence that must remain the fail-soft lookup target.
                for id in previousIDCounts.keys
                where sortedOffsetsByID[id].map(range.contains) == true {
                    if let position = range.first(where: {
                        sortedEntries[$0].id == id
                    }) {
                        offsetMap[id] = position
                    }
                }
            } else {
                offsetMap.removeAll(keepingCapacity: true)
                for (offset, entry) in sortedEntries.enumerated() {
                    if offsetMap[entry.id] == nil {
                        offsetMap[entry.id] = offset
                    }
                }
            }
        }

        var prefix = prefixMaxUpperBound
        var rawEndPrefix = prefixMaxRawEnd
        var maxUpper = range.lowerBound > 0 ? prefix[range.lowerBound - 1] : Int.min
        var maxRawEnd = range.lowerBound > 0
            ? rawEndPrefix[range.lowerBound - 1]
            : -TimeInterval.greatestFiniteMagnitude
        for position in range.lowerBound..<sortedEntries.count {
            maxUpper = max(maxUpper, sortedEntries[position].upperBound)
            maxRawEnd = Self.accumulatedRawEndMaximum(
                maxRawEnd,
                segment: updatedSubtitles[sortedEntries[position].sourceOrder]
            )
            let previousPrefix = prefixMaxUpperBound[position]
            let previousRawEndPrefix = prefixMaxRawEnd[position]
            prefix[position] = maxUpper
            rawEndPrefix[position] = maxRawEnd
            // IMPORTANT!! Entries after the replacement are unchanged. Once
            // their running maximum rejoins the old prefix, every later prefix
            // value is identical too; do not walk the remaining 643 captions
            // on the `I` touch-down frame.
            if position >= range.upperBound,
               maxUpper == previousPrefix,
               maxRawEnd == previousRawEndPrefix {
                break
            }
        }

        let resolvedLastEntry: Entry?
        if let lastEntry,
           !range.contains(lastEntry.sourceOrder) {
            resolvedLastEntry = replacements.reduce(lastEntry) { current, candidate in
                Self.latestEndOrder(current, candidate) ? candidate : current
            }
        } else {
            resolvedLastEntry = sortedEntries.max(by: Self.latestEndOrder)
        }

        return FrameClockSegmentIndex(
            subtitlesBySourceOrder: updatedSubtitles,
            entriesByLowerBound: sortedEntries,
            prefixMaxUpperBound: prefix,
            prefixMaxRawEnd: rawEndPrefix,
            firstEntry: sortedEntries.first,
            lastEntry: resolvedLastEntry,
            maximumSegmentIndex: max(
                maximumSegmentIndex,
                replacements.map(\.segmentIndex).max() ?? 0
            ),
            sortedOffsetsMatchSourceOrder: true,
            sortedOffsetsByID: offsetMap
        )
    }

    /// Count-changing splice (D1 v3): keeps the prefix before `replacingOffsets`
    /// untouched and rebuilds everything from the splice point — the replaced
    /// region from `newSegments` and the tail from `suffixSegments` (whose
    /// positional source orders and gap index fields shift with the count
    /// delta). Returns nil when the boundary order invariant would break.
    func rebuildingTail(
        replacingOffsets: Range<Int>,
        with newSegments: [SubtitleSegment],
        suffixSegments: ArraySlice<SubtitleSegment>,
        fps: Double
    ) -> FrameClockSegmentIndex? {
        guard replacingOffsets.lowerBound >= 0,
              replacingOffsets.upperBound <= entriesByLowerBound.count,
              sortedOffsetsMatchSourceOrder,
              suffixSegments.count == entriesByLowerBound.count - replacingOffsets.upperBound,
              replacingOffsets.lowerBound == 0
                || entriesByLowerBound[replacingOffsets.lowerBound - 1].sourceOrder
                    == replacingOffsets.lowerBound - 1 else {
            return nil
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let prefixCount = replacingOffsets.lowerBound
        let resultCount = prefixCount + newSegments.count + suffixSegments.count
        // Allocate each result buffer at its final size before copying the
        // retained prefix. Building an exact-size prefix Array and then growing
        // it to the document size copied the first half of both dense indexes a
        // second time on every middle split/delete commit.
        var entries: [Entry] = []
        entries.reserveCapacity(resultCount)
        entries.append(contentsOf: entriesByLowerBound[..<prefixCount])
        var resultSubtitles: [SubtitleSegment] = []
        resultSubtitles.reserveCapacity(resultCount)
        resultSubtitles.append(contentsOf: subtitlesBySourceOrder[..<prefixCount])
        var prefix: [Int] = []
        prefix.reserveCapacity(resultCount)
        prefix.append(contentsOf: prefixMaxUpperBound[..<prefixCount])
        var rawEndPrefix: [TimeInterval] = []
        rawEndPrefix.reserveCapacity(resultCount)
        rawEndPrefix.append(contentsOf: prefixMaxRawEnd[..<prefixCount])
        var maxUpper = prefixCount > 0 ? prefix[prefixCount - 1] : Int.min
        var maxRawEnd = prefixCount > 0
            ? rawEndPrefix[prefixCount - 1]
            : -TimeInterval.greatestFiniteMagnitude
        // Count-changing edits already rebuild the canonical suffix and shift
        // its ID offsets. Resolve the retained prefix maximum once so deleting
        // or lowering the previous maximum stays bit-identical to a cold index.
        var resolvedMaximumSegmentIndex = entries.reduce(0) {
            max($0, $1.segmentIndex)
        }
        let countDelta = newSegments.count - replacingOffsets.count
        // `Dictionary.mapValues` preserves the existing hash table while
        // shifting suffix offsets in one dense pass. Mutating every suffix key
        // separately forced a full COW table copy plus O(tail) UUID rehashes on
        // each split/delete input frame.
        var offsetMap = sortedOffsetsByID.mapValues { previousOffset in
            previousOffset >= replacingOffsets.upperBound
                ? previousOffset + countDelta
                : previousOffset
        }
        var removedFirstIDs: [UUID] = []
        removedFirstIDs.reserveCapacity(replacingOffsets.count)
        for previous in entriesByLowerBound[replacingOffsets] {
            if offsetMap[previous.id] == previous.sourceOrder {
                offsetMap.removeValue(forKey: previous.id)
                removedFirstIDs.append(previous.id)
            }
        }
        let previousLastOffset = lastEntry.map(\.sourceOrder)
        var resolvedLastEntry = previousLastOffset.map { $0 < prefixCount }
            == true ? lastEntry : nil
        for segment in newSegments {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            let entry = Entry(
                id: segment.id,
                sourceOrder: entries.count,
                segmentIndex: segment.index,
                lowerBound: range.lowerBound,
                upperBound: range.upperBound
            )
            entries.append(entry)
            resultSubtitles.append(segment)
            resolvedMaximumSegmentIndex = max(
                resolvedMaximumSegmentIndex,
                entry.segmentIndex
            )
            maxUpper = max(maxUpper, entry.upperBound)
            prefix.append(maxUpper)
            maxRawEnd = Self.accumulatedRawEndMaximum(
                maxRawEnd,
                segment: segment
            )
            rawEndPrefix.append(maxRawEnd)
            if offsetMap[entry.id].map({ $0 <= entry.sourceOrder }) != true {
                offsetMap[entry.id] = entry.sourceOrder
            }
            if let currentLatest = resolvedLastEntry {
                if Self.latestEndOrder(currentLatest, entry) {
                    resolvedLastEntry = entry
                }
            } else {
                resolvedLastEntry = entry
            }
        }
        let previousSuffix = entriesByLowerBound[replacingOffsets.upperBound...]
        for (segment, previous) in zip(suffixSegments, previousSuffix) {
            // The splice contract guarantees an unchanged canonical suffix.
            // Its frame projection is therefore still exact; only positional
            // source order (and synthesized gap display index) may shift.
            guard segment.id == previous.id,
                  segment.start == subtitlesBySourceOrder[previous.sourceOrder].start,
                  segment.end == subtitlesBySourceOrder[previous.sourceOrder].end else {
                return nil
            }
            let entry = Entry(
                id: segment.id,
                sourceOrder: entries.count,
                segmentIndex: segment.index,
                lowerBound: previous.lowerBound,
                upperBound: previous.upperBound
            )
            entries.append(entry)
            resultSubtitles.append(segment)
            resolvedMaximumSegmentIndex = max(
                resolvedMaximumSegmentIndex,
                entry.segmentIndex
            )
            maxUpper = max(maxUpper, entry.upperBound)
            prefix.append(maxUpper)
            maxRawEnd = Self.accumulatedRawEndMaximum(
                maxRawEnd,
                segment: segment
            )
            rawEndPrefix.append(maxRawEnd)
            if let currentLatest = resolvedLastEntry {
                if Self.latestEndOrder(currentLatest, entry) {
                    resolvedLastEntry = entry
                }
            } else {
                resolvedLastEntry = entry
            }
        }
        // The preserved prefix and suffix are already ordered. Validate only
        // the rebuilt middle plus its two joins.
        if entries.count > 1 {
            let checkStart = max(1, prefixCount)
            let checkEnd = min(
                entries.count,
                prefixCount + newSegments.count + 1
            )
            for position in checkStart..<checkEnd
            where Self.entryOrder(entries[position], entries[position - 1])
                || Self.rawStartTimeOrderViolated(
                    earlier: resultSubtitles[entries[position - 1].sourceOrder],
                    later: resultSubtitles[entries[position].sourceOrder]
                ) {
                return nil
            }
        }
        if let previousLastOffset,
           replacingOffsets.contains(previousLastOffset) {
            // The unique maximum was removed. This uncommon end-of-document
            // replacement needs one exact fallback scan; middle edits retain
            // the old maximum in their suffix and finish in the append pass.
            resolvedLastEntry = entries.max(by: Self.latestEndOrder)
        }
        // If the removed range owned the first occurrence of a legacy duplicate
        // ID and no replacement reused it, restore the first surviving offset.
        // This is bounded by replacement width and avoids hashing every suffix
        // entry on the normal unique-ID path.
        for removedID in removedFirstIDs where offsetMap[removedID] == nil {
            if let survivingOffset = entries.firstIndex(where: { $0.id == removedID }) {
                offsetMap[removedID] = survivingOffset
            }
        }
        return FrameClockSegmentIndex(
            subtitlesBySourceOrder: resultSubtitles,
            entriesByLowerBound: entries,
            prefixMaxUpperBound: prefix,
            prefixMaxRawEnd: rawEndPrefix,
            firstEntry: entries.first,
            lastEntry: resolvedLastEntry,
            maximumSegmentIndex: resolvedMaximumSegmentIndex,
            sortedOffsetsMatchSourceOrder: true,
            sortedOffsetsByID: offsetMap
        )
    }

    private init(
        subtitlesBySourceOrder: [SubtitleSegment],
        entriesByLowerBound: [Entry],
        prefixMaxUpperBound: [Int],
        prefixMaxRawEnd: [TimeInterval],
        firstEntry: Entry?,
        lastEntry: Entry?,
        maximumSegmentIndex: Int,
        sortedOffsetsMatchSourceOrder: Bool,
        sortedOffsetsByID: [UUID: Int]
    ) {
        self.subtitlesBySourceOrder = subtitlesBySourceOrder
        self.entriesByLowerBound = entriesByLowerBound
        self.prefixMaxUpperBound = prefixMaxUpperBound
        self.prefixMaxRawEnd = prefixMaxRawEnd
        self.firstEntry = firstEntry
        self.lastEntry = lastEntry
        self.maximumSegmentIndex = maximumSegmentIndex
        self.sortedOffsetsMatchSourceOrder = sortedOffsetsMatchSourceOrder
        self.sortedOffsetsByID = sortedOffsetsByID
    }

    func replacingText(segmentID: UUID, with text: String) -> FrameClockSegmentIndex? {
        guard let sortedOffset = sortedOffsetsByID[segmentID],
              entriesByLowerBound.indices.contains(sortedOffset) else {
            return nil
        }
        let previous = entriesByLowerBound[sortedOffset]
        var updatedSubtitles = subtitlesBySourceOrder
        updatedSubtitles[previous.sourceOrder] = updatedSubtitles[previous.sourceOrder]
            .updatingText(text)
        return FrameClockSegmentIndex(
            subtitlesBySourceOrder: updatedSubtitles,
            entriesByLowerBound: entriesByLowerBound,
            prefixMaxUpperBound: prefixMaxUpperBound,
            prefixMaxRawEnd: prefixMaxRawEnd,
            firstEntry: firstEntry,
            lastEntry: lastEntry,
            maximumSegmentIndex: maximumSegmentIndex,
            sortedOffsetsMatchSourceOrder: sortedOffsetsMatchSourceOrder,
            sortedOffsetsByID: sortedOffsetsByID
        )
    }

    var isEmpty: Bool {
        entriesByLowerBound.isEmpty
    }

    var segmentCount: Int {
        entriesByLowerBound.count
    }

    @inline(__always)
    func nextPersistentSegmentIndex() -> Int {
        maximumSegmentIndex == Int.max ? Int.max : maximumSegmentIndex + 1
    }

    func activeSegmentID(currentFrame: Int) -> UUID? {
        activeEntry(currentFrame: currentFrame)?.id
    }

    func activeSegmentProjection(currentFrame: Int, previousOrder: Int? = nil) -> FrameClockSegmentProjection? {
        // Only reuse an unambiguous interval. Overlaps keep source-order priority.
        if let previousOrder, previousOrder >= 0, previousOrder < entriesByLowerBound.count - 1,
           entriesByLowerBound[previousOrder + 1].contains(frame: currentFrame),
           currentFrame >= 0, let firstEntry, let lastEntry,
           currentFrame >= firstEntry.lowerBound, currentFrame < lastEntry.upperBound,
           prefixMaxUpperBound[previousOrder] <= currentFrame,
           previousOrder + 2 == entriesByLowerBound.count || entriesByLowerBound[previousOrder + 2].lowerBound > currentFrame {
            let entry = entriesByLowerBound[previousOrder + 1]
            return entry.projection(segment: subtitlesBySourceOrder[entry.sourceOrder])
        }
        guard let entry = activeEntry(currentFrame: currentFrame) else { return nil }
        return entry.projection(segment: subtitlesBySourceOrder[entry.sourceOrder])
    }

    /// Returns the same timeline-navigation focus as the legacy full-array
    /// scan, using the resident frame index. The common containing/gap paths
    /// are O(log n); no subtitle sort or frame-range projection is rebuilt on
    /// a scrub-release input frame.
    func focusedSegmentID(
        currentFrame: Int,
        allowEdgeFallback: Bool = true
    ) -> UUID? {
        guard let firstEntry,
              let finalEntry = entriesByLowerBound.last else {
            return nil
        }

        let frame = max(0, currentFrame)
        if frame < firstEntry.lowerBound {
            return allowEdgeFallback ? firstEntry.id : nil
        }
        // Preserve SubtitleTimelineNavigationFocus's historical edge rule:
        // the final row in start order owns frames beyond its end even when an
        // earlier overlapping row happens to extend farther.
        if frame >= finalEntry.upperBound {
            return allowEdgeFallback ? finalEntry.id : nil
        }
        if let active = activeEntry(currentFrame: frame) {
            return active.id
        }

        let rightOffset = upperBound(forLowerBound: frame)
        let rightEntry = rightOffset < entriesByLowerBound.count
            ? entriesByLowerBound[rightOffset]
            : nil

        var leftEntry: Entry?
        if rightOffset > 0 {
            let maxUpper = prefixMaxUpperBound[rightOffset - 1]
            // Prefix maxima are monotonic. Their lower bound is the first row
            // that reached this ending frame, which is also the legacy scan's
            // winner when multiple left rows are equally near.
            var low = 0
            var high = rightOffset
            while low < high {
                let middle = (low + high) >> 1
                if prefixMaxUpperBound[middle] < maxUpper {
                    low = middle + 1
                } else {
                    high = middle
                }
            }
            leftEntry = entriesByLowerBound[low]
        }

        switch (leftEntry, rightEntry) {
        case let (left?, right?):
            let leftDistance = frame - max(left.lowerBound, left.upperBound - 1)
            let rightDistance = right.lowerBound - frame
            return leftDistance <= rightDistance ? left.id : right.id
        case let (left?, nil):
            return left.id
        case let (nil, right?):
            return right.id
        case (nil, nil):
            return nil
        }
    }

    func segment(id: UUID) -> SubtitleSegment? {
        guard let offset = sortedOffsetsByID[id],
              entriesByLowerBound.indices.contains(offset) else {
            return nil
        }
        let entry = entriesByLowerBound[offset]
        return subtitlesBySourceOrder[entry.sourceOrder]
    }

    func contains(id: UUID) -> Bool {
        sortedOffsetsByID[id] != nil
    }

    /// Exact positional lookup in the ordered storage.
    func sortedOffset(id: UUID) -> Int? {
        sortedOffsetsByID[id]
    }

    /// Canonical source-array offset for an ID. Unlike `sortedOffset`, this
    /// remains correct for a legacy document whose source order is not start-
    /// time order.
    func sourceOffset(id: UUID) -> Int? {
        guard let sortedOffset = sortedOffsetsByID[id],
              entriesByLowerBound.indices.contains(sortedOffset) else {
            return nil
        }
        return entriesByLowerBound[sortedOffset].sourceOrder
    }

    private func activeEntry(currentFrame: Int) -> Entry? {
        guard !entriesByLowerBound.isEmpty else {
            return nil
        }

        let normalizedCurrentFrame = max(0, currentFrame)
        if let firstEntry, normalizedCurrentFrame < firstEntry.lowerBound {
            return nil
        }
        if let lastEntry, normalizedCurrentFrame >= lastEntry.upperBound {
            return lastEntry
        }

        var index = upperBound(forLowerBound: normalizedCurrentFrame) - 1
        var best: Entry?
        while index >= 0 {
            if prefixMaxUpperBound[index] <= normalizedCurrentFrame {
                break
            }
            let entry = entriesByLowerBound[index]
            if entry.contains(frame: normalizedCurrentFrame),
               best == nil || entry.sourceOrder < best!.sourceOrder {
                best = entry
            }
            index -= 1
        }
        return best
    }

    private func upperBound(forLowerBound frame: Int) -> Int {
        var low = 0
        var high = entriesByLowerBound.count
        while low < high {
            let mid = (low + high) >> 1
            if entriesByLowerBound[mid].lowerBound <= frame {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }
}

enum FrameClockSync {
    nonisolated static let defaultFPS = FrameTimeQuantizer.defaultFPS

    nonisolated static func normalizeFPS(_ value: Double) -> Double {
        FrameTimeQuantizer.normalizeFPS(value)
    }

    nonisolated static func frame(for time: TimeInterval, fps: Double, mode: FrameRoundingMode = .nearest) -> Int {
        FrameTimeQuantizer.frame(for: time, fps: fps, mode: mode)
    }

    /// A-1: quantizing entry point for a raw media timestamp.
    ///
    /// `FrameTimeQuantizer.seconds(from:)` is a validated `CMTimeGetSeconds`,
    /// NOT a quantizer — it takes no rate. Any `CMTime` that decides a frame
    /// boundary (cue activation, segment membership, clip edges) must enter the
    /// frame grid here instead, which keeps the rational PTS out of `Double`
    /// entirely.
    nonisolated static func frame(for time: CMTime, fps: Double, mode: FrameRoundingMode = .nearest) -> Int {
        FrameTimeQuantizer.frame(for: time, fps: fps, mode: mode)
    }

    nonisolated static func time(for frame: Int, fps: Double) -> TimeInterval {
        FrameTimeQuantizer.time(for: frame, fps: fps)
    }

    nonisolated static func cmTime(for frame: Int, fps: Double) -> CMTime {
        FrameTimeQuantizer.cmTime(for: frame, fps: fps)
    }

    nonisolated static func frameCount(duration: TimeInterval, fps: Double) -> Int {
        FrameTimeQuantizer.frameCount(duration: duration, fps: fps)
    }

    nonisolated static func clampedFrame(_ frame: Int, totalFrames: Int) -> Int {
        FrameTimeQuantizer.clampedFrame(frame, totalFrames: totalFrames)
    }

    nonisolated static func segmentFrameRange(for segment: SubtitleSegment, fps: Double) -> ClosedRange<Int> {
        segmentFrameRange(
            for: segment,
            rate: FrameTimeQuantizer.rate(for: fps)
        )
    }

    /// Rate-reusing overload for dense cache/index construction.
    nonisolated static func segmentFrameRange(
        for segment: SubtitleSegment,
        rate: FrameTimeRate
    ) -> ClosedRange<Int> {
        // A signed timing row ending at/before zero remains editable but has no
        // playback or burn-in interval. `contains` treats the upper bound as
        // exclusive, so 0...0 is the canonical empty projection.
        guard segment.end > 0 else { return 0...0 }
        let startFrame = FrameTimeQuantizer.frame(
            for: segment.start,
            rate: rate,
            mode: .nearest
        )
        let endFrame = max(
            startFrame + 1,
            FrameTimeQuantizer.frame(
                for: segment.end,
                rate: rate,
                mode: .nearest
            )
        )
        return startFrame...endFrame
    }

    nonisolated static func maxUpperFrame(
        for subtitles: [SubtitleSegment],
        fps: Double
    ) -> Int {
        var maxUpperFrame = 0
        for subtitle in subtitles {
            let segmentRange = segmentFrameRange(for: subtitle, fps: fps)
            if segmentRange.upperBound > maxUpperFrame {
                maxUpperFrame = segmentRange.upperBound
            }
        }
        return maxUpperFrame
    }

    nonisolated static func activeSegmentID(in subtitles: [SubtitleSegment], currentFrame: Int, fps: Double) -> UUID? {
        FrameClockSegmentIndex(subtitles: subtitles, fps: fps)
            .activeSegmentID(currentFrame: currentFrame)
    }

    static func clockText(frame: Int, fps: Double) -> String {
        FrameTimeQuantizer.clockText(frame: frame, fps: fps)
    }

}
