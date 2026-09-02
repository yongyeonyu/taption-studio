#ifndef TaptionVADRuntimeBridge_h
#define TaptionVADRuntimeBridge_h

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

void *AISSVoiceInputWebRTCVADCreate(int sampleRate, int mode);
void AISSVoiceInputWebRTCVADDestroy(void *handle);
int AISSVoiceInputWebRTCVADProcess(void *handle, const int16_t *samples, size_t sampleCount);

#ifdef __cplusplus
}
#endif

#endif
