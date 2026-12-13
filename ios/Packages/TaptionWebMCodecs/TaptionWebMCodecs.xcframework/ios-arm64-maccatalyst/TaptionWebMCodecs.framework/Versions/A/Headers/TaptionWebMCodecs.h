#ifndef TAPTION_WEBM_CODECS_H
#define TAPTION_WEBM_CODECS_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct TaptionWebMDecoder TaptionWebMDecoder;
typedef struct TaptionWebMMuxer TaptionWebMMuxer;
typedef struct TaptionOpusEncoder TaptionOpusEncoder;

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
    int videoBitDepth;
    int videoColorPrimaries;
    int videoTransferCharacteristics;
    int videoMatrixCoefficients;
    int videoColorRange;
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

typedef struct TaptionWebMMuxerConfiguration {
    int width;
    int height;
    int64_t defaultVideoDurationNanoseconds;
    int videoBitDepth;
    int videoColorPrimaries;
    int videoTransferCharacteristics;
    int videoMatrixCoefficients;
    int videoColorRange;
    const uint8_t *av1CodecPrivate;
    size_t av1CodecPrivateByteCount;
    int audioChannels;
    int audioSampleRate;
    const uint8_t *opusCodecPrivate;
    size_t opusCodecPrivateByteCount;
} TaptionWebMMuxerConfiguration;

typedef struct TaptionOpusEncoderConfiguration {
    int channels;
    int sampleRate;
    int application;
    int bitrateBitsPerSecond;
    int frameDurationMilliseconds;
} TaptionOpusEncoderConfiguration;

typedef struct TaptionOpusPacketView {
    const uint8_t *bytes;
    size_t byteCount;
    int64_t timestampNanoseconds;
    int64_t discardPaddingNanoseconds;
} TaptionOpusPacketView;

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

TaptionWebMMuxer *taption_webm_muxer_open(
    const char *path,
    const TaptionWebMMuxerConfiguration *configuration
);

const char *taption_webm_muxer_last_error(const TaptionWebMMuxer *muxer);
const char *taption_webm_muxer_last_open_error(void);

const char *taption_opus_encoder_last_open_error(void);

TaptionOpusEncoder *taption_opus_encoder_open(
    const TaptionOpusEncoderConfiguration *configuration
);

const char *taption_opus_encoder_last_error(const TaptionOpusEncoder *encoder);

const uint8_t *taption_opus_encoder_codec_private(
    const TaptionOpusEncoder *encoder,
    size_t *byteCount
);

int taption_opus_encoder_encode_s16(
    TaptionOpusEncoder *encoder,
    const int16_t *interleavedSamples,
    int frameCount,
    int64_t timestampNanoseconds
);

int taption_opus_encoder_flush(TaptionOpusEncoder *encoder);

int taption_opus_encoder_next_packet(
    TaptionOpusEncoder *encoder,
    TaptionOpusPacketView *packet
);

void taption_opus_encoder_close(TaptionOpusEncoder *encoder);

int taption_webm_muxer_add_av1_frame(
    TaptionWebMMuxer *muxer,
    const uint8_t *bytes,
    size_t byteCount,
    int64_t timestampNanoseconds,
    int keyFrame
);

int taption_webm_muxer_add_opus_frame(
    TaptionWebMMuxer *muxer,
    const uint8_t *bytes,
    size_t byteCount,
    int64_t timestampNanoseconds,
    int64_t discardPaddingNanoseconds
);

int taption_webm_muxer_finalize(TaptionWebMMuxer *muxer);

void taption_webm_muxer_close(TaptionWebMMuxer *muxer);

#ifdef __cplusplus
}
#endif

#endif
