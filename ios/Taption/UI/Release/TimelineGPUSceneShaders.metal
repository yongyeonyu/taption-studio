#include <metal_stdlib>
using namespace metal;

struct TimelineGPUVertexOutput {
    float4 position [[position]];
    float4 color;
};

struct TimelineGPUWaveformUniforms {
    float4 viewportTransform;
    float4 sourceGeometry;
    float4 response;
    float4 clipRange;
    float4 inactiveColor;
    float4 activeColor;
    float4 alphaCurve;
    uint4 drawRange;
};

struct TimelineGPUSolidRectUniforms {
    float4 pixelRect;
    float4 viewportAndScale;
    float4 color;
};

struct TimelineGPUSpeechUniforms {
    float4 viewportTransform;
    float4 verticalAndMode;
    float4 color;
};

static float2 timelineGPUCorner(uint vertexID) {
    constexpr float2 corners[6] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(0.0, 1.0),
        float2(1.0, 0.0),
        float2(1.0, 1.0)
    };
    return corners[min(vertexID, 5u)];
}

static float4 timelineGPUPosition(
    float2 pixel,
    float viewportWidth,
    float viewportHeight
) {
    float2 normalized = float2(
        (pixel.x / max(1.0, viewportWidth)) * 2.0 - 1.0,
        1.0 - (pixel.y / max(1.0, viewportHeight)) * 2.0
    );
    return float4(normalized, 0.0, 1.0);
}

vertex TimelineGPUVertexOutput timelineGPUWaveformVertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    const device float *peaks [[buffer(0)]],
    constant TimelineGPUWaveformUniforms &uniforms [[buffer(1)]]
) {
    uint peakIndex = uniforms.drawRange.x + instanceID;
    uint decimation = max(1u, uniforms.drawRange.y);
    uint peakLimit = max(1u, uniforms.drawRange.z);
    peakIndex = min(peakIndex, peakLimit - 1u);

    float viewportWidth = max(1.0, uniforms.viewportTransform.x);
    float viewportHeight = max(1.0, uniforms.viewportTransform.y);
    float contentOffset = uniforms.viewportTransform.z;
    float contentWidth = max(viewportWidth, uniforms.viewportTransform.w);
    float sourcePeakCount = max(1.0, uniforms.sourceGeometry.x);
    float displayScale = max(1.0, uniforms.sourceGeometry.z);
    float columnMultiplier = max(0.05, uniforms.sourceGeometry.w);
    float sourceCenter =
        (float(peakIndex * decimation) + float(decimation) * 0.5)
        / sourcePeakCount;
    float centerX = contentOffset + sourceCenter * contentWidth;
    float physicalPixel = 1.0 / displayScale;
    float barWidth = max(
        physicalPixel,
        contentWidth * float(decimation) / sourcePeakCount
            * columnMultiplier
    );

    float rawPeak = clamp(peaks[peakIndex], 0.0, 1.0);
    float floorValue = clamp(uniforms.response.x, 0.0, 0.99);
    float adjustedPeak = rawPeak > floorValue
        ? clamp(
            (rawPeak - floorValue) / max(0.0001, 1.0 - floorValue),
            0.0,
            1.0
        )
        : 0.0;
    float verticalInset = clamp(uniforms.response.z, 0.0, 0.45);
    float availableHeight = max(
        physicalPixel,
        viewportHeight * (1.0 - verticalInset * 2.0)
    );
    float baseAmplitude = availableHeight * 0.44;
    float amplitude = adjustedPeak > 0.0
        ? min(
            max(1.0, baseAmplitude * max(0.0, uniforms.response.y)),
            max(
                1.0,
                pow(adjustedPeak, 0.72)
                    * baseAmplitude
                    * max(0.0, uniforms.response.y)
            )
        )
        : 0.0;
    float halfHeight = min(
        availableHeight * 0.5,
        max(amplitude, physicalPixel * 0.5)
    );
    float2 rectOrigin = float2(
        centerX - barWidth * 0.5,
        viewportHeight * 0.5 - halfHeight
    );
    float2 rectSize = float2(barWidth, halfHeight * 2.0);
    float2 pixel = rectOrigin + timelineGPUCorner(vertexID) * rectSize;

    bool isActive =
        uniforms.clipRange.z > 0.5
        && sourceCenter >= uniforms.clipRange.x
        && sourceCenter < uniforms.clipRange.y;
    float4 color = isActive
        ? uniforms.activeColor
        : uniforms.inactiveColor;
    float opacity = isActive
        ? uniforms.alphaCurve.z
            + uniforms.alphaCurve.w * adjustedPeak
        : uniforms.alphaCurve.x
            + uniforms.alphaCurve.y * adjustedPeak;
    color.a *= clamp(opacity, 0.0, 1.0);

    TimelineGPUVertexOutput output;
    output.position = timelineGPUPosition(
        pixel,
        viewportWidth,
        viewportHeight
    );
    output.color = color;
    return output;
}

vertex TimelineGPUVertexOutput timelineGPUSolidRectVertex(
    uint vertexID [[vertex_id]],
    constant TimelineGPUSolidRectUniforms &uniforms [[buffer(0)]]
) {
    float2 pixel =
        uniforms.pixelRect.xy
        + timelineGPUCorner(vertexID) * uniforms.pixelRect.zw;
    TimelineGPUVertexOutput output;
    output.position = timelineGPUPosition(
        pixel,
        uniforms.viewportAndScale.x,
        uniforms.viewportAndScale.y
    );
    output.color = uniforms.color;
    return output;
}

vertex TimelineGPUVertexOutput timelineGPUSpeechRangeVertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    const device float2 *ranges [[buffer(0)]],
    constant TimelineGPUSpeechUniforms &uniforms [[buffer(1)]]
) {
    float viewportWidth = max(1.0, uniforms.viewportTransform.x);
    float viewportHeight = max(1.0, uniforms.viewportTransform.y);
    float contentOffset = uniforms.viewportTransform.z;
    float contentWidth = max(viewportWidth, uniforms.viewportTransform.w);
    float displayScale = max(1.0, uniforms.verticalAndMode.y);
    float physicalPixel = 1.0 / displayScale;
    float inset = clamp(uniforms.verticalAndMode.x, 0.0, 0.45)
        * viewportHeight;
    float2 range = ranges[instanceID];
    float x0 = contentOffset + range.x * contentWidth;
    float x1 = contentOffset + range.y * contentWidth;
    float y0 = inset + physicalPixel;
    float y1 = viewportHeight - inset - physicalPixel;
    int mode = int(uniforms.verticalAndMode.z + 0.5);
    if (mode == 1) {
        y1 = y0 + physicalPixel;
    } else if (mode == 2) {
        y0 = y1 - physicalPixel;
    } else if (mode == 3) {
        x1 = x0 + physicalPixel;
    } else if (mode == 4) {
        x0 = x1 - physicalPixel;
    }
    float2 origin = float2(x0, y0);
    float2 size = float2(max(physicalPixel, x1 - x0), max(physicalPixel, y1 - y0));
    float2 pixel = origin + timelineGPUCorner(vertexID) * size;
    TimelineGPUVertexOutput output;
    output.position = timelineGPUPosition(
        pixel,
        viewportWidth,
        viewportHeight
    );
    output.color = uniforms.color;
    return output;
}

fragment float4 timelineGPUColorFragment(
    TimelineGPUVertexOutput input [[stage_in]]
) {
    return input.color;
}
