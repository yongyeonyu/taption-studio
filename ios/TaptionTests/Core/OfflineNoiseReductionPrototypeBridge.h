#ifndef OfflineNoiseReductionPrototypeBridge_h
#define OfflineNoiseReductionPrototypeBridge_h

#include <stddef.h>
#include <stdint.h>

typedef struct AISSOfflineNoiseReductionPrototypeSummary {
    int sampleRate;
    size_t frameSize;
    size_t inputSampleCount;
    size_t outputSampleCount;
    size_t processedFrameCount;
    size_t tailSampleCount;
    size_t lowEnergyMutedSampleCount;
    size_t clippedSampleCount;
} AISSOfflineNoiseReductionPrototypeSummary;

int AISSOfflineNoiseReductionPrototypeProcess48kMonoInt16(
    const int16_t *input,
    size_t inputSampleCount,
    int16_t *output,
    size_t outputCapacity,
    AISSOfflineNoiseReductionPrototypeSummary *summary
);

#endif
