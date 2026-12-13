#ifndef TAPTION_WEBRTC_APM_BRIDGE_H
#define TAPTION_WEBRTC_APM_BRIDGE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void *TaptionWebRTCAPMHandle;

TaptionWebRTCAPMHandle taption_webrtc_apm_create(int sample_rate_hz, int suppression_level);
void taption_webrtc_apm_destroy(TaptionWebRTCAPMHandle handle);
int taption_webrtc_apm_process_10ms(
    TaptionWebRTCAPMHandle handle,
    int16_t *samples,
    size_t sample_count
);
int taption_webrtc_apm_samples_per_frame(TaptionWebRTCAPMHandle handle);

#ifdef __cplusplus
}
#endif

#endif
