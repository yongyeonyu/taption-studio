import Foundation
import BOKKIBYOA

@main
enum HubOffersTest {
    @MainActor static func main() async throws {
        let tools = ["canvas_ratio", "canvas_resolution", "toggle_bold"]
        let allowed: Set<String> = ["canvas_ratio", "toggle_bold"]
        guard EditorHubOffers.inputChoices(tools, allowed: allowed) == ["canvas_ratio"],
              EditorHubOffers.inputChoices(tools, allowed: []).isEmpty else {
            print("Unexpected input tool outside app permission")
            exit(1)
        }
        precondition(BYOAManagement.openURL(product: "finalier")?.absoluteString == "bokkibyoa://manage/finalier")
        precondition(EditorAgentTool.accepts("canvas_ratio", value: "5:4"))
        precondition(EditorAgentTool.accepts("canvas_ratio", value: "fill"))
        precondition(EditorAgentTool.accepts("canvas_resolution", value: "1280x828"))
        precondition(!EditorAgentTool.accepts("canvas_resolution", value: "8192x8192"))
        precondition(!EditorAgentTool.accepts("canvas_ratio", value: "0:4"))
        precondition(EditorAgentTool.accepts("translation_target", value: "remove:ko"))
        precondition(!EditorAgentTool.accepts("translation_target", value: "remove:*"))
        let owner = NSObject()
        let results = AsyncStream<Bool>.makeStream()
        let callback: @Sendable (Bool) async -> Void = { success in
            results.continuation.yield(success)
        }
        var reader = results.stream.makeAsyncIterator()
        func schedule() {
            EditorExportReceipt.$current.withValue(EditorExportReceipt(callback)) {
                EditorExportReceipt.bind(owner, "render")
            }
        }
        schedule()
        EditorExportReceipt.resolve(NSObject(), "render", false)
        EditorExportReceipt.resolve(owner, "different", false)
        EditorExportReceipt.resolve(owner, "render", true)
        EditorExportReceipt.resolve(owner, "render", false)
        let stored = await reader.next()
        precondition(stored == true)
        schedule()
        EditorExportReceipt.resolve(owner, "render", false)
        let failed = await reader.next()
        precondition(failed == false)
        schedule()
        schedule()
        let superseded = await reader.next()
        precondition(superseded == false)
        EditorExportReceipt.resolve(owner, "render", true)
        let replacement = await reader.next()
        precondition(replacement == true)
        print("Receipt owner, slot, success, failure and replacement OK")
        let catalog = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        precondition(catalog.filter(EditorExportReceipt.tracks).count == 10)
        let inputs = ["search_subtitle":"자막", "edit_subtitle":"비공개 입력", "seek_frame":"7", "jump_chapter":"2",
                      "translation_target":"en", "font_size":"40", "canvas_ratio":"16:9", "canvas_resolution":"1080",
                      "decor_text":"가", "decor_bubble":"테스트", "decor_shape":"star", "decor_move":"22,73",
                      "decor_scale":"150", "decor_rotate":"-90", "handwriting":"0,0;50,80", "handwriting_speed":"125"]
        var offers = EditorHubOffers()
        func page(_ index: Int, trim: Bool = true, tool: String = "", value: String = "") {
            offers.replace(tools: catalog, page: index, revision: 5, canTrim: trim, inputTool: tool, value: value)
        }
        var names = Set<String>()
        for index in 0...1 {
            page(index)
            let items = offers.items
            precondition(items.count == (index == 0 ? 50 : 34))
            for item in items {
                precondition(names.insert(item.proposal.tool).inserted)
                precondition(offers.consume(item.proposal) != nil && offers.consume(item.proposal) == nil)
                offers.renew(item.proposal)
                precondition(offers.matching(item.proposal) == nil)
            }
            page(index, trim: false)
            precondition(!offers.items.contains { $0.proposal.tool == "shorten_selected_clip_2s" })
        }
        for (tool, value) in inputs {
            page(2, tool: tool, value: value)
            precondition(offers.items.count == 1 && offers.items[0].value == value)
            let old = offers.items[0].proposal
            precondition(names.insert(old.tool).inserted)
            let encoded = try JSONEncoder().encode(old)
            let fields = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
            precondition(Set(fields.keys) == ["conversation","command","tool","target","options","revision"])
            page(2, tool: tool, value: "")
            precondition(offers.items.isEmpty && offers.matching(old) == nil)
        }
        precondition(names.count == 100 && names == Set(catalog))
        print("100 distinct tools, 50/34 pages, 16 local values, stale offers and duplicate consumption passed")
    }
}
