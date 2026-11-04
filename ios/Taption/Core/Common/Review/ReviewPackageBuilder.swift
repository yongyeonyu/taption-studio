import CryptoKit
import Foundation

// MARK: - Identity

/// The two facts a reviewer's comment carries about the caption it was written
/// on (`REVPKG1104`): the persisted half-open frame range and a per-segment
/// salted hash of the text. Reimport recomputes both from the live document.
nonisolated enum ReviewPackageIdentity {
    /// The same mapping the saved `subtitles.json` records use
    /// (`FinalierTimelineRecordBuilder.subtitleRecords`), so the frames in a
    /// package equal the frames on disk.
    static func frameRange(for segment: SubtitleSegment, fps: Double) -> (start: Int, end: Int) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let start = SubtitleTimeEditing.signedFrame(for: segment.start, fps: normalizedFPS)
        let end = max(start + 1, SubtitleTimeEditing.signedFrame(for: segment.end, fps: normalizedFPS))
        return (start, end)
    }

    /// `SHA-256(projectID | segmentID | text)` as lowercase hex. The salt keeps a
    /// package without captions from exposing a dictionary of short phrases.
    static func textHash(projectID: UUID, segmentID: UUID, text: String) -> String {
        var data = Data()
        data.append(contentsOf: Array(projectID.uuidString.lowercased().utf8))
        data.append(0x1F)
        data.append(contentsOf: Array(segmentID.uuidString.lowercased().utf8))
        data.append(0x1F)
        data.append(contentsOf: Array(text.utf8))
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Timecode text derived from the frame, never from the stored seconds.
    static func timecode(frame: Int, fps: Double) -> String {
        SRTFormatter.timestampString(for: seconds(frame: frame, fps: fps))
    }

    static func seconds(frame: Int, fps: Double) -> TimeInterval {
        FrameClockSync.time(for: max(0, frame), fps: FrameClockSync.normalizeFPS(fps))
    }
}

// MARK: - Input

/// A media file the owner may choose to hand over with the package.
nonisolated struct ReviewPackageMediaFile: Equatable, Sendable, Identifiable {
    let fileName: String
    let url: URL
    let byteSize: Int64

    var id: URL { url }
}

/// Immutable snapshot the builder works from. Captured on the main actor after
/// the save; the builder itself never reads the document.
nonisolated struct ReviewPackageSource: Sendable {
    let projectID: UUID
    let projectName: String
    let fps: Double
    let segments: [SubtitleSegment]
    let findings: [UUID: [SubtitleLintFinding]]
    let media: [ReviewPackageMediaFile]
}

nonisolated struct ReviewPackageOptions: Equatable, Sendable {
    var includesCaptions = false
    var includesMedia = false
}

/// Resolved page copy. The UI resolves it through `AppUILocalization` so the
/// builder stays free of SwiftUI and bundles.
nonisolated struct ReviewPackageCopy: Equatable, Sendable {
    /// BCP-47 tag for `<html lang>`.
    var language = "en"
    var titleTemplate = "{project} · Review"
    var intro = ""
    var exportedAtTemplate = "Exported {date}"
    var captionsExcluded = ""
    var reviewerLabel = ""
    var generalLabel = ""
    var commentPlaceholder = ""
    var framesTemplate = "frames {start} to {end}"
    var saveButton = ""
    var savedNoteTemplate = ""
    var noCues = ""
    var mediaLabel = ""
    var cueCountTemplate = "{count} cues"
    /// Localized finding titles and details, keyed by the English catalog source.
    var localize: @Sendable (String, [String: String]) -> String = { source, replacements in
        replacements.reduce(source) { $0.replacingOccurrences(of: $1.key, with: $1.value) }
    }

    static func == (lhs: ReviewPackageCopy, rhs: ReviewPackageCopy) -> Bool {
        lhs.language == rhs.language && lhs.titleTemplate == rhs.titleTemplate && lhs.intro == rhs.intro
            && lhs.exportedAtTemplate == rhs.exportedAtTemplate && lhs.captionsExcluded == rhs.captionsExcluded
            && lhs.reviewerLabel == rhs.reviewerLabel && lhs.generalLabel == rhs.generalLabel
            && lhs.commentPlaceholder == rhs.commentPlaceholder && lhs.framesTemplate == rhs.framesTemplate
            && lhs.saveButton == rhs.saveButton && lhs.savedNoteTemplate == rhs.savedNoteTemplate
            && lhs.noCues == rhs.noCues && lhs.mediaLabel == rhs.mediaLabel
            && lhs.cueCountTemplate == rhs.cueCountTemplate
    }
}

// MARK: - Output model

nonisolated struct ReviewPackageFinding: Equatable, Sendable, Encodable {
    let kind: String
    let title: String
    /// Only present when captions were included; a detail can quote a word.
    let detail: String?
}

nonisolated struct ReviewPackageCue: Equatable, Sendable, Encodable {
    let segmentID: UUID
    let cue: Int
    let startFrame: Int
    let endFrame: Int
    let startTimecode: String
    let endTimecode: String
    let startSeconds: Double
    let text: String?
    let speaker: String?
    let textHash: String
    let findings: [ReviewPackageFinding]

    enum CodingKeys: String, CodingKey {
        case segmentID = "segment_id"
        case cue
        case startFrame = "start_frame"
        case endFrame = "end_frame"
        case startTimecode = "start_timecode"
        case endTimecode = "end_timecode"
        case startSeconds = "start_seconds"
        case text
        case speaker
        case textHash = "text_hash"
        case findings
    }
}

/// Everything the HTML embeds. Deterministic for a fixed `packageID` and `now`.
nonisolated struct ReviewPackageDocument: Equatable, Sendable {
    let packageID: UUID
    let projectID: UUID
    let projectName: String
    let fileStem: String
    let cues: [ReviewPackageCue]
    let mediaFileNames: [String]
    let html: String

    var commentsFileName: String { "\(fileStem).comments.json" }
}

/// Presented through the popup's catalog strings, not through `LocalizedError`.
nonisolated enum ReviewPackageBuildError: Error, Equatable {
    case insufficientSpace(neededBytes: Int64)
    case mediaUnreadable(String)
    case zipFailed(String)
    case noDocument
}

// MARK: - Builder

/// Pure page builder plus the file writer (`REVPKG1104`). Nothing here reads
/// the open document, the package, or the network.
nonisolated enum ReviewPackageBuilder {
    static let schema = "finalier.review.package"
    static let version = 1

    // MARK: Model

    static func makeDocument(
        source: ReviewPackageSource,
        options: ReviewPackageOptions,
        copy: ReviewPackageCopy,
        packageID: UUID = UUID(),
        now: Date = Date()
    ) -> ReviewPackageDocument {
        let cues = makeCues(source: source, options: options, copy: copy)
        let stem = fileStem(for: source.projectName)
        let mediaNames = options.includesMedia ? uniqueMediaNames(source.media).map(\.published) : []
        let html = html(
            source: source,
            options: options,
            copy: copy,
            cues: cues,
            mediaNames: mediaNames,
            packageID: packageID,
            fileStem: stem,
            now: now
        )
        return ReviewPackageDocument(
            packageID: packageID,
            projectID: source.projectID,
            projectName: source.projectName,
            fileStem: stem,
            cues: cues,
            mediaFileNames: mediaNames,
            html: html
        )
    }

    static func makeCues(
        source: ReviewPackageSource,
        options: ReviewPackageOptions,
        copy: ReviewPackageCopy
    ) -> [ReviewPackageCue] {
        let cueIndexByID = SubtitleSegmentIndexing.exportCueIndexByID(
            for: source.segments,
            shouldInclude: SRTFormatter.shouldFormat
        )
        return source.segments.compactMap { segment in
            guard let cue = cueIndexByID[segment.id] else { return nil }
            let range = ReviewPackageIdentity.frameRange(for: segment, fps: source.fps)
            let findings = (source.findings[segment.id] ?? [])
                .sorted { ($0.kind.rawValue, $0.detail ?? "") < ($1.kind.rawValue, $1.detail ?? "") }
                .map { finding -> ReviewPackageFinding in
                    let detail = SubtitleWarningDetailFactory.detail(for: finding)
                    return ReviewPackageFinding(
                        kind: finding.kind.rawValue,
                        title: copy.localize(detail.titleSource, [:]),
                        detail: options.includesCaptions
                            ? copy.localize(detail.detailSource, detail.detailReplacements)
                            : nil
                    )
                }
            return ReviewPackageCue(
                segmentID: segment.id,
                cue: cue,
                startFrame: range.start,
                endFrame: range.end,
                startTimecode: ReviewPackageIdentity.timecode(frame: range.start, fps: source.fps),
                endTimecode: ReviewPackageIdentity.timecode(frame: range.end, fps: source.fps),
                startSeconds: ReviewPackageIdentity.seconds(frame: range.start, fps: source.fps),
                text: options.includesCaptions ? segment.text : nil,
                speaker: options.includesCaptions
                    ? SpeakerPresentation.slotIfKnown(for: segment.speaker)?.name
                    : nil,
                textHash: ReviewPackageIdentity.textHash(
                    projectID: source.projectID, segmentID: segment.id, text: segment.text
                ),
                findings: findings
            )
        }
    }

    /// `<stem>-review`: letters, digits, `.`, `_`, `-` and spaces only.
    static func fileStem(for projectName: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " ._-"))
        var cleaned = String(projectName.unicodeScalars.filter { allowed.contains($0) })
            .trimmingCharacters(in: .whitespaces)
        if cleaned.isEmpty { cleaned = "project" }
        if cleaned.count > 60 { cleaned = String(cleaned.prefix(60)) }
        return "\(cleaned)-review"
    }

    // MARK: Writing

    /// Writes the package under `directory` and returns the file to share:
    /// `<stem>.html` alone, or `<stem>.zip` holding `index.html` and `media/`
    /// when media was chosen. The temporary tree is cleaned on failure.
    static func write(
        _ document: ReviewPackageDocument,
        media: [ReviewPackageMediaFile],
        options: ReviewPackageOptions,
        to directory: URL,
        fileManager: FileManager = .default,
        availableBytes: ((URL) -> Int64?)? = nil,
        isCancelled: @Sendable () -> Bool = { false }
    ) throws -> URL {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        guard options.includesMedia, !media.isEmpty else {
            let url = directory.appendingPathComponent("\(document.fileStem).html")
            try Data(document.html.utf8).write(to: url, options: .atomic)
            return url
        }
        let readAvailable = availableBytes ?? { url in
            (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
                .volumeAvailableCapacityForImportantUsage
        }
        let needed = neededBytes(forMedia: media)
        if let available = readAvailable(directory), available < needed {
            try? fileManager.removeItem(at: directory)
            throw ReviewPackageBuildError.insufficientSpace(neededBytes: needed)
        }
        let folder = directory.appendingPathComponent(document.fileStem, isDirectory: true)
        let mediaFolder = folder.appendingPathComponent("media", isDirectory: true)
        do {
            try fileManager.createDirectory(at: mediaFolder, withIntermediateDirectories: true)
            try Data(document.html.utf8).write(to: folder.appendingPathComponent("index.html"), options: .atomic)
            for entry in uniqueMediaNames(media) {
                if isCancelled() { throw CancellationError() }
                let didAccess = entry.file.url.startAccessingSecurityScopedResource()
                defer { if didAccess { entry.file.url.stopAccessingSecurityScopedResource() } }
                guard fileManager.fileExists(atPath: entry.file.url.path) else {
                    throw ReviewPackageBuildError.mediaUnreadable(entry.file.fileName)
                }
                try fileManager.copyItem(at: entry.file.url, to: mediaFolder.appendingPathComponent(entry.published))
            }
            let zipURL = directory.appendingPathComponent("\(document.fileStem).zip")
            try zip(folder: folder, to: zipURL, fileManager: fileManager)
            try? fileManager.removeItem(at: folder)
            return zipURL
        } catch {
            try? fileManager.removeItem(at: folder)
            throw error
        }
    }

    /// The working copy, the archiver's own temporary zip and the zip handed to
    /// the share sheet can all exist at once, so each media byte can take three.
    static func neededBytes(forMedia media: [ReviewPackageMediaFile]) -> Int64 {
        let total = media.reduce(Int64(0)) { $0 + max($1.byteSize, 0) }
        return total * 3 + 100 * 1_024 * 1_024
    }

    /// Foundation's own archiver: reading a directory `.forUploading` hands back
    /// a zip of it. No package, no custom zip writer.
    static func zip(folder: URL, to destination: URL, fileManager: FileManager) throws {
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(
            readingItemAt: folder, options: .forUploading, error: &coordinationError
        ) { zipped in
            do {
                if fileManager.fileExists(atPath: destination.path) {
                    try fileManager.removeItem(at: destination)
                }
                try fileManager.copyItem(at: zipped, to: destination)
            } catch {
                copyError = error
            }
        }
        if let coordinationError { throw ReviewPackageBuildError.zipFailed(coordinationError.localizedDescription) }
        if let copyError { throw ReviewPackageBuildError.zipFailed(copyError.localizedDescription) }
    }

    struct PublishedMedia: Equatable {
        let file: ReviewPackageMediaFile
        let published: String
    }

    /// Safe, unique names under `media/`: the original name reduced to a plain
    /// character set, numbered on collision.
    static func uniqueMediaNames(_ media: [ReviewPackageMediaFile]) -> [PublishedMedia] {
        var used = Set<String>()
        return media.map { file in
            let base = sanitizedMediaName(file.fileName)
            var candidate = base
            var attempt = 2
            while used.contains(candidate.lowercased()) {
                let ext = (base as NSString).pathExtension
                let stem = (base as NSString).deletingPathExtension
                candidate = ext.isEmpty ? "\(stem)-\(attempt)" : "\(stem)-\(attempt).\(ext)"
                attempt += 1
            }
            used.insert(candidate.lowercased())
            return PublishedMedia(file: file, published: candidate)
        }
    }

    static func sanitizedMediaName(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        var cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        if cleaned.isEmpty { cleaned = "media" }
        if cleaned.count > 80 { cleaned = String(cleaned.suffix(80)) }
        return cleaned
    }

    // MARK: HTML

    static func htmlEscaped(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    /// JSON that is safe inside a `<script type="application/json">` block: no
    /// `<`, `>`, `&` or line/paragraph separators survive, so no `</script`,
    /// comment opener or JS line break can come from project text.
    static func scriptSafeJSON(_ data: Data) -> String {
        var out = ""
        out.reserveCapacity(data.count)
        for scalar in (String(decoding: data, as: UTF8.self)).unicodeScalars {
            switch scalar {
            case "<": out += "\\u003c"
            case ">": out += "\\u003e"
            case "&": out += "\\u0026"
            case "\u{2028}": out += "\\u2028"
            case "\u{2029}": out += "\\u2029"
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    static func cspHash(_ text: String) -> String {
        "'sha256-\(Data(SHA256.hash(data: Data(text.utf8))).base64EncodedString())'"
    }

    private struct EmbeddedData: Encodable {
        let schema: String
        let version: Int
        let packageID: UUID
        let projectID: UUID
        let projectName: String
        let exportedAt: String
        let fps: Double
        let includesCaptions: Bool
        let commentsFileName: String
        let media: [String]
        let copy: [String: String]
        let cues: [ReviewPackageCue]

        enum CodingKeys: String, CodingKey {
            case schema, version, fps, media, copy, cues
            case packageID = "package_id"
            case projectID = "project_id"
            case projectName = "project_name"
            case exportedAt = "exported_at"
            case includesCaptions = "includes_captions"
            case commentsFileName = "comments_file_name"
        }
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func html(
        source: ReviewPackageSource,
        options: ReviewPackageOptions,
        copy: ReviewPackageCopy,
        cues: [ReviewPackageCue],
        mediaNames: [String],
        packageID: UUID,
        fileStem: String,
        now: Date
    ) -> String {
        let exportedAt = isoFormatter.string(from: now)
        let embedded = EmbeddedData(
            schema: schema,
            version: version,
            packageID: packageID,
            projectID: source.projectID,
            projectName: source.projectName,
            exportedAt: exportedAt,
            fps: FrameClockSync.normalizeFPS(source.fps),
            includesCaptions: options.includesCaptions,
            commentsFileName: "\(fileStem).comments.json",
            media: mediaNames,
            copy: [
                "intro": copy.intro,
                "exported_at": copy.exportedAtTemplate.replacingOccurrences(of: "{date}", with: exportedAt),
                "captions_excluded": copy.captionsExcluded,
                "reviewer_label": copy.reviewerLabel,
                "general_label": copy.generalLabel,
                "comment_placeholder": copy.commentPlaceholder,
                "frames_template": copy.framesTemplate,
                "save_button": copy.saveButton,
                "saved_note": copy.savedNoteTemplate.replacingOccurrences(of: "{file}", with: "\(fileStem).comments.json"),
                "no_cues": copy.noCues,
                "media_label": copy.mediaLabel,
                "cue_count": copy.cueCountTemplate.replacingOccurrences(of: "{count}", with: String(cues.count))
            ],
            cues: cues
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let json = scriptSafeJSON((try? encoder.encode(embedded)) ?? Data("{}".utf8))
        let title = htmlEscaped(copy.titleTemplate.replacingOccurrences(of: "{project}", with: source.projectName))
        var csp = "default-src 'none'; script-src \(cspHash(script)); style-src \(cspHash(style)); base-uri 'none'; form-action 'none'"
        if !mediaNames.isEmpty { csp += "; media-src 'self' file: blob:" }
        return """
        <!DOCTYPE html>
        <html lang="\(htmlEscaped(copy.language))">
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(csp)">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="referrer" content="no-referrer">
        <title>\(title)</title>
        <style>\(style)</style>
        </head>
        <body>
        <main id="app"></main>
        <script type="application/json" id="finalier-review-data">\(json)</script>
        <script>\(script)</script>
        </body>
        </html>
        """
    }

    /// Hashed into the CSP; change together with `cspHash(style)`.
    static let style = """
    :root{color-scheme:light dark;--bg:#f6f4ef;--card:#fffdf8;--ink:#1f1d1a;--muted:#6b665e;--line:#e0dbd1;--accent:#2f5d8a;--warn:#9a5b14}
    @media(prefers-color-scheme:dark){:root{--bg:#191816;--card:#24221f;--ink:#f0ece4;--muted:#a39d92;--line:#3a3733;--accent:#8db5e0;--warn:#e0a35c}}
    *{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.5 -apple-system,system-ui,"Apple SD Gothic Neo",sans-serif}
    main{max-width:860px;margin:0 auto;padding:16px}h1{font-size:22px;margin:0 0 4px}p{margin:4px 0}.muted{color:var(--muted);font-size:13px}
    header,section,article{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:14px 16px;margin:0 0 12px}
    article{position:relative}.cue-head{display:flex;flex-wrap:wrap;gap:8px 14px;align-items:baseline}
    button.tc{font:600 14px/1.2 ui-monospace,SFMono-Regular,Menlo,monospace;background:none;border:1px solid var(--line);border-radius:6px;padding:4px 8px;color:var(--accent);cursor:pointer}
    .frames{font:13px ui-monospace,SFMono-Regular,Menlo,monospace;color:var(--muted)}.speaker{font-weight:600;color:var(--muted);font-size:13px;margin-top:6px}
    .text{white-space:pre-wrap;margin:8px 0;font-size:16px}.findings{margin:6px 0 0;padding-left:18px;color:var(--warn);font-size:13px}
    textarea,input{width:100%;font:inherit;color:inherit;background:var(--bg);border:1px solid var(--line);border-radius:8px;padding:8px;margin-top:8px}
    textarea.comment{min-height:48px;resize:vertical}label{display:block;font-size:13px;color:var(--muted);margin-top:8px}
    button.save{font:600 15px/1 inherit;background:var(--accent);color:#fff;border:0;border-radius:10px;padding:12px 18px;margin-top:12px;cursor:pointer}
    video{width:100%;max-height:50vh;background:#000;border-radius:8px;margin-top:8px}.out{font:12px ui-monospace,SFMono-Regular,Menlo,monospace;min-height:80px;display:none}
    .out.shown{display:block}.dirty{color:var(--warn);font-size:13px;margin-left:10px}
    """

    /// Hashed into the CSP; every piece of project text goes through
    /// `textContent`, never a string that becomes markup.
    static let script = """
    (function(){'use strict';
    var node=document.getElementById('finalier-review-data');var data=JSON.parse(node.textContent);var copy=data.copy;
    var comments={};var general='';var dirty=false;
    function el(tag,cls,text){var e=document.createElement(tag);if(cls){e.className=cls;}if(text!=null){e.textContent=text;}return e;}
    function tpl(s,m){return Object.keys(m).reduce(function(a,k){return a.split('{'+k+'}').join(String(m[k]));},s);}
    var app=document.getElementById('app');var player=null;var dirtyNote=null;
    function markDirty(){dirty=true;if(dirtyNote){dirtyNote.textContent='*';}}
    function seek(s){if(player){try{player.currentTime=s;player.pause();}catch(e){}}}
    function render(){
      var head=el('header');head.appendChild(el('h1',null,data.project_name));
      head.appendChild(el('p','muted',copy.exported_at+' · '+copy.cue_count));
      head.appendChild(el('p',null,copy.intro));
      if(!data.includes_captions){head.appendChild(el('p','muted',copy.captions_excluded));}
      app.appendChild(head);
      if(data.media&&data.media.length){var ms=el('section');ms.appendChild(el('p','muted',copy.media_label));
        player=document.createElement('video');player.controls=true;player.preload='metadata';player.src='media/'+data.media[0];ms.appendChild(player);
        for(var i=1;i<data.media.length;i++){ms.appendChild(el('p','muted','media/'+data.media[i]));}app.appendChild(ms);}
      var gs=el('section');var rl=el('label',null,copy.reviewer_label);var reviewer=document.createElement('input');reviewer.id='reviewer';reviewer.maxLength=120;rl.appendChild(reviewer);gs.appendChild(rl);
      var gl=el('label',null,copy.general_label);var gta=document.createElement('textarea');gta.id='general';gta.className='comment';gta.maxLength=4000;gta.addEventListener('input',function(){general=gta.value;markDirty();});gl.appendChild(gta);gs.appendChild(gl);app.appendChild(gs);
      if(!data.cues.length){app.appendChild(el('section','muted',copy.no_cues));}
      data.cues.forEach(function(cue){var row=el('article','cue');row.setAttribute('data-segment',cue.segment_id);
        var h=el('div','cue-head');var tc=el('button','tc',cue.start_timecode+' → '+cue.end_timecode);tc.type='button';tc.addEventListener('click',function(){seek(cue.start_seconds);});h.appendChild(tc);
        h.appendChild(el('span','frames','#'+cue.cue+' · '+tpl(copy.frames_template,{start:cue.start_frame,end:cue.end_frame})));row.appendChild(h);
        if(cue.speaker){row.appendChild(el('div','speaker',cue.speaker));}
        if(cue.text!=null){row.appendChild(el('p','text',cue.text));}
        if(cue.findings.length){var ul=el('ul','findings');cue.findings.forEach(function(f){ul.appendChild(el('li',null,f.detail?f.title+' · '+f.detail:f.title));});row.appendChild(ul);}
        var ta=document.createElement('textarea');ta.className='comment';ta.placeholder=copy.comment_placeholder;ta.maxLength=4000;ta.setAttribute('data-segment',cue.segment_id);
        ta.addEventListener('input',function(){comments[cue.segment_id]=ta.value;markDirty();});row.appendChild(ta);app.appendChild(row);});
      var foot=el('section');var save=el('button','save',copy.save_button);save.type='button';save.id='save';save.addEventListener('click',download);foot.appendChild(save);
      dirtyNote=el('span','dirty','');foot.appendChild(dirtyNote);foot.appendChild(el('p','muted',copy.saved_note));
      var out=document.createElement('textarea');out.id='out';out.className='out';out.readOnly=true;foot.appendChild(out);app.appendChild(foot);
    }
    function uuid(){if(window.crypto&&crypto.randomUUID){return crypto.randomUUID();}var s='';for(var i=0;i<32;i++){s+=Math.floor(Math.random()*16).toString(16);}return s.slice(0,8)+'-'+s.slice(8,12)+'-4'+s.slice(13,16)+'-a'+s.slice(17,20)+'-'+s.slice(20);}
    function build(){var list=[];var byId={};data.cues.forEach(function(c){byId[c.segment_id]=c;});
      Object.keys(comments).forEach(function(id){var t=(comments[id]||'').trim();var c=byId[id];if(!t||!c){return;}
        list.push({id:uuid(),segment_id:id,start_frame:c.start_frame,end_frame:c.end_frame,text_hash:c.text_hash,text:t});});
      var g=general.trim();if(g){list.push({id:uuid(),segment_id:null,start_frame:null,end_frame:null,text_hash:null,text:g});}
      var r=document.getElementById('reviewer');return {schema:'finalier.review.comments',version:1,project_id:data.project_id,package_id:data.package_id,exported_at:data.exported_at,saved_at:new Date().toISOString(),reviewer:r?r.value.trim():'',comments:list};}
    function commentsJSON(){return JSON.stringify(build(),null,2);}
    function download(){var json=commentsJSON();var out=document.getElementById('out');out.value=json;out.className='out shown';dirty=false;if(dirtyNote){dirtyNote.textContent='';}
      try{var blob=new Blob([json],{type:'application/json'});var a=document.createElement('a');a.href=URL.createObjectURL(blob);a.download=data.comments_file_name;document.body.appendChild(a);a.click();setTimeout(function(){URL.revokeObjectURL(a.href);a.remove();},2000);}catch(e){}}
    window.addEventListener('beforeunload',function(e){if(dirty){e.preventDefault();e.returnValue='';}});
    window.finalierReview={data:data,commentsJSON:commentsJSON,setComment:function(id,t){comments[id]=t;},setGeneral:function(t){general=t;}};
    render();})();
    """
}
