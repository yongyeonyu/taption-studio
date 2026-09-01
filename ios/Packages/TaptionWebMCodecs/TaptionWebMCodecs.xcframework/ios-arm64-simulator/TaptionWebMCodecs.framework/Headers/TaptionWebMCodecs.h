#ifndef TAPTION_WEBM_CODECS_H
#define TAPTION_WEBM_CODECS_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct TaptionWebMDecoder TaptionWebMDecoder;

typedef enum TaptionWebMVideoCodec {
    TaptionWebMVideoCodecUnsupported = 0,
    TaptionWebMVideoCodecAV1 = 1,
    TaptionWebMVideoCodecVP8 = 8,
    TaptionWebMVideoCodecVP9 = 9
} TaptionWebMVideoCodec;

typedef enum TaptionWebMAudioCodec {
    TaptionWebMAudioCodecNone = 0,
    TaptionWebMAudioCodecOpus = 1,
    TaptionWebMAudioCodecUnsupported = 2
} TaptionWebMAudioCodec;

typedef struct TaptionWebMMediaInfo {
    int videoCodec;
    int audioCodec;
    int width;
    int height;
    double framesPerSecond;
    int64_t durationNanoseconds;
    int audioChannels;
    int audioSampleRate;
} TaptionWebMMediaInfo;

typedef struct TaptionWebMPictureView {
    int width;
    int height;
    int bitDepth;
    int layout;
    const uint8_t *planes[3];
    ptrdiff_t strides[2];
    int64_t timestampNanoseconds;
    int64_t durationNanoseconds;
} TaptionWebMPictureView;

typedef struct TaptionWebMAudioView {
    const int16_t *interleavedSamples;
    int frameCount;
    int channelCount;
    int sampleRate;
    int64_t timestampNanoseconds;
} TaptionWebMAudioView;

typedef struct TaptionWebMAV1PacketView {
    const uint8_t *bytes;
    size_t byteCount;
    int64_t timestampNanoseconds;
    int64_t durationNanoseconds;
    int keyFrame;
} TaptionWebMAV1PacketView;

typedef int (*TaptionWebMPictureCallback)(
    void *context,
    const TaptionWebMPictureView *picture
);

typedef int (*TaptionWebMAudioCallback)(
    void *context,
    const TaptionWebMAudioView *audio
);

typedef int (*TaptionWebMAV1PacketCallback)(
    void *context,
    const TaptionWebMAV1PacketView *packet
);

const char *taption_libvpx_version(void);
const char *taption_opus_version(void);
const char *taption_libwebm_version(void);
const char *taption_webm_last_open_error(void);

TaptionWebMDecoder *taption_webm_decoder_open(
    const char *path,
    TaptionWebMMediaInfo *mediaInfo
);

const char *taption_webm_decoder_last_error(const TaptionWebMDecoder *decoder);

int taption_webm_decoder_decode(
    TaptionWebMDecoder *decoder,
    TaptionWebMPictureCallback pictureCallback,
    TaptionWebMAudioCallback audioCallback,
    void *callbackContext
);

int taption_webm_decoder_decode_av1(
    TaptionWebMDecoder *decoder,
    TaptionWebMAV1PacketCallback packetCallback,
    TaptionWebMAudioCallback audioCallback,
    void *callbackContext
);

void taption_webm_decoder_close(TaptionWebMDecoder *decoder);

#ifdef __cplusplus
}
#endif

#endif
