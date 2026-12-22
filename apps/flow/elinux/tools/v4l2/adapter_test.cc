// Standalone adapter test. Compile against the pinned WebRTC frame sources.
// Only the software fallback is simulated, to observe which input it gets.
#include "vision_decoder_factory.cc"

#include <fstream>
#include <iterator>

namespace webrtc {
namespace {
class Spy final : public VideoDecoder {
 public:
  bool Configure(const Settings&) override { return true; }
  int32_t RegisterDecodeCompleteCallback(DecodedImageCallback*) override { return 0; }
  int32_t Release() override { return 0; }
  int32_t Decode(const EncodedImage& image, bool, int64_t) override {
    last = image.RtpTimestamp();
    ++count;
    return 0;
  }
  int count = 0;
  uint32_t last = 0;
};

class Sink final : public DecodedImageCallback {
 public:
  int32_t Decoded(VideoFrame& frame) override {
    if (frame.rtp_timestamp() != count * 3000u ||
        frame.width() != 640 || frame.height() != 360)
      std::abort();
    if (!count) first = frame.video_frame_buffer();
    ++count;
    return 0;
  }
  scoped_refptr<VideoFrameBuffer> first;
  unsigned count = 0;
};

int Check(const char* path, bool hardware) {
  std::ifstream input(path, std::ios::binary);
  std::vector<uint8_t> bytes(std::istreambuf_iterator<char>(input), {});
  std::vector<size_t> frames;
  for (size_t i = 0; i + 4 < bytes.size(); ++i)
    if (!bytes[i] && !bytes[i+1] && !bytes[i+2] &&
        bytes[i+3] == 1 && bytes[i+4] == 9) frames.push_back(i);
  if (frames.size() != 90) return 2;
  frames.push_back(bytes.size());
  Sink sink;
  auto spy = std::make_unique<Spy>();
  Spy* sw = spy.get();
  PiDecoder decoder(std::move(spy));
  VideoDecoder::Settings settings;
  settings.set_codec_type(kVideoCodecH264);
  if (!decoder.Configure(settings) ||
      decoder.RegisterDecodeCompleteCallback(&sink)) return 3;
  EncodedImage image;
  for (unsigned i = 0; i < 90; ++i) {
    image.SetRtpTimestamp(i * 3000u);
    image.set_frame_type(i % 30 ? VideoFrameType::kVideoFrameDelta
                                : VideoFrameType::kVideoFrameKey);
    image.SetEncodedData(EncodedImageBuffer::Create(
        bytes.data()+frames[i], frames[i+1]-frames[i]));
    if (decoder.Decode(image, false, 0) != 0) return 4;
  }
  if (decoder.GetDecoderInfo().is_hardware_accelerated != hardware) return 5;
  if (hardware) {
    if (sw->count || sink.count != 90) return 6;
    // Force packet loss and check that deltas aren't fed to a cold decoder.
    if (decoder.Decode(image, true, 0) != WEBRTC_VIDEO_CODEC_ERROR) return 7;
    if (decoder.GetDecoderInfo().is_hardware_accelerated || sw->count) return 8;
    image.set_frame_type(VideoFrameType::kVideoFrameKey);
    image.SetRtpTimestamp(270000);
    image.SetEncodedData(EncodedImageBuffer::Create(bytes.data(), frames[1]));
    if (decoder.Decode(image, false, 0) || sw->count != 1 || sw->last != 270000)
      return 9;
    if (!sink.first || sink.first->GetI420()->StrideY() < 640) return 10;
  } else if (sw->count != 90 || sink.count) {
    return 11;
  }
  if (decoder.Release()) return 12;
  fprintf(stderr, "adapter hardware frames=%u software submissions=%d\n",
          sink.count, sw->count);
  return 0;
}
}  // namespace
}  // namespace webrtc

int main(int argc, char** argv) {
  if (argc != 3) return 1;
  const std::string mode(argv[2]);
  if (mode == "capacity") {
    webrtc::Module module;
    if (!module.api) return 13;
    void* slots[4]{};
    for (auto& slot : slots)
      if (!(slot = module.api->open())) return 14;
    const int result = webrtc::Check(argv[1], false);
    for (auto slot : slots) module.api->close(slot);
    if (result) return result;
    return webrtc::Check(argv[1], true);
  }
  return webrtc::Check(argv[1], mode == "hardware");
}
