#include "VoiceInputWebRTCVADBridge.h"

#include "ThirdParty/libfvad/include/fvad.h"

void *AISSVoiceInputWebRTCVADCreate(int sampleRate, int mode) {
    Fvad *handle = fvad_new();
    if (handle == NULL) {
        return NULL;
    }
    if (fvad_set_sample_rate(handle, sampleRate) != 0 || fvad_set_mode(handle, mode) != 0) {
        fvad_free(handle);
        return NULL;
    }
    return handle;
}

void AISSVoiceInputWebRTCVADReset(void *handle) {
    if (handle == NULL) {
        return;
    }
    fvad_reset((Fvad *)handle);
}

void AISSVoiceInputWebRTCVADDestroy(void *handle) {
    if (handle == NULL) {
        return;
    }
    fvad_free((Fvad *)handle);
}

int AISSVoiceInputWebRTCVADProcess(void *handle, const int16_t *samples, size_t sampleCount) {
    if (handle == NULL || samples == NULL || sampleCount == 0) {
        return -1;
    }
    int result = fvad_process((Fvad *)handle, samples, sampleCount);
    if (result > 0) {
        return 1;
    }
    return result;
}
