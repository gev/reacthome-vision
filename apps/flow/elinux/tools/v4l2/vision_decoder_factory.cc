#include "vision_decoder_factory.h"

#include <dlfcn.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "api/video/i420_buffer.h"
#include "api/video_codecs/builtin_video_decoder_factory.h"
#include "modules/video_coding/include/video_error_codes.h"
#include "vision_v4l2.h"

namespace webrtc {
namespace {
constexpr char kModuleName[] = "libvision_v4l2.so";

// Only look beside our own libwebrtc.so. The module uses Debian's versioned
// FFmpeg symbols. Chromium's private FFmpeg is never passed a Debian object.
class Module {
 public:
  Module() {
    Dl_info info{};
    if (!dladdr(kModuleName, &info) || !info.dli_fname)
      return;
    std::string path(info.dli_fname);
    auto slash = path.rfind('/');
    if (slash == std::string::npos) return;
    path.resize(slash + 1);
    path += kModuleName;
    handle_ = dlopen(path.c_str(), RTLD_NOW | RTLD_LOCAL);
    if (!handle_) return;
    auto get = reinterpret_cast<decltype(&vision_v4l2_v1)>(
        dlsym(handle_, "vision_v4l2_v1"));
    if (get) api = get();
  }

  ~Module() {
    if (handle_) dlclose(handle_);
  }
  Module(const Module&) = delete;
  Module& operator=(const Module&) = delete;
  const VisionV4l2* api = nullptr;

 private:
  void* handle_ = nullptr;
};

class PiDecoder final : public VideoDecoder {
 public:
  explicit PiDecoder(std::unique_ptr<VideoDecoder> software)
      : software_(std::move(software)) {}
  ~PiDecoder() override { StopHardware(); }

  bool Configure(const Settings& settings) override {
    StopHardware();
    waiting_for_key_ = false;
    if (!software_->Configure(settings)) return false;
    if (!module_.api) {
      Fallback("module unavailable");
    } else if (!(decoder_ = module_.api->open())) {
      Fallback("device or h264_v4l2m2m unavailable");
    }
    return true;
  }

  int32_t RegisterDecodeCompleteCallback(DecodedImageCallback* cb) override {
    callback_ = cb;
    return software_->RegisterDecodeCompleteCallback(cb);
  }

  int32_t Release() override {
    StopHardware();
    return software_->Release();
  }

  int32_t Decode(const EncodedImage& input, bool missing,
                 int64_t render_time_ms) override {
    if (!callback_) return WEBRTC_VIDEO_CODEC_UNINITIALIZED;
    if (!input.data() || !input.size()) return WEBRTC_VIDEO_CODEC_ERR_PARAMETER;
    if (decoder_) {
      if (missing || pending_.size() >= 12 ||
          pending_.find(input.RtpTimestamp()) != pending_.end()) {
        Fallback("discontinuity or missing frame");
      } else {
        auto& color = pending_[input.RtpTimestamp()];
        if (input.ColorSpace()) color = *input.ColorSpace();
        const char* error = module_.api->decode(
            decoder_, input.data(), input.size(), input.RtpTimestamp(),
            input.IsKey(), OnFrame, this);
        if (!error && !bad_output_) return WEBRTC_VIDEO_CODEC_OK;
        // Never replay a frame already delivered before a later dequeue error.
        bool delivered = !pending_.count(input.RtpTimestamp());
        Fallback(error ? error : "unmatched timestamp");
        if (delivered) return WEBRTC_VIDEO_CODEC_OK_REQUEST_KEYFRAME;
      }
    }
    // A cold software decoder has no reference frames. A negative return
    // triggers WebRTC's keyframe recovery until an independent frame arrives.
    if (waiting_for_key_ && !input.IsKey()) return WEBRTC_VIDEO_CODEC_ERROR;
    waiting_for_key_ = false;
    return software_->Decode(input, missing, render_time_ms);
  }

  DecoderInfo GetDecoderInfo() const override {
    if (!decoder_) return software_->GetDecoderInfo();
    DecoderInfo info;
    info.implementation_name = ImplementationName();
    info.is_hardware_accelerated = active_;
    return info;
  }

  const char* ImplementationName() const override {
    if (!decoder_) return software_->ImplementationName();
    return active_ ? "V4L2 H264 (h264_v4l2m2m)" : "V4L2 starting";
  }

 private:
  static void OnFrame(void* user, const VisionI420* view) {
    auto& self = *static_cast<PiDecoder*>(user);
    auto pos = self.pending_.find(view->timestamp);
    if (pos == self.pending_.end()) {
      self.bad_output_ = true;
      return;
    }
    // The device requeues the buffer immediately after this callback.
    auto buffer = I420Buffer::Copy(view->width, view->height,
                                  view->plane[0], view->stride[0],
                                  view->plane[1], view->stride[1],
                                  view->plane[2], view->stride[2]);
    auto frame = VideoFrame::Builder()
                     .set_video_frame_buffer(std::move(buffer))
                     .set_rtp_timestamp(view->timestamp)
                     .set_color_space(pos->second)
                     .build();
    self.pending_.erase(pos);
    self.active_ = true;
    self.callback_->Decoded(frame, std::nullopt, std::nullopt);
  }

  void StopHardware() {
    if (decoder_) module_.api->close(decoder_);
    decoder_ = nullptr;
    pending_.clear();
    active_ = bad_output_ = false;
  }

  void Fallback(const char* reason) {
    fprintf(stderr, "[WebRTC decoder] falling back to software: %s\n", reason);
    StopHardware();
    waiting_for_key_ = true;
  }

  Module module_;
  std::unique_ptr<VideoDecoder> software_;
  DecodedImageCallback* callback_ = nullptr;
  void* decoder_ = nullptr;
  std::map<uint32_t, std::optional<ColorSpace>> pending_;
  bool active_ = false;
  bool bad_output_ = false;
  bool waiting_for_key_ = false;
};

class PiFactory final : public VideoDecoderFactory {
 public:
  std::vector<SdpVideoFormat> GetSupportedFormats() const override {
    return builtin_->GetSupportedFormats();
  }

  CodecSupport QueryCodecSupport(const SdpVideoFormat& format, bool scaling,
                                 std::optional<Resolution> resolution) const override {
    return builtin_->QueryCodecSupport(format, scaling, resolution);
  }

  std::unique_ptr<VideoDecoder> Create(const Environment& env,
                                      const SdpVideoFormat& format) override {
    auto decoder = builtin_->Create(env, format);
    if (!decoder || (format.name != "H264" && format.name != "h264"))
      return decoder;
    return std::make_unique<PiDecoder>(std::move(decoder));
  }

 private:
  std::unique_ptr<VideoDecoderFactory> builtin_ = CreateBuiltinVideoDecoderFactory();
};

}  // namespace

std::unique_ptr<VideoDecoderFactory> CreateVisionDecoderFactory() {
  const char* enable = std::getenv("VISION_WEBRTC_V4L2");
  if (enable && std::strcmp(enable, "1") == 0) return std::make_unique<PiFactory>();
  return CreateBuiltinVideoDecoderFactory();
}
}  // namespace webrtc
