#include "TaptionAOMCodecs.h"

#include <algorithm>
#include <climits>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <limits>
#include <memory>
#include <new>
#include <string>
#include <utility>
#include <vector>

#include "aom/aom_codec.h"
#include "aom/aom_encoder.h"
#include "aom/aom_image.h"
#include "aom/aomcx.h"

struct TaptionAOMEncoder {
    struct Packet {
        std::vector<uint8_t> bytes;
        int64_t timestamp = 0;
        int64_t duration = 0;
        int keyFrame = 0;
    };

    aom_codec_ctx_t codec = {};
    aom_codec_enc_cfg_t configuration = {};
    aom_image_t image = {};
    bool codecInitialized = false;
    bool imageAllocated = false;
    bool flushing = false;
    bool finished = false;
    bool hasTimestamp = false;
    int64_t lastTimestamp = 0;
    std::deque<Packet> packets;
    Packet currentPacket;
    std::vector<uint8_t> codecPrivate;
    std::string lastError;
};

namespace {

thread_local std::string openError;

TaptionAOMEncoder *failOpen(const char *message) {
    openError = message;
    return nullptr;
}

void setError(TaptionAOMEncoder *encoder, const std::string &message) {
    if (encoder != nullptr) {
        encoder->lastError = message;
    }
}

void setCodecError(TaptionAOMEncoder *encoder, const char *operation) {
    if (encoder == nullptr) {
        return;
    }
    const char *detail = aom_codec_error_detail(&encoder->codec);
    const char *error = aom_codec_error(&encoder->codec);
    std::string message = operation;
    message += ": ";
    message += error != nullptr ? error : "libaom returned an unknown error";
    if (detail != nullptr && detail[0] != '\0') {
        message += " (";
        message += detail;
        message += ")";
    }
    setError(encoder, message);
}

bool validConfiguration(const TaptionAOMEncoderConfiguration &configuration) {
    if (configuration.width <= 0 || configuration.height <= 0 ||
        (configuration.width & 1) != 0 || (configuration.height & 1) != 0) {
        return false;
    }
    if (configuration.timebaseNumerator <= 0 ||
        configuration.timebaseDenominator <= 0 || configuration.profile < 0 ||
        configuration.profile > 2 ||
        (configuration.bitDepth != 8 && configuration.bitDepth != 10 &&
         configuration.bitDepth != 12) ||
        configuration.colorPrimaries < 0 || configuration.colorPrimaries > 255 ||
        configuration.transferCharacteristics < 0 ||
        configuration.transferCharacteristics > 255 ||
        configuration.matrixCoefficients < 0 ||
        configuration.matrixCoefficients > 255 ||
        configuration.colorRange < 0 || configuration.colorRange > 1 ||
        (configuration.rateControlMode != 0 &&
         configuration.rateControlMode != 1) || configuration.speed < 0 ||
        configuration.speed > 9) {
        return false;
    }
    if (configuration.rateControlMode == 0) {
        return configuration.targetBitrateBitsPerSecond > 0;
    }
    return configuration.constantRateFactor >= 0 &&
           configuration.constantRateFactor <= 63;
}

void freeGlobalHeaders(TaptionAOMEncoder *encoder) {
    aom_fixed_buf_t *headers = aom_codec_get_global_headers(&encoder->codec);
    if (headers == nullptr) {
        return;
    }
    if (headers->buf != nullptr && headers->sz > 0) {
        const auto *bytes = static_cast<const uint8_t *>(headers->buf);
        encoder->codecPrivate.assign(bytes, bytes + headers->sz);
    }
    std::free(headers->buf);
    std::free(headers);
}

bool collectPackets(TaptionAOMEncoder *encoder) {
    aom_codec_iter_t iterator = nullptr;
    const aom_codec_cx_pkt_t *packet = nullptr;
    while ((packet = aom_codec_get_cx_data(&encoder->codec, &iterator)) != nullptr) {
        if (packet->kind != AOM_CODEC_CX_FRAME_PKT) {
            continue;
        }
        if (packet->data.frame.buf == nullptr || packet->data.frame.sz == 0 ||
            packet->data.frame.pts < 0 ||
            packet->data.frame.duration == 0 ||
            packet->data.frame.duration >
                static_cast<unsigned long>(std::numeric_limits<int64_t>::max())) {
            setError(encoder, "libaom returned an invalid AV1 frame packet.");
            return false;
        }
        const auto *bytes = static_cast<const uint8_t *>(packet->data.frame.buf);
        TaptionAOMEncoder::Packet frame;
        frame.bytes.assign(bytes, bytes + packet->data.frame.sz);
        frame.timestamp = static_cast<int64_t>(packet->data.frame.pts);
        frame.duration = static_cast<int64_t>(packet->data.frame.duration);
        frame.keyFrame = (packet->data.frame.flags & AOM_FRAME_IS_KEY) != 0 ? 1 : 0;
        encoder->packets.push_back(std::move(frame));
    }
    return true;
}

bool copyPlane(
    uint8_t *destination,
    int destinationStride,
    const uint8_t *source,
    int sourceStride,
    int rowBytes,
    int rowCount
) {
    if (source == nullptr || sourceStride < rowBytes || destination == nullptr ||
        destinationStride < rowBytes || rowBytes <= 0 || rowCount <= 0) {
        return false;
    }
    for (int row = 0; row < rowCount; ++row) {
        std::memcpy(
            destination + static_cast<size_t>(row) * destinationStride,
            source + static_cast<size_t>(row) * sourceStride,
            static_cast<size_t>(rowBytes)
        );
    }
    return true;
}

int encode(
    TaptionAOMEncoder *encoder,
    aom_image_t *image,
    aom_codec_pts_t timestamp,
    unsigned long duration,
    aom_codec_frame_flags_t flags
) {
    const aom_codec_err_t result = aom_codec_encode(
        &encoder->codec,
        image,
        timestamp,
        duration,
        flags
    );
    if (result != AOM_CODEC_OK) {
        setCodecError(encoder, "AV1 encode failed");
        return -2;
    }
    if (!collectPackets(encoder)) {
        return -3;
    }
    return 0;
}

}  // namespace

const char *taption_aom_version(void) {
    return aom_codec_version_str();
}

TaptionAOMEncoder *taption_aom_encoder_open(
    const TaptionAOMEncoderConfiguration *configuration
) {
    openError.clear();
    if (configuration == nullptr || !validConfiguration(*configuration)) {
        return failOpen("The AV1 encoder configuration is invalid.");
    }

    std::unique_ptr<TaptionAOMEncoder> encoder(new (std::nothrow) TaptionAOMEncoder());
    if (!encoder) {
        return failOpen("Could not allocate the AV1 encoder.");
    }

    aom_codec_err_t result = aom_codec_enc_config_default(
        aom_codec_av1_cx(),
        &encoder->configuration,
        AOM_USAGE_GOOD_QUALITY
    );
    if (result != AOM_CODEC_OK) {
        return failOpen("libaom could not create an AV1 encoder configuration.");
    }
    encoder->configuration.g_w = static_cast<unsigned int>(configuration->width);
    encoder->configuration.g_h = static_cast<unsigned int>(configuration->height);
    encoder->configuration.g_profile = static_cast<unsigned int>(configuration->profile);
    encoder->configuration.g_bit_depth =
        static_cast<aom_bit_depth_t>(configuration->bitDepth);
    encoder->configuration.g_input_bit_depth =
        static_cast<unsigned int>(configuration->bitDepth);
    encoder->configuration.g_timebase.num = configuration->timebaseNumerator;
    encoder->configuration.g_timebase.den = configuration->timebaseDenominator;
    encoder->configuration.g_threads = 1;
    encoder->configuration.g_lag_in_frames = 0;
    encoder->configuration.g_pass = AOM_RC_ONE_PASS;
    if (configuration->rateControlMode == 0) {
        const int bitrate = std::max(1, configuration->targetBitrateBitsPerSecond / 1000);
        encoder->configuration.rc_end_usage = AOM_VBR;
        encoder->configuration.rc_target_bitrate = static_cast<unsigned int>(bitrate);
    } else {
        encoder->configuration.rc_end_usage = AOM_Q;
        encoder->configuration.rc_min_quantizer =
            static_cast<unsigned int>(configuration->constantRateFactor);
        encoder->configuration.rc_max_quantizer =
            static_cast<unsigned int>(configuration->constantRateFactor);
    }

    result = aom_codec_enc_init(
        &encoder->codec,
        aom_codec_av1_cx(),
        &encoder->configuration,
        configuration->bitDepth > 8 ? AOM_CODEC_USE_HIGHBITDEPTH : 0
    );
    if (result != AOM_CODEC_OK) {
        return failOpen("libaom could not initialize the AV1 encoder.");
    }
    encoder->codecInitialized = true;
    if (aom_codec_control(&encoder->codec, AOME_SET_CPUUSED, configuration->speed) !=
        AOM_CODEC_OK) {
        setCodecError(encoder.get(), "Could not configure AV1 speed");
        openError = encoder->lastError;
        aom_codec_destroy(&encoder->codec);
        encoder->codecInitialized = false;
        return nullptr;
    }

    const struct {
        int control;
        int value;
        const char *operation;
    } colorControls[] = {
        { AV1E_SET_COLOR_PRIMARIES, configuration->colorPrimaries,
          "Could not configure AV1 color primaries" },
        { AV1E_SET_TRANSFER_CHARACTERISTICS, configuration->transferCharacteristics,
          "Could not configure AV1 transfer characteristics" },
        { AV1E_SET_MATRIX_COEFFICIENTS, configuration->matrixCoefficients,
          "Could not configure AV1 matrix coefficients" },
        { AV1E_SET_COLOR_RANGE, configuration->colorRange,
          "Could not configure AV1 color range" }
    };
    for (const auto &control : colorControls) {
        if (aom_codec_control(&encoder->codec, control.control, control.value) != AOM_CODEC_OK) {
            setCodecError(encoder.get(), control.operation);
            openError = encoder->lastError;
            aom_codec_destroy(&encoder->codec);
            encoder->codecInitialized = false;
            return nullptr;
        }
    }

    const aom_img_fmt_t format = configuration->bitDepth > 8
        ? AOM_IMG_FMT_I42016
        : AOM_IMG_FMT_I420;
    if (aom_img_alloc(
            &encoder->image,
            format,
            static_cast<unsigned int>(configuration->width),
            static_cast<unsigned int>(configuration->height),
            16
        ) == nullptr) {
        setError(encoder.get(), "libaom could not allocate the AV1 input image.");
        openError = encoder->lastError;
        aom_codec_destroy(&encoder->codec);
        encoder->codecInitialized = false;
        return nullptr;
    }
    encoder->imageAllocated = true;
    encoder->image.bit_depth = static_cast<unsigned int>(configuration->bitDepth);
    encoder->image.cp = static_cast<aom_color_primaries_t>(configuration->colorPrimaries);
    encoder->image.tc = static_cast<aom_transfer_characteristics_t>(configuration->transferCharacteristics);
    encoder->image.mc = static_cast<aom_matrix_coefficients_t>(configuration->matrixCoefficients);
    encoder->image.range = static_cast<aom_color_range_t>(configuration->colorRange);
    freeGlobalHeaders(encoder.get());
    return encoder.release();
}

const char *taption_aom_encoder_last_error(const TaptionAOMEncoder *encoder) {
    if (encoder == nullptr) {
        return openError.c_str();
    }
    return encoder->lastError.c_str();
}

const char *taption_aom_last_open_error(void) {
    return openError.c_str();
}

const uint8_t *taption_aom_encoder_codec_private(
    const TaptionAOMEncoder *encoder,
    size_t *byteCount
) {
    if (byteCount != nullptr) {
        *byteCount = encoder == nullptr ? 0 : encoder->codecPrivate.size();
    }
    if (encoder == nullptr || encoder->codecPrivate.empty()) {
        return nullptr;
    }
    return encoder->codecPrivate.data();
}

int taption_aom_encoder_encode_i420(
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
) {
    if (encoder == nullptr || encoder->finished || encoder->flushing) {
        return -1;
    }
    if (timestamp < 0 || duration <= 0 ||
        static_cast<uint64_t>(duration) >
            static_cast<uint64_t>(std::numeric_limits<unsigned long>::max()) ||
        (encoder->hasTimestamp && timestamp <= encoder->lastTimestamp) ||
        (forceKeyFrame != 0 && forceKeyFrame != 1)) {
        setError(encoder, "The AV1 frame timestamp, duration, or key-frame flag is invalid.");
        return -1;
    }

    const int bytesPerSample = encoder->configuration.g_bit_depth > 8 ? 2 : 1;
    const int width = static_cast<int>(encoder->configuration.g_w);
    const int height = static_cast<int>(encoder->configuration.g_h);
    const int chromaWidth = width / 2;
    const int chromaHeight = height / 2;
    if (!copyPlane(
            encoder->image.planes[AOM_PLANE_Y],
            encoder->image.stride[AOM_PLANE_Y],
            yPlane,
            yStrideBytes,
            width * bytesPerSample,
            height
        ) || !copyPlane(
            encoder->image.planes[AOM_PLANE_U],
            encoder->image.stride[AOM_PLANE_U],
            uPlane,
            uStrideBytes,
            chromaWidth * bytesPerSample,
            chromaHeight
        ) || !copyPlane(
            encoder->image.planes[AOM_PLANE_V],
            encoder->image.stride[AOM_PLANE_V],
            vPlane,
            vStrideBytes,
            chromaWidth * bytesPerSample,
            chromaHeight
        )) {
        setError(encoder, "The AV1 I420 planes or strides are invalid.");
        return -1;
    }

    const int result = encode(
        encoder,
        &encoder->image,
        timestamp,
        static_cast<unsigned long>(duration),
        forceKeyFrame == 1 ? AOM_EFLAG_FORCE_KF : 0
    );
    if (result == 0) {
        encoder->hasTimestamp = true;
        encoder->lastTimestamp = timestamp;
    }
    return result;
}

int taption_aom_encoder_flush(TaptionAOMEncoder *encoder) {
    if (encoder == nullptr || encoder->finished) {
        return -1;
    }
    encoder->flushing = true;
    const int result = encode(
        encoder,
        nullptr,
        0,
        0,
        0
    );
    if (result != 0) {
        return result;
    }
    if (encoder->packets.empty()) {
        encoder->finished = true;
    }
    return 0;
}

int taption_aom_encoder_next_packet(
    TaptionAOMEncoder *encoder,
    TaptionAOMPacketView *packet
) {
    if (encoder == nullptr || packet == nullptr) {
        return -1;
    }
    if (encoder->packets.empty()) {
        return 0;
    }
    encoder->currentPacket = std::move(encoder->packets.front());
    encoder->packets.pop_front();
    packet->bytes = encoder->currentPacket.bytes.data();
    packet->byteCount = encoder->currentPacket.bytes.size();
    packet->timestamp = encoder->currentPacket.timestamp;
    packet->duration = encoder->currentPacket.duration;
    packet->keyFrame = encoder->currentPacket.keyFrame;
    return 1;
}

void taption_aom_encoder_close(TaptionAOMEncoder *encoder) {
    if (encoder == nullptr) {
        return;
    }
    if (encoder->imageAllocated) {
        aom_img_free(&encoder->image);
    }
    if (encoder->codecInitialized) {
        aom_codec_destroy(&encoder->codec);
    }
    delete encoder;
}
