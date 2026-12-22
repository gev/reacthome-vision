#!/bin/bash
# Run on ARM64 with the same WebRTC checkout used to build the SDK.
set -euo pipefail
src=$(realpath "${1:?pass WebRTC src}")
absl=$(realpath "${2:-$src/third_party/abseil-cpp}")
module=$(realpath "${3:-native/libvision_v4l2.so}")
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir hardware software
cp "$module" hardware/libvision_v4l2.so
g++ -std=c++20 -ffunction-sections -fdata-sections -O1 -DNDEBUG \
  -DWEBRTC_LINUX -DWEBRTC_POSIX -I"$src" -I"$absl" \
  "$here/adapter_test.cc" \
  "$src"/api/video/{color_space,encoded_image,video_frame,i420_buffer,video_frame_buffer,hdr_metadata}.cc \
  "$src"/api/video_codecs/video_decoder.cc \
  "$src"/rtc_base/{checks,memory/aligned_malloc,ref_counter}.cc \
  -Wl,--gc-sections -l:libyuv.so.0 -ldl -o hardware/test
cp hardware/test software/test
ffmpeg -v error -f lavfi -i testsrc2=s=640x360:r=30 -frames:v 90 \
  -pix_fmt yuv420p -c:v libx264 -preset ultrafast -tune zerolatency \
  -x264-params keyint=30:aud=1:repeat-headers=1 -f h264 sample.h264
timeout 20 hardware/test sample.h264 capacity
timeout 20 software/test sample.h264 software
