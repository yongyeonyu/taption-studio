@_exported import TaptionWaveformRuntime

// Public compatibility aliases keep every existing app adapter and external
// TaptionCoreEngine client source-compatible while the stabilized waveform
// geometry implementation is supplied only by the sealed XCFramework.
public typealias WaveformRasterPixelWindow =
    TaptionWaveformRuntime.WaveformRasterPixelWindow
public typealias WaveformRasterSafeWindowPolicy =
    TaptionWaveformRuntime.WaveformRasterSafeWindowPolicy
public typealias WaveformRetainedPageWindow =
    TaptionWaveformRuntime.WaveformRetainedPageWindow
public typealias WaveformRetainedPageGeometry =
    TaptionWaveformRuntime.WaveformRetainedPageGeometry
public typealias WaveformRetainedPageContentTransform =
    TaptionWaveformRuntime.WaveformRetainedPageContentTransform
public typealias WaveformRetainedPagePresentation =
    TaptionWaveformRuntime.WaveformRetainedPagePresentation
public typealias WaveformRetainedPagePlan =
    TaptionWaveformRuntime.WaveformRetainedPagePlan
