#include "vision_v4l2.h"

#include <cstdio>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

struct Test {
  FILE* file;
  int sent = 0, received = 0;
  bool failed = false;

  static uint32_t Timestamp(unsigned index) { return 0xffff0000u + index * 3000u; }
  static void Frame(void* arg, const VisionI420* frame) {
    auto& test = *static_cast<Test*>(arg);
    if (frame->timestamp != Timestamp(test.received)) {
      fprintf(stderr, "timestamp mismatch %u expected %u\n",
              frame->timestamp, Timestamp(test.received));
      test.failed = true;
    }
    if (test.received < 3)
      fprintf(stderr, "sent=%d output=%d size=%dx%d pts=%u\n", test.sent,
              test.received, frame->width, frame->height, frame->timestamp);
    for (int i = 0; i < 3; ++i) {
      int shift = i ? 1 : 0;
      for (int row = 0; row < (frame->height >> shift); ++row)
        fwrite(frame->plane[i] + row * frame->stride[i], 1,
               frame->width >> shift, test.file);
    }
    ++test.received;
  }
};

int main(int argc, char** argv) {
  if (argc == 2 && std::string(argv[1]) == "--capacity") {
    auto api = vision_v4l2_v1();
    void* slots[4]{};
    for (auto& slot : slots)
      if (!(slot = api->open())) return 5;
    if (api->open()) return 6;
    api->close(slots[0]);
    if (!(slots[0] = api->open())) return 7;
    for (auto slot : slots) api->close(slot);
    return 0;
  }
  if (argc != 3) return 2;
  std::ifstream input(argv[1], std::ios::binary);
  std::vector<uint8_t> data(std::istreambuf_iterator<char>(input), {});
  std::vector<size_t> offsets;
  // Test fixtures contain a four-byte start code and AUD before each picture.
  for (size_t i = 0; i + 4 < data.size(); ++i)
    if (!data[i] && !data[i+1] && !data[i+2] && data[i+3] == 1 && data[i+4] == 9)
      offsets.push_back(i);
  if (offsets.empty()) return 2;
  offsets.push_back(data.size());
  auto api = vision_v4l2_v1();
  auto decoder = api->open();
  if (!decoder) return 3;
  Test test{fopen(argv[2], "wb")};
  if (!test.file) return 2;
  for (size_t i = 0; i + 1 < offsets.size(); ++i) {
    ++test.sent;
    if (const char* error = api->decode(decoder, data.data()+offsets[i],
          offsets[i+1]-offsets[i], Test::Timestamp(i), i%30 == 0, Test::Frame, &test)) {
      fprintf(stderr, "frame=%zu %s\n", i, error);
      test.failed = true;
      break;
    }
  }
  api->close(decoder);
  if (fclose(test.file)) return 4;
  fprintf(stderr, "sent=%d received=%d\n", test.sent, test.received);
  return test.failed || test.received != test.sent || !test.received;
}
