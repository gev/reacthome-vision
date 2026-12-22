#pragma once

#include <stddef.h>
#include <stdint.h>

// No libav or C++ types cross the boundary between the Debian and Chromium
// toolchains. Plane pointers are borrowed until the callback returns.
struct VisionI420 {
  uint32_t timestamp;
  int width, height;
  const uint8_t* plane[3];
  int stride[3];
};
using VisionOutput = void (*)(void*, const VisionI420*);

struct VisionV4l2 {
  void* (*open)();
  // One Annex B access unit per call. Returns null on success, including
  // buffered input, or a static error message on permanent failure.
  const char* (*decode)(void*, const uint8_t*, size_t, uint32_t, bool,
                        VisionOutput, void*);
  void (*close)(void*);
};

extern "C" __attribute__((visibility("default")))
const VisionV4l2* vision_v4l2_v1();
