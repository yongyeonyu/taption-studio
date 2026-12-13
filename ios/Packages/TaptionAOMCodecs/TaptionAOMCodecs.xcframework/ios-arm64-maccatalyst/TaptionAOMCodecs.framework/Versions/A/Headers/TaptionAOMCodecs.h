#ifndef TAPTION_AOM_CODECS_H
#define TAPTION_AOM_CODECS_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(__GNUC__)
#define TAPTION_AOM_EXPORT __attribute__((visibility("default")))
#else
#define TAPTION_AOM_EXPORT
#endif

typedef struct TaptionAOMEncoder TaptionAOMEncoder;

typedef struct TaptionAOMEncoderConfiguration {
    int width;
    int height;
    int timebaseNumerator;
    int timebaseDenominator;
    int profile;
    int bitDepth;
    int rateControlMode;
    int targetBitrateBitsPerSecond;
    int constantRateFactor;
    int speed;
    int colorPrimaries;
    int transferCharacteristics;
    int matrixCoefficients;
    int colorRange;
} TaptionAOMEncoderConfiguration;

typedef struct TaptionAOMPacketView {
    const uint8_t *bytes;
    size_t byteCount;
    int64_t timestamp;
    int64_t duration;
    int keyFrame;
} TaptionAOMPacketView;

TAPTION_AOM_EXPORT const char *taption_aom_version(void);

TAPTION_AOM_EXPORT const char *taption_aom_last_open_error(void);

TAPTION_AOM_EXPORT TaptionAOMEncoder *taption_aom_encoder_open(
    const TaptionAOMEncoderConfiguration *configuration
);

TAPTION_AOM_EXPORT const char *taption_aom_encoder_last_error(const TaptionAOMEncoder *encoder);

TAPTION_AOM_EXPORT const uint8_t *taption_aom_encoder_codec_private(
    const TaptionAOMEncoder *encoder,
    size_t *byteCount
);

TAPTION_AOM_EXPORT int taption_aom_encoder_encode_i420(
    TaptionAOMEncoder *encoder,
    const uint8_t *yPlane,
    const uint8_t *uPlane,
    const uint8_t *vPlane,
    int yStrideBytes,
    int uStrideBytes,
    int vStrideBytes,
    int64_t timestamp,
    int64_t duration,
    int forceKeyFrame
);

TAPTION_AOM_EXPORT int taption_aom_encoder_flush(TaptionAOMEncoder *encoder);

TAPTION_AOM_EXPORT int taption_aom_encoder_next_packet(
    TaptionAOMEncoder *encoder,
    TaptionAOMPacketView *packet
);

TAPTION_AOM_EXPORT void taption_aom_encoder_close(TaptionAOMEncoder *encoder);

#ifdef __cplusplus
}
#endif

#endif
