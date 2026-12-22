# Raspberry Pi 4 H.264 decoder

This opt-in path targets flutter_webrtc 1.8.0 with the webrtc-sdk
m150.7871.10 ARM64 wrapper. It leaves the player pool, signaling and
Flutter texture renderer in place. Four views of a pooled track still
use one decoder. The decoder copies I420 output before returning each
capture buffer to the driver. YUV conversion and texture upload remain.

## Included SDK

The experimental ARM64 SDK is in `../../third_party/webrtc-pi` relative
to this directory. Its `lib/libwebrtc.so` has SHA-256
`93c6bd20dad83ae5e0ba5d951d57e6bc8edc02a0cb6eb596831755c94a637bf6`.
It was built from WebRTC revision `45da21b2e48019b9b7c4ef158e73aad7cfb7793e`
and wrapper revision `584149477d9c9232fc4ea47229d88a69e8201d10`.
The Pi module is built separately and is not included in the SDK.

## Rebuild the SDK on Linux x86-64

Use a dedicated directory with space for Chromium dependencies, both
sysroots and build outputs. A 42 GB system disk was too small for the
full upstream sync. Install the upstream Linux build prerequisites,
Git, Python 3, unzip and binutils. From this directory run

```sh
JOBS=3 ./build-sdk.sh "$HOME/vision-sdk-build"
```

The script pins the build driver, WebRTC and wrapper revisions, patches
a fresh wrapper and calls the upstream ARM64 builder. PREPARE_ONLY=1
stops before fetching the WebRTC tree. The full script has not yet been
verified end to end. The included SDK was built using a manually prepared
source tree with Rust disabled.

## Build Flow on the Pi

Use the gev flutter-elinux 3.50.0 fork, the Pi OS FFmpeg development
packages libavcodec-dev and libavutil-dev, and a user with access to
the bcm2835-codec decoder. Verify that the runtime FFmpeg provides
h264_v4l2m2m. Build in a separate checkout to preserve the installed
bundle. From apps/flow/elinux run

```sh
VISION_BUILD_V4L2=1 VISION_WEBRTC_PACING=1 \
  FLUTTER_WEBRTC_LIBWEBRTC_DIR="$PWD/third_party/webrtc-pi" \
  flutter-elinux build elinux --release --target-backend-type=gbm \
  --dart-define=VISION_WEBRTC_STATS=true
cd build/elinux/arm64/release/bundle
mkdir -p ../disabled-libs
for file in lib/libffmpeg.so* lib/libmdk-rockchip.so*; do
  if test -e "$file"; then mv "$file" ../disabled-libs/; fi
done
ldd lib/libvision_v4l2.so
VISION_WEBRTC_V4L2=1 FLUTTER_DRM_DEVICE=/dev/dri/card1 ./flow -s 2 -b .
```

The Pi module links system libavcodec and libavutil. Keep those
installed. Only the extra bundled FFmpeg and Rockchip libraries are
moved aside for this Pi setup. The SDK opens the module beside itself
with RTLD_LOCAL and exchanges plain frame views through a C interface.

## Verify and roll back

Open an H.264 camera and check for increasing decoded counts with
`decoder=V4L2 H264 (h264_v4l2m2m)` and `powerEfficient=true`.
Check `fuser /dev/video10` against Flow's PID during playback.
Measure CPU over the same interval and compare dropped counter deltas.
The mean decode time includes device wait time. It does not measure
capture-to-display latency.

The module limits hardware use to four concurrent contexts per process.
Additional streams use software until reconfigured. This protects the
Pi against opening many decoder contexts at once. Other processes and
RTSP players can still consume hardware resources.

The factory delegates format negotiation and other codecs to WebRTC.
Missing modules, device errors, invalid output or stalled decoding
log a fallback reason. Software resumes at a keyframe. The next
configuration retries hardware. Restart with VISION_WEBRTC_V4L2=0
to use the built-in decoder immediately. To restore the stock SDK,
launch the preserved original bundle or build in a fresh checkout with
both build variables unset.

## Standalone tests on the Pi

With FFmpeg CLI including libx264, CMake, g++, libyuv-dev and matching
WebRTC and Abseil sources available, run from this directory

```sh
cmake -S . -B native -DCMAKE_BUILD_TYPE=Release
cmake --build native -j2
./test-pi.sh native/v4l2_smoke
./test-adapter.sh /path/to/webrtc/src
```

The first test checks generated 360p and 720p frames against software
output, RTP wrap, resize and two decoder sessions. The second runs the
adapter with and without its module. A software test double records
submissions during recovery. Pass a separate Abseil root as the second
argument when using a source archive without third_party dependencies.
