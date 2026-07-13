#include "TaptionDav1d.h"

#include <dav1d/dav1d.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>

struct TaptionDav1dDecoder {
    Dav1dContext *context;
};

static int deliver_available_pictures(
    TaptionDav1dDecoder *decoder,
    TaptionDav1dPictureCallback callback,
    void *callbackContext,
    int *deliveredCount
) {
    while (1) {
        Dav1dPicture picture = {0};
        const int result = dav1d_get_picture(decoder->context, &picture);
        if (result == DAV1D_ERR(EAGAIN)) {
            return 0;
        }
        if (result < 0) {
            return result;
        }

        TaptionDav1dPictureView view = {
            .width = picture.p.w,
            .height = picture.p.h,
            .bitDepth = picture.p.bpc,
            .layout = (int)picture.p.layout,
            .planes = {
                (const uint8_t *)picture.data[0],
                (const uint8_t *)picture.data[1],
                (const uint8_t *)picture.data[2]
            },
            .strides = {picture.stride[0], picture.stride[1]},
            .timestamp = picture.m.timestamp,
            .duration = picture.m.duration
        };
        const int callbackResult = callback(callbackContext, &view);
        dav1d_picture_unref(&picture);
        if (callbackResult != 0) {
            return callbackResult;
        }
        *deliveredCount += 1;
    }
}

const char *taption_dav1d_version(void) {
    return dav1d_version();
}

TaptionDav1dDecoder *taption_dav1d_decoder_create(
    int threadCount,
    int maximumFrameDelay
) {
    TaptionDav1dDecoder *decoder = calloc(1, sizeof(*decoder));
    if (decoder == NULL) {
        return NULL;
    }

    Dav1dSettings settings;
    dav1d_default_settings(&settings);
    settings.n_threads = threadCount > 0 ? threadCount : 2;
    settings.max_frame_delay = maximumFrameDelay > 0 ? maximumFrameDelay : 1;
    settings.logger.callback = NULL;

    if (dav1d_open(&decoder->context, &settings) < 0) {
        free(decoder);
        return NULL;
    }
    return decoder;
}

void taption_dav1d_decoder_destroy(TaptionDav1dDecoder *decoder) {
    if (decoder == NULL) {
        return;
    }
    dav1d_close(&decoder->context);
    free(decoder);
}

int taption_dav1d_decoder_decode(
    TaptionDav1dDecoder *decoder,
    const uint8_t *bytes,
    size_t byteCount,
    int64_t timestamp,
    int64_t duration,
    TaptionDav1dPictureCallback callback,
    void *callbackContext
) {
    if (decoder == NULL || bytes == NULL || byteCount == 0 || callback == NULL) {
        return DAV1D_ERR(EINVAL);
    }

    Dav1dData data = {0};
    uint8_t *ownedBytes = dav1d_data_create(&data, byteCount);
    if (ownedBytes == NULL) {
        return DAV1D_ERR(ENOMEM);
    }
    memcpy(ownedBytes, bytes, byteCount);
    data.m.timestamp = timestamp;
    data.m.duration = duration;

    int deliveredCount = 0;
    while (data.sz > 0) {
        const int sendResult = dav1d_send_data(decoder->context, &data);
        if (sendResult < 0 && sendResult != DAV1D_ERR(EAGAIN)) {
            dav1d_data_unref(&data);
            return sendResult;
        }

        const int beforeDrain = deliveredCount;
        const int drainResult = deliver_available_pictures(
            decoder,
            callback,
            callbackContext,
            &deliveredCount
        );
        if (drainResult != 0) {
            dav1d_data_unref(&data);
            return drainResult;
        }
        if (sendResult == DAV1D_ERR(EAGAIN) && beforeDrain == deliveredCount) {
            dav1d_data_unref(&data);
            return DAV1D_ERR(EIO);
        }
    }

    dav1d_data_unref(&data);
    return deliveredCount;
}

int taption_dav1d_decoder_drain(
    TaptionDav1dDecoder *decoder,
    TaptionDav1dPictureCallback callback,
    void *callbackContext
) {
    if (decoder == NULL || callback == NULL) {
        return DAV1D_ERR(EINVAL);
    }
    int deliveredCount = 0;
    const int result = deliver_available_pictures(
        decoder,
        callback,
        callbackContext,
        &deliveredCount
    );
    return result == 0 ? deliveredCount : result;
}
