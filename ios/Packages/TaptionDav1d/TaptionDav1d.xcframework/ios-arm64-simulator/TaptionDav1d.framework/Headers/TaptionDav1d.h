#ifndef TAPTION_DAV1D_H
#define TAPTION_DAV1D_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct TaptionDav1dDecoder TaptionDav1dDecoder;

typedef enum TaptionDav1dPixelLayout {
    TaptionDav1dPixelLayoutMonochrome = 0,
    TaptionDav1dPixelLayoutI420 = 1,
    TaptionDav1dPixelLayoutI422 = 2,
    TaptionDav1dPixelLayoutI444 = 3
} TaptionDav1dPixelLayout;

typedef struct TaptionDav1dPictureView {
    int width;
    int height;
    int bitDepth;
    int layout;
    const uint8_t *planes[3];
    ptrdiff_t strides[2];
    int64_t timestamp;
    int64_t duration;
} TaptionDav1dPictureView;

typedef int (*TaptionDav1dPictureCallback)(
    void *context,
    const TaptionDav1dPictureView *picture
);

const char *taption_dav1d_version(void);

TaptionDav1dDecoder *taption_dav1d_decoder_create(
    int threadCount,
    int maximumFrameDelay
);

void taption_dav1d_decoder_destroy(TaptionDav1dDecoder *decoder);

int taption_dav1d_decoder_decode(
    TaptionDav1dDecoder *decoder,
    const uint8_t *bytes,
    size_t byteCount,
    int64_t timestamp,
    int64_t duration,
    TaptionDav1dPictureCallback callback,
    void *callbackContext
);

int taption_dav1d_decoder_drain(
    TaptionDav1dDecoder *decoder,
    TaptionDav1dPictureCallback callback,
    void *callbackContext
);

#ifdef __cplusplus
}
#endif

#endif
