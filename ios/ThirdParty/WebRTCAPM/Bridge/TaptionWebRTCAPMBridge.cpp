#include "TaptionWebRTCAPMBridge.h"

#include <new>
#include <utility>

#include <webrtc/modules/audio_processing/include/audio_processing.h>

namespace {

struct TaptionWebRTCAPMProcessor {
  int sample_rate_hz;
  webrtc::StreamConfig stream_config;
  rtc::scoped_refptr<webrtc::AudioProcessing> processing;

  TaptionWebRTCAPMProcessor(
      int sample_rate,
      rtc::scoped_refptr<webrtc::AudioProcessing> processor)
      : sample_rate_hz(sample_rate),
        stream_config(sample_rate, 1),
        processing(std::move(processor)) {}
};

webrtc::AudioProcessing::Config::NoiseSuppression::Level resolveLevel(int level) {
  using Level = webrtc::AudioProcessing::Config::NoiseSuppression::Level;
  switch (level) {
    case 0:
      return Level::kLow;
    case 2:
      return Level::kHigh;
    case 3:
      return Level::kVeryHigh;
    case 1:
    default:
      return Level::kModerate;
  }
}

}  // namespace

TaptionWebRTCAPMHandle taption_webrtc_apm_create(
    int sample_rate_hz,
    int suppression_level
) {
  if (sample_rate_hz != 16000 && sample_rate_hz != 32000 && sample_rate_hz != 48000) {
    return nullptr;
  }

  webrtc::AudioProcessing::Config config;
  config.echo_canceller.enabled = false;
  config.gain_controller1.enabled = false;
  config.gain_controller2.enabled = false;
  config.high_pass_filter.enabled = false;
  config.noise_suppression.enabled = true;
  config.noise_suppression.level = resolveLevel(suppression_level);

  auto processing = webrtc::AudioProcessingBuilder().SetConfig(config).Create();
  if (!processing) {
    return nullptr;
  }

  return new (std::nothrow) TaptionWebRTCAPMProcessor(
      sample_rate_hz,
      std::move(processing)
  );
}

void taption_webrtc_apm_destroy(TaptionWebRTCAPMHandle handle) {
  delete static_cast<TaptionWebRTCAPMProcessor *>(handle);
}

int taption_webrtc_apm_process_10ms(
    TaptionWebRTCAPMHandle handle,
    int16_t *samples,
    size_t sample_count
) {
  auto *processor = static_cast<TaptionWebRTCAPMProcessor *>(handle);
  if (processor == nullptr || samples == nullptr ||
      sample_count != static_cast<size_t>(processor->sample_rate_hz / 100)) {
    return -1;
  }

  return processor->processing->ProcessStream(
      samples,
      processor->stream_config,
      processor->stream_config,
      samples
  );
}

int taption_webrtc_apm_samples_per_frame(TaptionWebRTCAPMHandle handle) {
  auto *processor = static_cast<TaptionWebRTCAPMProcessor *>(handle);
  return processor == nullptr ? 0 : processor->sample_rate_hz / 100;
}
