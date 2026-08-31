import Foundation
import TaptionSpeechServerCore

private struct JSONLResponse: Codable {
    let type: String
    let status: String
    let jobID: String?
    let error: String?
    let detail: String?
    let requiredRoutes: [String]?
}

private struct UnavailableStudioRuntimeAdapter: TaptionSpeechServerRouteAdapter {
    func runVAD(request: TaptionSpeechServerRequest) async throws -> TaptionSpeechServerVADResult {
        throw TaptionSpeechServerError.runtimeAdapterUnavailable
    }

    func runWhisper(
        request: TaptionSpeechServerRequest,
        vad: TaptionSpeechServerVADResult
    ) async throws -> TaptionSpeechServerRecognitionResult {
        throw TaptionSpeechServerError.runtimeAdapterUnavailable
    }

    func packageAndRefine(
        request: TaptionSpeechServerRequest,
        vad: TaptionSpeechServerVADResult,
        recognition: TaptionSpeechServerRecognitionResult
    ) async throws -> TaptionSpeechServerResult {
        throw TaptionSpeechServerError.runtimeAdapterUnavailable
    }
}

private let requiredRoutes = [
    "AudioSpeechRegionExtractor",
    "WhisperKitRecognitionRuntime",
    "WhisperSubtitlePackagingPolicy",
    "SubtitleTimingRefinementPipeline"
]

private func write(_ response: JSONLResponse) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    if let data = try? encoder.encode(response), let line = String(data: data, encoding: .utf8) {
        print(line)
    }
}

private func preflight() -> Never {
    write(JSONLResponse(
        type: "preflight",
        status: "error",
        jobID: nil,
        error: "runtime_adapter_unavailable",
        detail: "This standalone package is not linked to Studio's app target; no WhisperKit/VAD/packaging/refinement runtime is available.",
        requiredRoutes: requiredRoutes
    ))
    exit(2)
}

if CommandLine.arguments.dropFirst().contains("--preflight") {
    preflight()
}

let pipeline = TaptionSpeechServerPipeline(route: UnavailableStudioRuntimeAdapter())
let decoder = JSONDecoder()

for line in FileHandle.standardInput.readDataToEndOfFile()
    .split(separator: 10)
    .map(String.init)
    .filter({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
    do {
        let request = try decoder.decode(TaptionSpeechServerRequest.self, from: Data(line.utf8))
        do {
            _ = try await pipeline.run(request: request)
            write(JSONLResponse(type: "job", status: "completed", jobID: request.jobID, error: nil, detail: nil, requiredRoutes: nil))
        } catch let error as TaptionSpeechServerError {
            write(JSONLResponse(type: "job", status: "error", jobID: request.jobID, error: String(describing: error), detail: "Studio runtime adapter is not linked to this standalone executable.", requiredRoutes: requiredRoutes))
        } catch {
            write(JSONLResponse(type: "job", status: "error", jobID: request.jobID, error: "runtime_error", detail: String(describing: error), requiredRoutes: nil))
        }
    } catch {
        write(JSONLResponse(type: "job", status: "error", jobID: nil, error: "invalid_jsonl_request", detail: String(describing: error), requiredRoutes: nil))
    }
}
