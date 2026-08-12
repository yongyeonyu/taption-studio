/// Contract version of the independently sealed waveform runtime binary.
///
/// This is intentionally separate from `TaptionCoreEngineVersion`: the source
/// package can add unrelated public policies without relabeling an unchanged
/// waveform XCFramework.
enum TaptionWaveformRuntimeVersion {
    static let current = "01.09.00"
}
