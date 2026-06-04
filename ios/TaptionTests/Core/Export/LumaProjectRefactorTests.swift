import Foundation
import Testing
@testable import Taption

struct LumaProjectRefactorConfig: Codable {
    var inPath: String?
    var srtPath: String?
    var outPath: String?
    
    var videoPath: String?
    var outputDir: String?
}

struct LumaProjectRefactorTests {
    private static var configURL: URL {
        return URL(fileURLWithPath: "/Users/u_mo_c/Downloads/luma_refactor_config.json")
    }
    
    private static func loadConfig() -> LumaProjectRefactorConfig? {
        let url = configURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(LumaProjectRefactorConfig.self, from: data)
        } catch {
            print("Failed to load Luma config from \(url.path): \(error)")
            return nil
        }
    }
    

    
    @Test @MainActor func createNewLumaProject() async throws {
        guard let config = Self.loadConfig(),
              let videoPath = config.videoPath, !videoPath.isEmpty,
              let srtPath = config.srtPath, !srtPath.isEmpty,
              let outputDir = config.outputDir, !outputDir.isEmpty else {
            print("Create Luma project skipped. No valid config found at \(Self.configURL.path).")
            return
        }
        
        let videoURL = URL(fileURLWithPath: videoPath)
        let srtURL = URL(fileURLWithPath: srtPath)
        let outputDirURL = URL(fileURLWithPath: outputDir)
        
        print("Starting LumaFusion new project generation:")
        print("  - Video:        \(videoURL.path)")
        print("  - Subtitles:    \(srtURL.path)")
        print("  - Output Dir:   \(outputDirURL.path)")
        
        // 1. Load video metadata
        let metadata = await VideoFileMetadata.load(from: videoURL)
        
        // Under Swift 6 / concurrency, struct properties on non-Sendable or actor-isolated contexts may be async
        let resolvedDuration = await metadata.duration
        let resolvedFPS = await metadata.fps
        let resolvedResolution = await metadata.resolution
        let resolvedTimecode = await metadata.sourceTimecode
        
        let video = FinalCutProjectExportVideo(
            fileURL: videoURL,
            displayName: videoURL.deletingPathExtension().lastPathComponent,
            duration: resolvedDuration,
            fps: resolvedFPS,
            width: Int(resolvedResolution.width),
            height: Int(resolvedResolution.height),
            sourceTimecode: resolvedTimecode
        )
        
        // 2. Parse subtitles
        let srtContent = try String(contentsOf: srtURL, encoding: .utf8)
        let subtitles = SRTParser.parse(srtContent)
        #expect(!subtitles.isEmpty, "SRT file must contain at least one subtitle segment.")
        
        // 3. Create output directory if it doesn't exist
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: outputDirURL.path) {
            try fileManager.createDirectory(at: outputDirURL, withIntermediateDirectories: true)
        }
        
        // 4. Create project package
        let generatedURLs = try LumaProjectExport.createNewProjectPackage(
            video: video,
            subtitles: subtitles,
            styleSettings: SubtitleStyleSettings(),
            outputDirectoryURL: outputDirURL
        )
        
        #expect(!generatedURLs.isEmpty, "Generated URLs must not be empty.")
        print("LumaFusion project generated successfully!")
        for url in generatedURLs {
            print("  - Generated file: \(url.path)")
            #expect(fileManager.fileExists(atPath: url.path), "Generated file at \(url.path) does not exist.")
        }
    }
}
