#include "TaptionWebMCodecs.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

#include "mkvparser/mkvparser.h"
#include "mkvparser/mkvreader.h"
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

namespace {

thread_local std::string lastOpenError;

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
    *mediaInfo = TaptionWebMMediaInfo{
        .videoCodec = decoder->videoCodec,
        .audioCodec = decoder->audioCodec,
        .width = static_cast<int>(decoder->videoTrack->GetWidth()),
        .height = static_cast<int>(decoder->videoTrack->GetHeight()),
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
