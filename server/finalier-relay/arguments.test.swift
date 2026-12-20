import Foundation

@main
enum AgentArgumentTest {
    static func main() {
        let values: [EditorAgentTool:String] = [
            .searchSubtitle:"첫 줄", .editSubtitle:"새 자막\n두 줄", .seekFrame:"20", .jumpChapter:"3",
            .translationTarget:"en-US", .fontSize:"32", .canvasRatio:"16:9", .canvasResolution:"1080",
            .decorText:"테스트", .decorBubble:"안녕하세요", .decorShape:"star", .decorMove:"25,50",
            .decorScale:"120", .decorRotate:"-90", .handwriting:"10,20;20,30;80,80", .handwritingSpeed:"200"
        ]
        let tools = EditorAgentTool.allCases
        precondition(tools.count == 63)
        for tool in tools {
            precondition(EditorAgentTool.accepts(tool.rawValue, value: values[tool]))
            if values[tool] != nil {
                precondition(!EditorAgentTool.accepts(tool.rawValue, value: nil))
            } else {
                precondition(!EditorAgentTool.accepts(tool.rawValue, value: "extra"))
            }
        }
        for (tool, bad) in [(EditorAgentTool.editSubtitle,"\u{202e}test"),(.seekFrame,"-1"),(.decorMove,"50,101"),
            (.decorScale,"9999"),(.decorMove,"nan,50"),(.handwriting,"10,10"),(.handwriting,"0,0;100,101"),
            (.translationTarget,"en/abc"),(.canvasRatio,"free"),(.fontSize,"0"),(.decorText,String(repeating:"가",count:342))] {
            precondition(!EditorAgentTool.accepts(tool.rawValue, value: bad))
        }
        let points = EditorAgentTool.points("0,0;50,25;100,100")!
        precondition(points[1].0 == 0.5 && points[1].1 == 0.25 && points.last?.0 == 1)
        print("63 tools, 16 value formats, invalid arguments and coordinate normalization passed")
    }
}
