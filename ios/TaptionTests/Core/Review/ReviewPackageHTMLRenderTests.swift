import Foundation
import Testing
import WebKit
@testable import Taption

/// `REVPKG1104`: the generated page really opens, its script runs under the
/// page's own CSP, a hostile subtitle renders as text, and Save produces the
/// JSON the app imports. Headless `WKWebView`, no network.
@MainActor
struct ReviewPackageHTMLRenderTests {
    private final class Loader: NSObject, WKNavigationDelegate {
        var continuation: CheckedContinuation<Bool, Never>?
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            continuation?.resume(returning: true)
            continuation = nil
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            continuation?.resume(returning: false)
            continuation = nil
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            continuation?.resume(returning: false)
            continuation = nil
        }
    }

    private func load(_ html: String) async -> (WKWebView, Loader, Bool) {
        let configuration = WKWebViewConfiguration()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 1200), configuration: configuration)
        let loader = Loader()
        webView.navigationDelegate = loader
        let finished = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            loader.continuation = continuation
            webView.loadHTMLString(html, baseURL: nil)
        }
        return (webView, loader, finished)
    }

    private func evaluate(_ webView: WKWebView, _ script: String) async throws -> Any? {
        try await webView.evaluateJavaScript(script)
    }

    @Test func pageRendersCuesEscapesHostileTextAndSavesImportableJSON() async throws {
        let (source, ids) = ReviewPackageBuilderTests.source()
        var copy = ReviewPackageCopy()
        copy.language = "ko"
        copy.saveButton = "코멘트 저장"
        let document = ReviewPackageBuilder.makeDocument(
            source: source, options: ReviewPackageOptions(includesCaptions: true), copy: copy
        )
        let (webView, _, finished) = await load(document.html)
        #expect(finished, "navigation must finish")

        #expect(try await evaluate(webView, "document.documentElement.lang") as? String == "ko")
        #expect(try await evaluate(webView, "document.querySelectorAll('article.cue').length") as? Int == 2)
        #expect(try await evaluate(webView, "document.scripts.length") as? Int == 2)
        #expect(try await evaluate(webView, "document.querySelectorAll('img, iframe, object, embed, link').length") as? Int == 0)
        #expect(try await evaluate(webView, "typeof window.finalierReview") as? String == "object", "the page script ran under its CSP")
        #expect(try await evaluate(webView, "document.getElementById('save').textContent") as? String == "코멘트 저장")
        let hostileText = try await evaluate(
            webView, "document.querySelector('article.cue[data-segment=\"\(ids[1].uuidString)\"] .text').textContent"
        ) as? String
        #expect(hostileText == ReviewPackageBuilderTests.hostile, "hostile subtitle is text, not markup")
        #expect(try await evaluate(webView, "document.querySelector('h1').textContent") as? String == source.projectName)
        let timecode = try await evaluate(
            webView, "document.querySelector('article.cue[data-segment=\"\(ids[0].uuidString)\"] button.tc').textContent"
        ) as? String
        #expect(timecode == "\(document.cues[0].startTimecode) → \(document.cues[0].endTimecode)")

        // Write a comment through the same code path a key press takes, then Save.
        _ = try await evaluate(webView, """
        (function(){var ta=document.querySelector('article.cue[data-segment="\(ids[0].uuidString)"] textarea.comment');
        ta.value='Please shorten this line';ta.dispatchEvent(new Event('input'));
        document.getElementById('reviewer').value='Dana';
        var g=document.getElementById('general');g.value='Overall good';g.dispatchEvent(new Event('input'));
        return true;})()
        """)
        let json = try #require(try await evaluate(webView, "window.finalierReview.commentsJSON()") as? String)
        let file = try ReviewCommentCodec.decode(Data(json.utf8), expectedProjectID: source.projectID)
        #expect(file.reviewer == "Dana")
        #expect(file.rejectedCount == 0)
        #expect(file.comments.count == 2)
        let anchored = try #require(file.comments.first { $0.isAnchored })
        #expect(anchored.segmentID == ids[0])
        #expect(anchored.startFrame == 10 && anchored.endFrame == 50)
        #expect(anchored.textHash == document.cues[0].textHash)
        #expect(anchored.text == "Please shorten this line")
        #expect(file.comments.first { !$0.isAnchored }?.text == "Overall good")
        #expect(file.packageID == document.packageID)
        let records = ReviewCommentReconciler.records(
            comments: file.comments, reviewer: file.reviewer, importedAt: Date(),
            projectID: source.projectID, segments: source.segments, fps: source.fps
        )
        #expect(records.map(\.status) == [.current, .general])
        // Save also mirrors the JSON into the fallback box.
        _ = try await evaluate(webView, "document.getElementById('save').click(); true")
        #expect(try await evaluate(webView, "document.getElementById('out').value.length > 0") as? Bool == true)
        // Wrong project: the same file is refused by another project.
        #expect(throws: ReviewCommentDecodeError.self) {
            try ReviewCommentCodec.decode(Data(json.utf8), expectedProjectID: UUID())
        }
    }

    @Test func pageWithoutCaptionsShowsNoCaptionTextNode() async throws {
        let (source, _) = ReviewPackageBuilderTests.source()
        let document = ReviewPackageBuilder.makeDocument(source: source, options: ReviewPackageOptions(), copy: ReviewPackageCopy())
        let (webView, _, finished) = await load(document.html)
        #expect(finished)
        #expect(try await evaluate(webView, "document.querySelectorAll('article.cue').length") as? Int == 2)
        #expect(try await evaluate(webView, "document.querySelectorAll('.text, .speaker').length") as? Int == 0)
        #expect(try await evaluate(webView, "document.body.textContent.indexOf('Confidential')") as? Int == -1)
        #expect(try await evaluate(webView, "document.querySelectorAll('.findings li').length") as? Int == 1)
    }
}
