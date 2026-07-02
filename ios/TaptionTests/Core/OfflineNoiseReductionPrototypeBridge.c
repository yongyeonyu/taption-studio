#include "OfflineNoiseReductionPrototypeBridge.h"

#include <limits.h>
#include <stdlib.h>

static const int AISSOfflineNoiseReductionPrototypeSampleRate = 48000;
static const size_t AISSOfflineNoiseReductionPrototypeFrameSize = 480;
static const int16_t AISSOfflineNoiseReductionPrototypeNoiseFloor = 512;

static int16_t AISSClampInt16(int32_t value, size_t *clippedSampleCount) {
    if (value > INT16_MAX) {
        if (clippedSampleCount != NULL) {
            *clippedSampleCount += 1;
        }
        return INT16_MAX;
    }
    if (value < INT16_MIN) {
        if (clippedSampleCount != NULL) {
            *clippedSampleCount += 1;
        }
        return INT16_MIN;
    }
    return (int16_t)value;
}

int AISSOfflineNoiseReductionPrototypeProcess48kMonoInt16(
    const int16_t *input,
    size_t inputSampleCount,
    int16_t *output,
    size_t outputCapacity,
    AISSOfflineNoiseReductionPrototypeSummary *summary
) {
    if (summary != NULL) {
        summary->sampleRate = AISSOfflineNoiseReductionPrototypeSampleRate;
        summary->frameSize = AISSOfflineNoiseReductionPrototypeFrameSize;
        summary->inputSampleCount = inputSampleCount;
        summary->outputSampleCount = 0;
        summary->processedFrameCount = inputSampleCount / AISSOfflineNoiseReductionPrototypeFrameSize;
        summary->tailSampleCount = inputSampleCount % AISSOfflineNoiseReductionPrototypeFrameSize;
        summary->lowEnergyMutedSampleCount = 0;
        summary->clippedSampleCount = 0;
    }

    if (inputSampleCount == 0) {
        return 0;
    }
    if (input == NULL || output == NULL) {
        return -1;
    }
    if (outputCapacity < inputSampleCount) {
        return -2;
    }

    size_t lowEnergyMutedSampleCount = 0;
    size_t clippedSampleCount = 0;
    for (size_t index = 0; index < inputSampleCount; index += 1) {
        int32_t sample = input[index];
        if (abs(sample) <= AISSOfflineNoiseReductionPrototypeNoiseFloor) {
            output[index] = 0;
            lowEnergyMutedSampleCount += 1;
        } else {
            output[index] = AISSClampInt16(sample, &clippedSampleCount);
        }
    }

    if (summary != NULL) {
        summary->outputSampleCount = inputSampleCount;
        summary->lowEnergyMutedSampleCount = lowEnergyMutedSampleCount;
        summary->clippedSampleCount = clippedSampleCount;
    }
    return 0;
}
