# WebRTC hardware decoding review

## Goal

Reduce CPU usage for WebRTC video on Raspberry Pi 4 and, later, Rockchip devices by using the platform's hardware H.264 decoder. Preserve WebRTC signaling, ICE, encryption, and the existing Vision player API.

## Observations

- The RTSP/FVP player works on macOS and Raspberry Pi. Its direct FVP player configures Linux decoder priorities as `V4L2M2M` and `rockchip`; the eLinux app also configures those priorities for FVP's video-player integration.
- On the Pi, the user measured approximately 40–50% CPU for RTSP/FVP and 80–90% for WebRTC, on a scale where four fully occupied cores represent 400%. These are observations, not a controlled benchmark.
- With only RTSP/FVP playing, `flow` held `/dev/video10`, the Pi's `bcm2835-codec-decode` V4L2 device.
- On 2026-12-22, a GBM release built with `gev/flutter-elinux` 3.50.0 and the stock WebRTC plugin reported `video/H264`, `decoderImplementation=FFmpeg` and `powerEfficientDecoder=false` for both 640×360 and 1280×720. Flow had no open V4L2 video device during sampling. This is consistent with software decoding. The diagnostic and installed bundles had identical `libwebrtc.so` files.
- The shared 640×360 stream reported 1,912 decoded frames, zero dropped frames and 6.026 ms mean decode time. The 1280×720 stream reported 510 decoded frames, one dropped frame and 19.099 ms mean decode time. These cumulative WebRTC metrics exclude presentation. The streams had different start times, and the 720p frame rate varied. See [diagnostic build and logging](apps/flow/elinux/README.md#webrtc-decoder-diagnostics).
- A WebRTC session received video and decoded frames on the Pi. Passing the actual video track ID to `RTCVideoRenderer.setSrcObject` restored rendering. That fix is independent of hardware decoder selection.
- The previous connection logs included a separate reconnect failure. That is a player lifecycle issue to investigate separately.

## Current architecture

The Vision WebRTC player allows `flutter_webrtc` `^1.6.3`, resolved to 1.8.0 in the tested build. Its eLinux plugin links a prebuilt `libwebrtc.so` from release `m150.7871.10`. The library receives and decrypts WebRTC media, assembles compressed frames, and selects a video decoder. WebRTC encryption does not prevent passing decrypted compressed frames to a hardware decoder.

The RTSP player uses FVP/MDK and its own FFmpeg and hardware decoder integration. Its FVP settings do not configure WebRTC's native library. The stock Linux wrapper registers CreateBuiltinVideoDecoderFactory in rtc_peerconnection_factory_impl.cc. Its H.264 decoder uses WebRTC's bundled FFmpeg. [WebRTC H.264 decoder](https://webrtc.googlesource.com/src.git/+/0fa90887c5bf15aa6e73c2df78cae31feb82fa54/modules/video_coding/codecs/h264/h264_decoder_impl.cc) · [MDK Raspberry Pi decoder setup](https://github.com/wang-bin/mdk-sdk)

The eLinux `flutter_webrtc` renderer uses a pixel-buffer texture and converts video frames to ARGB. Hardware decoding could reduce decoding CPU while leaving frame conversion and texture copies as significant costs. Measure both before pursuing a separate zero-copy rendering change.

## Pi prototype

The [optional SDK build](apps/flow/elinux/tools/v4l2/README.md) pins
WebRTC 45da21b2 and wrapper 58414947 from m150.7871.10. The Linux ARM64
test build used the release settings with Rust and Chromium prelude
disabled to fit the VM. It built the shared library target alone. All
78 exported symbol names matched the installed binary. The GBM
release packaged the same SHA-256 as the cross-compiled library.

The factory wraps the built-in H.264 decoder. A local module uses
Pi OS libavcodec.so.59 and libavutil.so.57 for h264_v4l2m2m. The wrapper
copies compressed access units into padded packets and copies decoded
YU12 planes into an owned WebRTC I420Buffer. The existing texture path
still converts frames to ARGB. A bounded polling loop on the decode
queue waits up to 20 ms for output between FFmpeg calls.

Generated 30 fps test streams passed at 640×360 and 1280×720, including
an in-stream resize, timestamp wrap and two concurrent decoder instances.
The adapter test delivered 90 hardware frames and checked fallback
submissions with a software test double.

## Live camera results

The stock 640×360 shared stream ran at 30 fps. A 60-second sample
used 38.13% of one core for the whole Flow process and added two
dropped frames. With the custom SDK, the same size reported
V4L2 H264 (h264_v4l2m2m), powerEfficient=true and an open /dev/video10.
Its first 1,628 decoded frames had zero reported drops. A 30-second
thread sample showed 21% of a core on Flutter raster and 4.27% on the
decoder queue. These are thread totals, not conversion-only timings.
The camera layout changed before the minute ended, so the mixed CPU
sample cannot establish a speedup.

Independent 704×480 and 1280×720 streams also reported hardware frames.
Under a larger load the uncapped prototype reached 16 device handles.
Firmware calls timed out, player cleanup stalled and the kernel reported
bcm2835-codec errors. The Pi needed a reboot. The module now reserves
at most four concurrent contexts per process, including opens in flight.
Additional decoders take the software path. This limit is a conservative
choice, not a measured firmware capacity or a system-wide reservation.

After reboot, the Pi passed the four-session capacity test. The fifth
session routed 90 inputs to a software test double. After release,
a new decoder delivered 90 hardware frames. The capped Flow build
ran three independent 704×480 streams, then a 640×360 and 1280×720
pair. The pair reached 1,789 and 1,355 decoded frames respectively
with zero reported drops. During a 20-second interval with both active,
Flow used 53.3% of one core. All device handles closed on exit from
the camera view without a cleanup timeout. The dual-stream reading
cannot be compared directly to the single-stream baseline.

## Matched 640×360 benchmark

The same GBM release ran twice with one shared H.264 stream. Flow was
restarted between runs with VISION_WEBRTC_V4L2 set to 0 and then 1.
Each sample lasted 60 seconds after warmup. CPU percentages use one
logical core as 100%. Thread readings are included in process CPU.

| Metric | Software FFmpeg | Hardware V4L2 |
|---|---:|---:|
| Flow CPU | 36.33% | 27.12% |
| Decoder queue CPU | 14.61% | 4.15% |
| Flutter raster CPU | 15.06% | 15.29% |
| Decoded frames | 1,780 | 1,751 |
| Decoded fps | 29.63 | 29.14 |
| WebRTC dropped frames | 0 | 0 |
| Mean decode time | 4.992 ms | 7.082 ms |
| Open /dev/video10 handles | 0 | 1 |

Flow CPU fell 25.4% and decoder queue CPU fell 71.6%. WebRTC decode
time includes waiting for hardware output. The raster thread accounted
for 56% of Flow CPU in hardware mode. Its total includes other rendering
work. This comparison does not isolate conversion or upload costs,
measure display latency, or address clicks failing during HD playback.

## Remaining validation

- Measure presentation latency, conversion and texture upload costs.
- Exercise live fifth-stream software fallback, reconnects, loss,
  audio and non-H.264 video. Validate Rockchip separately.

The implementation task is in [WEBRTC_HARDWARE_DECODING_TASK.md](WEBRTC_HARDWARE_DECODING_TASK.md).
