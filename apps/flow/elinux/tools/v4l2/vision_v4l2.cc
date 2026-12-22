#include "vision_v4l2.h"

extern "C" {
#include <libavcodec/avcodec.h>
#include <libavutil/dict.h>
}

#include <atomic>
#include <climits>
#include <cstdio>
#include <chrono>
#include <cstring>
#include <memory>
#include <new>
#include <thread>

namespace {
// Reserve before probing the device. Opening many concurrent contexts on
// bcm2835-codec can stall the firmware before FFmpeg can report failure.
constexpr unsigned kMaxDecoders = 4;
std::atomic<unsigned> reserved{0};

struct Decoder {
  bool owns_slot = false;
  AVCodecContext* codec = nullptr;
  AVPacket* packet = av_packet_alloc();
  AVFrame* frame = av_frame_alloc();
  unsigned pending = 0;

  ~Decoder() {
    av_packet_free(&packet);
    av_frame_free(&frame);
    avcodec_free_context(&codec);
    if (owns_slot) --reserved;
  }

  const char* Receive(VisionOutput output, void* user) {
    for (;;) {
      int rc = avcodec_receive_frame(codec, frame);
      if (rc == AVERROR(EAGAIN)) return nullptr;
      if (rc < 0) return "V4L2 receive failed";
      if (!pending || frame->pts < 0 || frame->pts > UINT32_MAX)
        return "missing V4L2 timestamp";
      if (frame->flags & AV_FRAME_FLAG_CORRUPT || frame->decode_error_flags)
        return "corrupt frame";
      if (frame->format != AV_PIX_FMT_YUV420P ||
          frame->width <= 0 || frame->height <= 0 ||
          frame->width > 1920 || frame->height > 1088)
        return "unsupported capture format";
      VisionI420 view{};
      view.timestamp = static_cast<uint32_t>(frame->pts);
      view.width = frame->width;
      view.height = frame->height;
      for (int i = 0; i < 3; ++i) {
        if (!frame->data[i] ||
            frame->linesize[i] < (i ? (view.width + 1) / 2 : view.width))
          return "invalid capture plane";
        view.plane[i] = frame->data[i];
        view.stride[i] = frame->linesize[i];
      }
      --pending;
      output(user, &view);
      av_frame_unref(frame);
    }
  }
};

void* Open() {
  const AVCodec* driver = avcodec_find_decoder_by_name("h264_v4l2m2m");
  if (!driver) return nullptr;
  std::unique_ptr<Decoder> d(new (std::nothrow) Decoder());
  if (!d || !d->packet || !d->frame) return nullptr;
  if (reserved.fetch_add(1) >= kMaxDecoders) {
    --reserved;
    fprintf(stderr, "[WebRTC decoder] V4L2 session limit reached\n");
    return nullptr;
  }
  d->owns_slot = true;
  d->codec = avcodec_alloc_context3(driver);
  if (!d->codec) return nullptr;
  d->codec->pkt_timebase = {1, 90000};
  d->codec->flags |= AV_CODEC_FLAG_LOW_DELAY;
  d->codec->pix_fmt = AV_PIX_FMT_YUV420P;
  AVDictionary* options = nullptr;
  av_dict_set(&options, "pixel_format", "yuv420p", 0);
  av_dict_set(&options, "num_output_buffers", "4", 0);
  const int rc = avcodec_open2(d->codec, driver, &options);
  av_dict_free(&options);
  return rc < 0 ? nullptr : d.release();
}

const char* Decode(void* handle, const uint8_t* data, size_t length,
                   uint32_t timestamp, bool key, VisionOutput output, void* user) {
  Decoder& d = *static_cast<Decoder*>(handle);
  if (!data || !length || length > INT_MAX - AV_INPUT_BUFFER_PADDING_SIZE)
    return "invalid access unit";
  // av_new_packet supplies the zero padding required by system FFmpeg.
  if (av_new_packet(d.packet, static_cast<int>(length)) < 0)
    return "packet allocation failed";
  memcpy(d.packet->data, data, length);
  d.packet->pts = timestamp;
  if (key) d.packet->flags |= AV_PKT_FLAG_KEY;
  int rc = avcodec_send_packet(d.codec, d.packet);
  if (rc == AVERROR(EAGAIN)) {
    if (const char* reason = d.Receive(output, user)) return reason;
    rc = avcodec_send_packet(d.codec, d.packet);
  }
  av_packet_unref(d.packet);
  if (rc < 0) return "V4L2 send failed";
  ++d.pending;
  if (const char* reason = d.Receive(output, user)) return reason;
  // The Pi driver can finish a picture between input packets. Waiting for
  // the next Decode call to collect it adds a full frame of latency. Bound
  // the wait on the decoder queue and tolerate startup buffering.
  using namespace std::chrono;
  const auto deadline = steady_clock::now() + milliseconds(20);
  while (d.pending && steady_clock::now() < deadline) {
    std::this_thread::sleep_for(milliseconds(1));
    if (const char* reason = d.Receive(output, user)) return reason;
  }
  return d.pending > 6 ? "V4L2 stalled" : nullptr;
}

void Close(void* handle) { delete static_cast<Decoder*>(handle); }
}  // namespace

extern "C" const VisionV4l2* vision_v4l2_v1() {
  static const VisionV4l2 api{Open, Decode, Close};
  return &api;
}
