#include "TaptionWebMCodecs.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdint>
#include <cstring>
#include <deque>
#include <limits>
#include <memory>
#include <new>
#include <string>
#include <utility>
#include <vector>

#include "mkvparser/mkvparser.h"
#include "mkvparser/mkvreader.h"
#include "mkvmuxer/mkvmuxer.h"
#include "mkvmuxer/mkvwriter.h"
#include "opus.h"
#include "vpx/vp8dx.h"
#include "vpx/vpx_decoder.h"
#include "vpx/vpx_encoder.h"
#include "vpx/vpx_image.h"

struct TaptionWebMDecoder {
    mkvparser::MkvReader reader;
    std::unique_ptr<mkvparser::Segment> segment;
    const mkvparser::VideoTrack *videoTrack = nullptr;
    const mkvparser::AudioTrack *audioTrack = nullptr;
    long long videoTrackNumber = -1;
    long long audioTrackNumber = -1;
    int videoCodec = TaptionWebMVideoCodecUnsupported;
    int audioCodec = TaptionWebMAudioCodecNone;
    int64_t videoFrameDurationNanoseconds = 0;
    vpx_codec_ctx_t vpxContext = {};
    bool vpxInitialized = false;
    OpusDecoder *opusDecoder = nullptr;
    int opusChannels = 0;
    int opusPreSkipRemaining = 0;
    std::string lastError;
};

struct TaptionWebMMuxer {
    struct PendingFrame {
        std::vector<uint8_t> bytes;
        uint64_t trackNumber = 0;
        int64_t timestampNanoseconds = 0;
        bool keyFrame = false;
        int64_t discardPaddingNanoseconds = 0;
    };

    mkvmuxer::MkvWriter writer;
    mkvmuxer::Segment segment;
    uint64_t videoTrackNumber = 0;
    uint64_t audioTrackNumber = 0;
    int64_t lastVideoTimestampNanoseconds = -1;
    int64_t lastAudioTimestampNanoseconds = -1;
    int64_t videoFrameCount = 0;
    size_t pendingByteCount = 0;
    std::vector<PendingFrame> pendingFrames;
    std::string outputPath;
    bool finalized = false;
    std::string lastError;
};

struct TaptionOpusEncoder {
    struct Packet {
        std::vector<uint8_t> bytes;
        int64_t timestampNanoseconds = 0;
        int64_t discardPaddingNanoseconds = 0;
    };

    OpusEncoder *encoder = nullptr;
    int channels = 0;
    int sampleRate = 0;
    int frameSize = 0;
    int frameDurationMilliseconds = 0;
    std::vector<opus_int16> pendingSamples;
    int64_t pendingTimestampNanoseconds = 0;
    bool hasPendingTimestamp = false;
    int64_t nextPacketTimestampNanoseconds = 0;
    bool hasPacketTimestamp = false;
    std::deque<Packet> packets;
    Packet currentPacket;
    std::vector<uint8_t> codecPrivate;
    bool flushing = false;
    bool finished = false;
    std::string lastError;
};

namespace {

thread_local std::string lastOpenError;
thread_local std::string lastMuxerOpenError;
thread_local std::string lastOpusEncoderOpenError;

TaptionWebMDecoder *fail_open(const char *message) {
    lastOpenError = message;
    return nullptr;
}

constexpr int kCallbackFailure = -30'001;

bool codec_is(const char *codec, const char *expected) {
    return codec != nullptr && std::strcmp(codec, expected) == 0;
}

uint16_t read_little_endian_16(const unsigned char *bytes) {
    return static_cast<uint16_t>(bytes[0]) |
           (static_cast<uint16_t>(bytes[1]) << 8);
}

void set_error(TaptionWebMDecoder *decoder, const std::string &message) {
    if (decoder != nullptr) {
        decoder->lastError = message;
    }
}

bool valid_timestamp(int64_t timestampNanoseconds) {
    return timestampNanoseconds >= 0;
}

bool valid_nonempty_bytes(const uint8_t *bytes, size_t byteCount) {
    return bytes != nullptr && byteCount > 0;
}

constexpr size_t kMaximumPendingMuxerBytes = 64 * 1024 * 1024;
constexpr int64_t kNanosecondsPerSecond = 1'000'000'000;
// WebM block timecodes are signed 16-bit values relative to their cluster.
// A one-nanosecond scale cannot span even one 30 fps frame and makes queued
// audio fail when libwebm opens the next cluster. One millisecond is the WebM
// default and keeps ordinary A/V frames within the same bounded cluster.
constexpr uint64_t kWebMTimecodeScaleNanoseconds = 1'000'000;

void set_muxer_error(TaptionWebMMuxer *muxer, const std::string &message) {
    if (muxer != nullptr) {
        muxer->lastError = message;
    }
}

void set_opus_encoder_error(TaptionOpusEncoder *encoder, const std::string &message) {
    if (encoder != nullptr) {
        encoder->lastError = message;
    }
}

void write_little_endian_16(uint8_t *bytes, uint16_t value) {
    bytes[0] = static_cast<uint8_t>(value & 0xff);
    bytes[1] = static_cast<uint8_t>((value >> 8) & 0xff);
}

void write_little_endian_32(uint8_t *bytes, uint32_t value) {
    bytes[0] = static_cast<uint8_t>(value & 0xff);
    bytes[1] = static_cast<uint8_t>((value >> 8) & 0xff);
    bytes[2] = static_cast<uint8_t>((value >> 16) & 0xff);
    bytes[3] = static_cast<uint8_t>((value >> 24) & 0xff);
}

bool valid_opus_encoder_configuration(
    const TaptionOpusEncoderConfiguration &configuration
) {
    return (configuration.channels == 1 || configuration.channels == 2) &&
        configuration.sampleRate == 48'000 &&
        (configuration.application == OPUS_APPLICATION_AUDIO ||
         configuration.application == OPUS_APPLICATION_VOIP ||
         configuration.application == OPUS_APPLICATION_RESTRICTED_LOWDELAY) &&
        configuration.bitrateBitsPerSecond >= 6'000 &&
        configuration.bitrateBitsPerSecond <= 510'000 &&
        configuration.frameDurationMilliseconds == 20;
}

int64_t frame_duration_nanoseconds(const TaptionOpusEncoder *encoder) {
    return static_cast<int64_t>(encoder->frameDurationMilliseconds) *
        (kNanosecondsPerSecond / 1'000);
}

bool emit_opus_frame(
    TaptionOpusEncoder *encoder,
    const opus_int16 *samples,
    int64_t timestampNanoseconds,
    int64_t discardPaddingNanoseconds
) {
    if (samples == nullptr || timestampNanoseconds < 0 || discardPaddingNanoseconds < 0) {
        set_opus_encoder_error(encoder, "The Opus frame input is invalid.");
        return false;
    }
    if (encoder->hasPacketTimestamp &&
        timestampNanoseconds < encoder->nextPacketTimestampNanoseconds) {
        set_opus_encoder_error(encoder, "Opus packet timestamps must be monotonic.");
        return false;
    }

    std::vector<uint8_t> bytes(4'000);
    const int encodedByteCount = opus_encode(
        encoder->encoder,
        samples,
        encoder->frameSize,
        bytes.data(),
        static_cast<opus_int32>(bytes.size())
    );
    if (encodedByteCount <= 0) {
        set_opus_encoder_error(encoder, opus_strerror(encodedByteCount));
        return false;
    }
    bytes.resize(static_cast<size_t>(encodedByteCount));
    if (bytes.size() > kMaximumPendingMuxerBytes) {
        set_opus_encoder_error(encoder, "The pending Opus packet queue exceeded its bounded memory limit.");
        return false;
    }
    size_t pendingBytes = 0;
    for (const TaptionOpusEncoder::Packet &packet : encoder->packets) {
        pendingBytes += packet.bytes.size();
    }
    if (pendingBytes > kMaximumPendingMuxerBytes - bytes.size()) {
        set_opus_encoder_error(encoder, "The pending Opus packet queue exceeded its bounded memory limit.");
        return false;
    }
    encoder->packets.push_back(TaptionOpusEncoder::Packet{
        .bytes = std::move(bytes),
        .timestampNanoseconds = timestampNanoseconds,
        .discardPaddingNanoseconds = discardPaddingNanoseconds
    });
    encoder->nextPacketTimestampNanoseconds = timestampNanoseconds +
        frame_duration_nanoseconds(encoder);
    encoder->hasPacketTimestamp = true;
    return true;
}

bool encode_pending_opus_frames(TaptionOpusEncoder *encoder) {
    const size_t frameSampleCount = static_cast<size_t>(
        encoder->frameSize * encoder->channels
    );
    while (encoder->pendingSamples.size() >= frameSampleCount) {
        if (!emit_opus_frame(
                encoder,
                encoder->pendingSamples.data(),
                encoder->pendingTimestampNanoseconds,
                0
            )) {
            return false;
        }
        encoder->pendingSamples.erase(
            encoder->pendingSamples.begin(),
            encoder->pendingSamples.begin() + static_cast<ptrdiff_t>(frameSampleCount)
        );
        encoder->pendingTimestampNanoseconds += frame_duration_nanoseconds(encoder);
        if (encoder->pendingSamples.empty()) {
            encoder->hasPendingTimestamp = false;
        }
    }
    return true;
}

TaptionWebMMuxer *fail_muxer_open(const char *message) {
    lastMuxerOpenError = message;
    return nullptr;
}

TaptionOpusEncoder *fail_opus_encoder_open(const char *message) {
    lastOpusEncoderOpenError = message;
    return nullptr;
}

int picture_layout(vpx_img_fmt_t format) {
    const int base = static_cast<int>(format) & ~VPX_IMG_FMT_HIGHBITDEPTH;
    if (base == VPX_IMG_FMT_I420 || base == VPX_IMG_FMT_YV12) {
        return 1;
    }
    if (base == VPX_IMG_FMT_I422) {
        return 2;
    }
    if (base == VPX_IMG_FMT_I444) {
        return 3;
    }
    return -1;
}

int deliver_vpx_pictures(
    TaptionWebMDecoder *decoder,
    int64_t timestampNanoseconds,
    TaptionWebMPictureCallback callback,
    void *callbackContext
) {
    vpx_codec_iter_t iterator = nullptr;
    while (vpx_image_t *image = vpx_codec_get_frame(&decoder->vpxContext, &iterator)) {
        const int layout = picture_layout(image->fmt);
        if (layout < 0) {
            set_error(decoder, "libvpx returned an unsupported pixel layout.");
            return -110;
        }
        const bool uvFlipped = (static_cast<int>(image->fmt) & VPX_IMG_FMT_UV_FLIP) != 0;
        const int uPlane = uvFlipped ? VPX_PLANE_V : VPX_PLANE_U;
        const int vPlane = uvFlipped ? VPX_PLANE_U : VPX_PLANE_V;
        TaptionWebMPictureView picture = {
            .width = static_cast<int>(image->d_w),
            .height = static_cast<int>(image->d_h),
            .bitDepth = static_cast<int>(image->bit_depth),
            .layout = layout,
            .planes = {
                image->planes[VPX_PLANE_Y],
                image->planes[uPlane],
                image->planes[vPlane]
            },
            .strides = {
                image->stride[VPX_PLANE_Y],
                image->stride[uPlane]
            },
            .timestampNanoseconds = timestampNanoseconds,
            .durationNanoseconds = decoder->videoFrameDurationNanoseconds
        };
        const int callbackResult = callback(callbackContext, &picture);
        if (callbackResult != 0) {
            return callbackResult == 0 ? kCallbackFailure : callbackResult;
        }
    }
    return 0;
}

int decode_video_frame(
    TaptionWebMDecoder *decoder,
    const mkvparser::Block::Frame &frame,
    int64_t timestampNanoseconds,
    TaptionWebMPictureCallback callback,
    void *callbackContext
) {
    std::vector<unsigned char> packet(static_cast<size_t>(frame.len));
    if (frame.Read(&decoder->reader, packet.data()) != 0) {
        set_error(decoder, "libwebm could not read a VP8/VP9 frame.");
        return -111;
    }
    const vpx_codec_err_t decodeResult = vpx_codec_decode(
        &decoder->vpxContext,
        packet.data(),
        static_cast<unsigned int>(packet.size()),
        nullptr,
        0
    );
    if (decodeResult != VPX_CODEC_OK) {
        set_error(decoder, vpx_codec_error(&decoder->vpxContext));
        return -112;
    }
    return deliver_vpx_pictures(
        decoder,
        timestampNanoseconds,
        callback,
        callbackContext
    );
}

int deliver_av1_packet(
    TaptionWebMDecoder *decoder,
    const mkvparser::Block::Frame &frame,
    int64_t timestampNanoseconds,
    bool keyFrame,
    TaptionWebMAV1PacketCallback callback,
    void *callbackContext
) {
    std::vector<unsigned char> packet(static_cast<size_t>(frame.len));
    if (frame.Read(&decoder->reader, packet.data()) != 0) {
        set_error(decoder, "libwebm could not read an AV1 frame.");
        return -115;
    }
    TaptionWebMAV1PacketView view = {
        .bytes = packet.data(),
        .byteCount = packet.size(),
        .timestampNanoseconds = timestampNanoseconds,
        .durationNanoseconds = decoder->videoFrameDurationNanoseconds,
        .keyFrame = keyFrame ? 1 : 0
    };
    const int callbackResult = callback(callbackContext, &view);
    return callbackResult == 0 ? 0 : callbackResult;
}

int decode_opus_frame(
    TaptionWebMDecoder *decoder,
    const mkvparser::Block::Frame &frame,
    int64_t timestampNanoseconds,
    int64_t discardPaddingNanoseconds,
    TaptionWebMAudioCallback callback,
    void *callbackContext
) {
    if (decoder->opusDecoder == nullptr || callback == nullptr) {
        return 0;
    }
    std::vector<unsigned char> packet(static_cast<size_t>(frame.len));
    if (frame.Read(&decoder->reader, packet.data()) != 0) {
        set_error(decoder, "libwebm could not read an Opus frame.");
        return -113;
    }
    constexpr int kMaximumOpusFrameCount = 5'760;
    std::vector<opus_int16> samples(
        static_cast<size_t>(kMaximumOpusFrameCount * decoder->opusChannels)
    );
    int decodedFrameCount = opus_decode(
        decoder->opusDecoder,
        packet.data(),
        static_cast<opus_int32>(packet.size()),
        samples.data(),
        kMaximumOpusFrameCount,
        0
    );
    if (decodedFrameCount < 0) {
        set_error(decoder, opus_strerror(decodedFrameCount));
        return -114;
    }

    const int skippedFrames = std::min(decoder->opusPreSkipRemaining, decodedFrameCount);
    decoder->opusPreSkipRemaining -= skippedFrames;
    decodedFrameCount -= skippedFrames;
    if (discardPaddingNanoseconds > 0 && decodedFrameCount > 0) {
        const int discardFrames = static_cast<int>(std::llround(
            static_cast<double>(discardPaddingNanoseconds) * 48'000.0 / 1'000'000'000.0
        ));
        decodedFrameCount = std::max(0, decodedFrameCount - discardFrames);
    }
    if (decodedFrameCount == 0) {
        return 0;
    }

    const int64_t skippedNanoseconds = static_cast<int64_t>(std::llround(
        static_cast<double>(skippedFrames) * 1'000'000'000.0 / 48'000.0
    ));
    TaptionWebMAudioView audio = {
        .interleavedSamples = samples.data() + skippedFrames * decoder->opusChannels,
        .frameCount = decodedFrameCount,
        .channelCount = decoder->opusChannels,
        .sampleRate = 48'000,
        .timestampNanoseconds = timestampNanoseconds + skippedNanoseconds
    };
    return callback(callbackContext, &audio);
}

}  // namespace

const char *taption_libvpx_version(void) {
    return vpx_codec_version_str();
}

const char *taption_opus_version(void) {
    return opus_get_version_string();
}

const char *taption_libwebm_version(void) {
    return "libwebm-1.0.0.32";
}

const char *taption_opus_encoder_last_open_error(void) {
    return lastOpusEncoderOpenError.c_str();
}

TaptionOpusEncoder *taption_opus_encoder_open(
    const TaptionOpusEncoderConfiguration *configuration
) {
    lastOpusEncoderOpenError.clear();
    if (configuration == nullptr || !valid_opus_encoder_configuration(*configuration)) {
        return fail_opus_encoder_open(
            "The Opus encoder requires 1-2 channels, 48 kHz, 20 ms frames, and a valid bitrate."
        );
    }

    std::unique_ptr<TaptionOpusEncoder> encoder(new (std::nothrow) TaptionOpusEncoder());
    if (!encoder) {
        return fail_opus_encoder_open("Could not allocate the Opus encoder.");
    }
    int error = OPUS_OK;
    encoder->encoder = opus_encoder_create(
        configuration->sampleRate,
        configuration->channels,
        configuration->application,
        &error
    );
    if (encoder->encoder == nullptr || error != OPUS_OK) {
        return fail_opus_encoder_open("libopus could not initialize the Opus encoder.");
    }
    encoder->channels = configuration->channels;
    encoder->sampleRate = configuration->sampleRate;
    encoder->frameDurationMilliseconds = configuration->frameDurationMilliseconds;
    encoder->frameSize = configuration->sampleRate *
        configuration->frameDurationMilliseconds / 1'000;
    if (opus_encoder_ctl(
            encoder->encoder,
            OPUS_SET_BITRATE(configuration->bitrateBitsPerSecond)
        ) != OPUS_OK ||
        opus_encoder_ctl(encoder->encoder, OPUS_SET_VBR(1)) != OPUS_OK ||
        opus_encoder_ctl(encoder->encoder, OPUS_SET_COMPLEXITY(5)) != OPUS_OK) {
        opus_encoder_destroy(encoder->encoder);
        return fail_opus_encoder_open("libopus could not configure the Opus encoder.");
    }

    encoder->codecPrivate.assign(19, 0);
    std::memcpy(encoder->codecPrivate.data(), "OpusHead", 8);
    encoder->codecPrivate[8] = 1;
    encoder->codecPrivate[9] = static_cast<uint8_t>(configuration->channels);
    // libopus' recommended default pre-skip. The WebM muxer advertises the
    // same delay through CodecDelay, and readback applies it before delivery.
    write_little_endian_16(encoder->codecPrivate.data() + 10, 312);
    write_little_endian_32(
        encoder->codecPrivate.data() + 12,
        static_cast<uint32_t>(configuration->sampleRate)
    );
    write_little_endian_16(encoder->codecPrivate.data() + 16, 0);
    encoder->codecPrivate[18] = 0;
    return encoder.release();
}

const char *taption_opus_encoder_last_error(const TaptionOpusEncoder *encoder) {
    return encoder == nullptr
        ? lastOpusEncoderOpenError.c_str()
        : encoder->lastError.c_str();
}

const uint8_t *taption_opus_encoder_codec_private(
    const TaptionOpusEncoder *encoder,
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

int taption_opus_encoder_encode_s16(
    TaptionOpusEncoder *encoder,
    const int16_t *interleavedSamples,
    int frameCount,
    int64_t timestampNanoseconds
) {
    if (encoder == nullptr || encoder->finished || encoder->flushing) {
        return -1;
    }
    if (interleavedSamples == nullptr || frameCount <= 0 || timestampNanoseconds < 0) {
        set_opus_encoder_error(encoder, "The Opus PCM input is invalid.");
        return -1;
    }
    if (encoder->hasPendingTimestamp &&
        timestampNanoseconds < encoder->pendingTimestampNanoseconds) {
        set_opus_encoder_error(encoder, "Opus PCM timestamps must be monotonic.");
        return -1;
    }
    const size_t sampleCount = static_cast<size_t>(frameCount) * encoder->channels;
    const size_t maximumSamples = kMaximumPendingMuxerBytes / sizeof(opus_int16);
    if (sampleCount > maximumSamples ||
        encoder->pendingSamples.size() > maximumSamples - sampleCount) {
        set_opus_encoder_error(encoder, "The pending Opus PCM queue exceeded its bounded memory limit.");
        return -1;
    }
    if (!encoder->hasPendingTimestamp) {
        encoder->pendingTimestampNanoseconds = timestampNanoseconds;
        encoder->hasPendingTimestamp = true;
    }
    encoder->pendingSamples.insert(
        encoder->pendingSamples.end(),
        interleavedSamples,
        interleavedSamples + sampleCount
    );
    return encode_pending_opus_frames(encoder) ? 0 : -1;
}

int taption_opus_encoder_flush(TaptionOpusEncoder *encoder) {
    if (encoder == nullptr || encoder->finished) {
        return -1;
    }
    encoder->flushing = true;
    if (!encoder->pendingSamples.empty()) {
        const size_t frameSampleCount = static_cast<size_t>(
            encoder->frameSize * encoder->channels
        );
        const size_t actualSampleCount = encoder->pendingSamples.size();
        std::vector<opus_int16> padded(frameSampleCount, 0);
        std::copy(
            encoder->pendingSamples.begin(),
            encoder->pendingSamples.end(),
            padded.begin()
        );
        const int actualFrameCount = static_cast<int>(
            actualSampleCount / static_cast<size_t>(encoder->channels)
        );
        const int paddedFrameCount = encoder->frameSize - actualFrameCount;
        if (!emit_opus_frame(
                encoder,
                padded.data(),
                encoder->pendingTimestampNanoseconds,
                static_cast<int64_t>(paddedFrameCount) * kNanosecondsPerSecond /
                    encoder->sampleRate
            )) {
            return -1;
        }
        encoder->pendingSamples.clear();
        encoder->hasPendingTimestamp = false;
    }
    encoder->finished = true;
    return 0;
}

int taption_opus_encoder_next_packet(
    TaptionOpusEncoder *encoder,
    TaptionOpusPacketView *packet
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
    packet->timestampNanoseconds = encoder->currentPacket.timestampNanoseconds;
    packet->discardPaddingNanoseconds = encoder->currentPacket.discardPaddingNanoseconds;
    return 1;
}

void taption_opus_encoder_close(TaptionOpusEncoder *encoder) {
    if (encoder == nullptr) {
        return;
    }
    if (encoder->encoder != nullptr) {
        opus_encoder_destroy(encoder->encoder);
    }
    delete encoder;
}

const char *taption_webm_last_open_error(void) {
    return lastOpenError.c_str();
}

TaptionWebMDecoder *taption_webm_decoder_open(
    const char *path,
    TaptionWebMMediaInfo *mediaInfo
) {
    lastOpenError.clear();
    if (path == nullptr || mediaInfo == nullptr) {
        return fail_open("The WebM path or media-info destination is missing.");
    }
    std::unique_ptr<TaptionWebMDecoder> decoder(new TaptionWebMDecoder());
    if (decoder->reader.Open(path) != 0) {
        return fail_open("libwebm could not open the WebM file.");
    }

    long long position = 0;
    mkvparser::EBMLHeader header;
    if (header.Parse(&decoder->reader, position) < 0) {
        return fail_open("libwebm could not parse the EBML header.");
    }
    mkvparser::Segment *segment = nullptr;
    if (mkvparser::Segment::CreateInstance(&decoder->reader, position, segment) < 0 ||
        segment == nullptr) {
        return fail_open("libwebm could not create the segment parser.");
    }
    decoder->segment.reset(segment);
    if (decoder->segment->Load() < 0) {
        return fail_open("libwebm could not load the segment.");
    }

    const mkvparser::Tracks *tracks = decoder->segment->GetTracks();
    if (tracks == nullptr) {
        return fail_open("The WebM segment has no track table.");
    }
    for (unsigned long index = 0; index < tracks->GetTracksCount(); ++index) {
        const mkvparser::Track *track = tracks->GetTrackByIndex(index);
        if (track == nullptr) {
            continue;
        }
        if (decoder->videoTrack == nullptr && track->GetType() == mkvparser::Track::kVideo) {
            const char *codec = track->GetCodecId();
            if (codec_is(codec, "V_AV1") || codec_is(codec, "V_VP8") ||
                codec_is(codec, "V_VP9")) {
                decoder->videoTrack = static_cast<const mkvparser::VideoTrack *>(track);
                decoder->videoTrackNumber = track->GetNumber();
                if (codec_is(codec, "V_AV1")) {
                    decoder->videoCodec = TaptionWebMVideoCodecAV1;
                } else {
                    decoder->videoCodec = codec_is(codec, "V_VP8")
                        ? TaptionWebMVideoCodecVP8
                        : TaptionWebMVideoCodecVP9;
                }
            }
        } else if (decoder->audioTrack == nullptr &&
                   track->GetType() == mkvparser::Track::kAudio) {
            decoder->audioTrack = static_cast<const mkvparser::AudioTrack *>(track);
            decoder->audioTrackNumber = track->GetNumber();
            decoder->audioCodec = codec_is(track->GetCodecId(), "A_OPUS")
                ? TaptionWebMAudioCodecOpus
                : TaptionWebMAudioCodecUnsupported;
        }
    }
    if (decoder->videoTrack == nullptr) {
        return fail_open("The WebM file has no AV1, VP8 or VP9 video track.");
    }

    const double frameRate = decoder->videoTrack->GetFrameRate();
    const unsigned long long defaultDuration = decoder->videoTrack->GetDefaultDuration();
    decoder->videoFrameDurationNanoseconds = defaultDuration > 0
        ? static_cast<int64_t>(defaultDuration)
        : static_cast<int64_t>(std::llround(1'000'000'000.0 / std::max(frameRate, 30.0)));

    if (decoder->videoCodec != TaptionWebMVideoCodecAV1) {
        vpx_codec_dec_cfg_t config = {};
        config.threads = 2;
        config.w = static_cast<unsigned int>(decoder->videoTrack->GetWidth());
        config.h = static_cast<unsigned int>(decoder->videoTrack->GetHeight());
        vpx_codec_iface_t *interface = decoder->videoCodec == TaptionWebMVideoCodecVP8
            ? vpx_codec_vp8_dx()
            : vpx_codec_vp9_dx();
        const vpx_codec_flags_t flags = 0;
        const vpx_codec_err_t vpxStatus = vpx_codec_dec_init(
            &decoder->vpxContext,
            interface,
            &config,
            flags
        );
        if (vpxStatus != VPX_CODEC_OK) {
            lastOpenError = std::string("libvpx decoder initialization failed: ") +
                vpx_codec_err_to_string(vpxStatus) +
                " caps=" + std::to_string(vpx_codec_get_caps(interface)) +
                " flags=" + std::to_string(flags);
            return nullptr;
        }
        decoder->vpxInitialized = true;
    }

    int audioChannels = 0;
    int audioSampleRate = 0;
    if (decoder->audioCodec == TaptionWebMAudioCodecOpus) {
        size_t privateSize = 0;
        const unsigned char *privateData = decoder->audioTrack->GetCodecPrivate(privateSize);
        if (privateData == nullptr || privateSize < 19 ||
            std::memcmp(privateData, "OpusHead", 8) != 0) {
            return fail_open("The WebM Opus track has no valid OpusHead data.");
        }
        const int channels = static_cast<int>(privateData[9]);
        if (channels < 1 || channels > 2) {
            decoder->audioCodec = TaptionWebMAudioCodecUnsupported;
        } else {
            int opusError = OPUS_OK;
            decoder->opusDecoder = opus_decoder_create(48'000, channels, &opusError);
            if (decoder->opusDecoder == nullptr || opusError != OPUS_OK) {
                return fail_open("libopus could not initialize the WebM audio decoder.");
            }
            decoder->opusChannels = channels;
            decoder->opusPreSkipRemaining = read_little_endian_16(privateData + 10);
            const int16_t outputGain = static_cast<int16_t>(read_little_endian_16(privateData + 16));
            opus_decoder_ctl(decoder->opusDecoder, OPUS_SET_GAIN(outputGain));
            audioChannels = channels;
            audioSampleRate = 48'000;
        }
    }

    const int64_t duration = decoder->segment->GetDuration();
    const mkvparser::Colour *colour = decoder->videoTrack->GetColour();
    *mediaInfo = TaptionWebMMediaInfo{
        .videoCodec = decoder->videoCodec,
        .audioCodec = decoder->audioCodec,
        .width = static_cast<int>(decoder->videoTrack->GetWidth()),
        .height = static_cast<int>(decoder->videoTrack->GetHeight()),
        .videoBitDepth = colour != nullptr && colour->bits_per_channel >= 0
            ? static_cast<int>(colour->bits_per_channel)
            : 0,
        .videoColorPrimaries = colour != nullptr && colour->primaries >= 0
            ? static_cast<int>(colour->primaries)
            : 0,
        .videoTransferCharacteristics = colour != nullptr &&
                colour->transfer_characteristics >= 0
            ? static_cast<int>(colour->transfer_characteristics)
            : 0,
        .videoMatrixCoefficients = colour != nullptr &&
                colour->matrix_coefficients >= 0
            ? static_cast<int>(colour->matrix_coefficients)
            : 0,
        .videoColorRange = colour != nullptr && colour->range >= 0
            ? static_cast<int>(colour->range)
            : 0,
        .framesPerSecond = frameRate > 0
            ? frameRate
            : 1'000'000'000.0 / static_cast<double>(decoder->videoFrameDurationNanoseconds),
        .durationNanoseconds = duration,
        .audioChannels = audioChannels,
        .audioSampleRate = audioSampleRate
    };
    return decoder.release();
}

const char *taption_webm_decoder_last_error(const TaptionWebMDecoder *decoder) {
    return decoder == nullptr ? "WebM decoder is unavailable." : decoder->lastError.c_str();
}

namespace {

int decode_tracks(
    TaptionWebMDecoder *decoder,
    TaptionWebMPictureCallback pictureCallback,
    TaptionWebMAV1PacketCallback av1PacketCallback,
    TaptionWebMAudioCallback audioCallback,
    void *callbackContext
) {
    if (decoder->audioCodec == TaptionWebMAudioCodecUnsupported && audioCallback != nullptr) {
        set_error(decoder, "The WebM audio codec is not supported by the permissive decoder set.");
        return -121;
    }

    int64_t lastVideoTimestamp = 0;
    const mkvparser::Cluster *cluster = decoder->segment->GetFirst();
    while (cluster != nullptr && !cluster->EOS()) {
        const mkvparser::BlockEntry *entry = nullptr;
        long parseResult = cluster->GetFirst(entry);
        if (parseResult < 0) {
            set_error(decoder, "libwebm could not parse the first block in a cluster.");
            return -122;
        }
        while (entry != nullptr && !entry->EOS()) {
            const mkvparser::Block *block = entry->GetBlock();
            if (block == nullptr) {
                return -123;
            }
            const int64_t timestamp = block->GetTime(cluster);
            const long long trackNumber = block->GetTrackNumber();
            for (int frameIndex = 0; frameIndex < block->GetFrameCount(); ++frameIndex) {
                const mkvparser::Block::Frame &frame = block->GetFrame(frameIndex);
                const int64_t frameTimestamp = timestamp +
                    static_cast<int64_t>(frameIndex) * decoder->videoFrameDurationNanoseconds;
                int decodeResult = 0;
                if (trackNumber == decoder->videoTrackNumber) {
                    lastVideoTimestamp = frameTimestamp;
                    if (decoder->videoCodec == TaptionWebMVideoCodecAV1) {
                        decodeResult = deliver_av1_packet(
                            decoder,
                            frame,
                            frameTimestamp,
                            block->IsKey(),
                            av1PacketCallback,
                            callbackContext
                        );
                    } else {
                        decodeResult = decode_video_frame(
                            decoder,
                            frame,
                            frameTimestamp,
                            pictureCallback,
                            callbackContext
                        );
                    }
                } else if (trackNumber == decoder->audioTrackNumber &&
                           decoder->audioCodec == TaptionWebMAudioCodecOpus) {
                    decodeResult = decode_opus_frame(
                        decoder,
                        frame,
                        timestamp,
                        block->GetDiscardPadding(),
                        audioCallback,
                        callbackContext
                    );
                }
                if (decodeResult != 0) {
                    return decodeResult;
                }
            }
            parseResult = cluster->GetNext(entry, entry);
            if (parseResult < 0) {
                set_error(decoder, "libwebm could not parse the next block in a cluster.");
                return -124;
            }
        }
        cluster = decoder->segment->GetNext(cluster);
    }

    if (decoder->videoCodec == TaptionWebMVideoCodecAV1) {
        return 0;
    }
    if (vpx_codec_decode(&decoder->vpxContext, nullptr, 0, nullptr, 0) != VPX_CODEC_OK) {
        set_error(decoder, vpx_codec_error(&decoder->vpxContext));
        return -125;
    }
    return deliver_vpx_pictures(
        decoder,
        lastVideoTimestamp + decoder->videoFrameDurationNanoseconds,
        pictureCallback,
        callbackContext
    );
}

}  // namespace

int taption_webm_decoder_decode(
    TaptionWebMDecoder *decoder,
    TaptionWebMPictureCallback pictureCallback,
    TaptionWebMAudioCallback audioCallback,
    void *callbackContext
) {
    if (decoder == nullptr || pictureCallback == nullptr) {
        return -120;
    }
    if (decoder->videoCodec == TaptionWebMVideoCodecAV1) {
        set_error(decoder, "AV1 requires the compressed-packet decode entry point.");
        return -126;
    }
    return decode_tracks(
        decoder,
        pictureCallback,
        nullptr,
        audioCallback,
        callbackContext
    );
}

int taption_webm_decoder_decode_av1(
    TaptionWebMDecoder *decoder,
    TaptionWebMAV1PacketCallback packetCallback,
    TaptionWebMAudioCallback audioCallback,
    void *callbackContext
) {
    if (decoder == nullptr || packetCallback == nullptr) {
        return -127;
    }
    if (decoder->videoCodec != TaptionWebMVideoCodecAV1) {
        set_error(decoder, "The compressed-packet entry point accepts AV1 only.");
        return -128;
    }
    return decode_tracks(
        decoder,
        nullptr,
        packetCallback,
        audioCallback,
        callbackContext
    );
}

TaptionWebMMuxer *taption_webm_muxer_open(
    const char *path,
    const TaptionWebMMuxerConfiguration *configuration
) {
    lastMuxerOpenError.clear();
    if (path == nullptr || configuration == nullptr) {
        return fail_muxer_open("The WebM output path or configuration is missing.");
    }
    if (configuration->width <= 0 || configuration->height <= 0) {
        return fail_muxer_open("The WebM video dimensions must be positive.");
    }
    if (configuration->videoBitDepth != 8 &&
        configuration->videoBitDepth != 10 &&
        configuration->videoBitDepth != 12) {
        return fail_muxer_open("The WebM video bit depth is unsupported.");
    }
    if (configuration->videoColorPrimaries < 0 ||
        configuration->videoColorPrimaries > 255 ||
        configuration->videoTransferCharacteristics < 0 ||
        configuration->videoTransferCharacteristics > 255 ||
        configuration->videoMatrixCoefficients < 0 ||
        configuration->videoMatrixCoefficients > 255 ||
        configuration->videoColorRange < 1 ||
        configuration->videoColorRange > 3) {
        return fail_muxer_open("The WebM video color metadata is invalid.");
    }
    if (configuration->defaultVideoDurationNanoseconds <= 0) {
        return fail_muxer_open("The WebM video default duration must be positive.");
    }
    if (!valid_nonempty_bytes(
            configuration->av1CodecPrivate,
            configuration->av1CodecPrivateByteCount)) {
        return fail_muxer_open("The AV1 track requires non-empty CodecPrivate data.");
    }

    const bool hasAudio = configuration->audioChannels != 0 ||
        configuration->audioSampleRate != 0 ||
        configuration->opusCodecPrivateByteCount != 0 ||
        configuration->opusCodecPrivate != nullptr;
    if (hasAudio &&
        (configuration->audioChannels <= 0 ||
         configuration->audioSampleRate <= 0 ||
         !valid_nonempty_bytes(
             configuration->opusCodecPrivate,
             configuration->opusCodecPrivateByteCount) ||
         configuration->opusCodecPrivateByteCount < 19 ||
         std::memcmp(configuration->opusCodecPrivate, "OpusHead", 8) != 0)) {
        return fail_muxer_open("The Opus track configuration is invalid.");
    }

    std::unique_ptr<TaptionWebMMuxer> muxer(new TaptionWebMMuxer());
    muxer->outputPath = path;
    if (!muxer->writer.Open(path)) {
        return fail_muxer_open("The WebM output file could not be opened.");
    }
    auto fail_after_open = [&](const char *message) -> TaptionWebMMuxer * {
        muxer->writer.Close();
        std::remove(muxer->outputPath.c_str());
        return fail_muxer_open(message);
    };
    if (!muxer->segment.Init(&muxer->writer)) {
        return fail_after_open("The WebM muxer segment could not be initialized.");
    }
    muxer->segment.GetSegmentInfo()->set_timecode_scale(
        kWebMTimecodeScaleNanoseconds
    );
    muxer->segment.GetSegmentInfo()->set_muxing_app("TaptionWebMCodecs");
    muxer->segment.GetSegmentInfo()->set_writing_app("TaptionWebMCodecs");
    muxer->segment.AccurateClusterDuration(true);
    muxer->segment.OutputCues(true);

    muxer->videoTrackNumber = muxer->segment.AddVideoTrack(
        configuration->width,
        configuration->height,
        0
    );
    if (muxer->videoTrackNumber == 0) {
        return fail_after_open("The AV1 video track could not be added.");
    }
    mkvmuxer::Track *videoTrack = muxer->segment.GetTrackByNumber(
        muxer->videoTrackNumber
    );
    if (videoTrack == nullptr) {
        return fail_after_open("The AV1 video track could not be retrieved.");
    }
    videoTrack->set_codec_id(mkvmuxer::Tracks::kAv1CodecId);
    videoTrack->set_default_duration(
        static_cast<uint64_t>(configuration->defaultVideoDurationNanoseconds)
    );
    const double frameRate = 1'000'000'000.0 /
        static_cast<double>(configuration->defaultVideoDurationNanoseconds);
    static_cast<mkvmuxer::VideoTrack *>(videoTrack)->set_frame_rate(frameRate);
    mkvmuxer::Colour colour;
    colour.set_bits_per_channel(static_cast<uint64_t>(configuration->videoBitDepth));
    colour.set_primaries(static_cast<uint64_t>(configuration->videoColorPrimaries));
    colour.set_transfer_characteristics(
        static_cast<uint64_t>(configuration->videoTransferCharacteristics)
    );
    colour.set_matrix_coefficients(
        static_cast<uint64_t>(configuration->videoMatrixCoefficients)
    );
    colour.set_range(static_cast<uint64_t>(configuration->videoColorRange));
    colour.set_chroma_subsampling_horz(2);
    colour.set_chroma_subsampling_vert(2);
    if (!static_cast<mkvmuxer::VideoTrack *>(videoTrack)->SetColour(colour)) {
        return fail_after_open("The WebM video color metadata could not be set.");
    }
    if (!videoTrack->SetCodecPrivate(
            configuration->av1CodecPrivate,
            configuration->av1CodecPrivateByteCount)) {
        return fail_after_open("The AV1 CodecPrivate data could not be copied.");
    }
    if (!muxer->segment.CuesTrack(muxer->videoTrackNumber)) {
        return fail_after_open("The AV1 video cue track could not be selected.");
    }

    if (hasAudio) {
        muxer->audioTrackNumber = muxer->segment.AddAudioTrack(
            configuration->audioSampleRate,
            configuration->audioChannels,
            0
        );
        if (muxer->audioTrackNumber == 0) {
            return fail_after_open("The Opus audio track could not be added.");
        }
        mkvmuxer::Track *audioTrack = muxer->segment.GetTrackByNumber(
            muxer->audioTrackNumber
        );
        if (audioTrack == nullptr) {
            return fail_after_open("The Opus audio track could not be retrieved.");
        }
        audioTrack->set_codec_id(mkvmuxer::Tracks::kOpusCodecId);
        audioTrack->set_codec_delay(6'500'000);
        audioTrack->set_seek_pre_roll(80'000'000);
        if (!audioTrack->SetCodecPrivate(
                configuration->opusCodecPrivate,
                configuration->opusCodecPrivateByteCount)) {
            return fail_after_open("The Opus CodecPrivate data could not be copied.");
        }
    }

    return muxer.release();
}

const char *taption_webm_muxer_last_error(const TaptionWebMMuxer *muxer) {
    return muxer == nullptr ? "WebM muxer is unavailable." : muxer->lastError.c_str();
}

const char *taption_webm_muxer_last_open_error(void) {
    return lastMuxerOpenError.c_str();
}

int taption_webm_muxer_add_av1_frame(
    TaptionWebMMuxer *muxer,
    const uint8_t *bytes,
    size_t byteCount,
    int64_t timestampNanoseconds,
    int keyFrame
) {
    if (muxer == nullptr || muxer->finalized) {
        return -140;
    }
    if (!valid_nonempty_bytes(bytes, byteCount)) {
        set_muxer_error(muxer, "An AV1 frame must contain data.");
        return -141;
    }
    if (!valid_timestamp(timestampNanoseconds) ||
        timestampNanoseconds < muxer->lastVideoTimestampNanoseconds) {
        set_muxer_error(muxer, "AV1 frame timestamps must be non-negative and monotonic.");
        return -142;
    }
    if (byteCount > kMaximumPendingMuxerBytes ||
        muxer->pendingByteCount > kMaximumPendingMuxerBytes - byteCount) {
        set_muxer_error(muxer, "The pending WebM frame queue exceeded its bounded memory limit.");
        return -143;
    }
    muxer->pendingFrames.push_back(TaptionWebMMuxer::PendingFrame{
        .bytes = std::vector<uint8_t>(bytes, bytes + byteCount),
        .trackNumber = muxer->videoTrackNumber,
        .timestampNanoseconds = timestampNanoseconds,
        .keyFrame = keyFrame != 0,
        .discardPaddingNanoseconds = 0
    });
    muxer->pendingByteCount += byteCount;
    muxer->lastVideoTimestampNanoseconds = timestampNanoseconds;
    muxer->videoFrameCount++;
    return 0;
}

int taption_webm_muxer_add_opus_frame(
    TaptionWebMMuxer *muxer,
    const uint8_t *bytes,
    size_t byteCount,
    int64_t timestampNanoseconds,
    int64_t discardPaddingNanoseconds
) {
    if (muxer == nullptr || muxer->finalized) {
        return -150;
    }
    if (muxer->audioTrackNumber == 0) {
        set_muxer_error(muxer, "This WebM output has no Opus audio track.");
        return -151;
    }
    if (!valid_nonempty_bytes(bytes, byteCount)) {
        set_muxer_error(muxer, "An Opus frame must contain data.");
        return -152;
    }
    if (!valid_timestamp(timestampNanoseconds) ||
        timestampNanoseconds < muxer->lastAudioTimestampNanoseconds) {
        set_muxer_error(muxer, "Opus frame timestamps must be non-negative and monotonic.");
        return -153;
    }
    if (byteCount > kMaximumPendingMuxerBytes ||
        muxer->pendingByteCount > kMaximumPendingMuxerBytes - byteCount) {
        set_muxer_error(muxer, "The pending WebM frame queue exceeded its bounded memory limit.");
        return -154;
    }
    muxer->pendingFrames.push_back(TaptionWebMMuxer::PendingFrame{
        .bytes = std::vector<uint8_t>(bytes, bytes + byteCount),
        .trackNumber = muxer->audioTrackNumber,
        .timestampNanoseconds = timestampNanoseconds,
        .keyFrame = true,
        .discardPaddingNanoseconds = discardPaddingNanoseconds
    });
    muxer->pendingByteCount += byteCount;
    muxer->lastAudioTimestampNanoseconds = timestampNanoseconds;
    return 0;
}

int taption_webm_muxer_finalize(TaptionWebMMuxer *muxer) {
    if (muxer == nullptr || muxer->finalized) {
        return -160;
    }
    if (muxer->videoFrameCount == 0) {
        set_muxer_error(muxer, "A WebM output requires at least one AV1 frame.");
        return -161;
    }
    std::stable_sort(
        muxer->pendingFrames.begin(),
        muxer->pendingFrames.end(),
        [](const TaptionWebMMuxer::PendingFrame &lhs,
           const TaptionWebMMuxer::PendingFrame &rhs) {
            return lhs.timestampNanoseconds < rhs.timestampNanoseconds;
        }
    );
    for (const TaptionWebMMuxer::PendingFrame &frame : muxer->pendingFrames) {
        const bool added = frame.trackNumber == muxer->videoTrackNumber
            ? muxer->segment.AddFrame(
                frame.bytes.data(),
                frame.bytes.size(),
                frame.trackNumber,
                static_cast<uint64_t>(frame.timestampNanoseconds),
                frame.keyFrame
            )
            : muxer->segment.AddFrameWithDiscardPadding(
                frame.bytes.data(),
                frame.bytes.size(),
                frame.discardPaddingNanoseconds,
                frame.trackNumber,
                static_cast<uint64_t>(frame.timestampNanoseconds),
                frame.keyFrame
            );
        if (!added) {
            set_muxer_error(muxer, "A queued frame could not be added to the WebM segment.");
            muxer->writer.Close();
            std::remove(muxer->outputPath.c_str());
            return -162;
        }
    }
    if (!muxer->segment.Finalize()) {
        set_muxer_error(muxer, "The WebM segment could not be finalized.");
        muxer->writer.Close();
        std::remove(muxer->outputPath.c_str());
        return -163;
    }
    muxer->writer.Close();
    muxer->finalized = true;
    return 0;
}

void taption_webm_muxer_close(TaptionWebMMuxer *muxer) {
    if (muxer == nullptr) {
        return;
    }
    muxer->writer.Close();
    delete muxer;
}

void taption_webm_decoder_close(TaptionWebMDecoder *decoder) {
    if (decoder == nullptr) {
        return;
    }
    if (decoder->vpxInitialized) {
        vpx_codec_destroy(&decoder->vpxContext);
    }
    if (decoder->opusDecoder != nullptr) {
        opus_decoder_destroy(decoder->opusDecoder);
    }
    delete decoder;
}
