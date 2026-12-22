# Reacthome Flow for Embedded Linux

See [Raspberry Pi H.264 decoding](tools/v4l2/README.md) for the optional hardware build.

## WebRTC texture pacing

For a Pi display where fullscreen video delays UI updates, enable pacing
from `apps/flow/elinux` with

```sh
VISION_WEBRTC_PACING=1 flutter-elinux build elinux --release --target-backend-type=gbm
```

This works independently of the decoder. To use it with V4L2, add the
same environment variable to the hardware build command. CMake uses
Python 3 to generate a renderer from flutter_webrtc 1.8.0 in the build
directory. It leaves the pub cache untouched. Reconfigure with the
variable unset to restore the stock renderer.

The renderer keeps the latest frame per texture. It requests redraws
at least 60 ms apart and waits for Flutter to sample the texture before
requesting another redraw, with a 500 ms retry for missed requests.
It reuses the converted pixels when the same frame is sampled again.
At 30 fps this typically requests about 15 redraws per second, so video
may look less smooth. UI redraws can also sample a newer frame.
WebRTC stats count decoded frames, not visible updates.

## WebRTC decoder diagnostics

From `apps/flow/elinux`, build a diagnostic release with

```sh
flutter-elinux build elinux --release --target-backend-type=gbm \
  --dart-define=VISION_WEBRTC_STATS=true
```

Open a camera and filter the player output for `[WebRTC decoder]`.
Each receiving peer samples its inbound video reports every five seconds.
Views that share a pooled player also share its sampler. The texture number
identifies that player during playback.

`decoded` and `dropped` are cumulative WebRTC receive counters. They do
not measure Flutter presentation. `meanDecodeMs` is the report's total
decode time in milliseconds divided by its decoded frame count. A missing
field appears as `?` or `unknown`. Check the decoder name alongside device
activity during playback before drawing conclusions about hardware decoding.

Omit the Dart define for the normal build, which does not poll WebRTC stats.

## udev rules

Install the DRI symlink rule so the display DRM device is available at
`/dev/dri/display`, whether the board uses the `vc4-drm` or `rockchip-drm`
driver:

```sh
sudo install -D -m 0644 \
  env/etc/udev/rules.d/99-dri-symlinks.rules \
  /etc/udev/rules.d/99-dri-symlinks.rules
```

Reload the udev rules and apply them to devices that are already present:

```sh
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=drm
```

## User systemd service

From the project root, copy the service unit to the systemd user unit
directory:

```sh
sudo install -D -m 0644 \
  env/etc/systemd/user/reacthome-flow.service \
  /etc/systemd/user/reacthome-flow.service
```

Enable lingering for the `pi` user, reload the user service manager, and start
the Reacthome Flow service:

```sh
sudo loginctl enable-linger pi
systemctl --user daemon-reload
systemctl --user enable --now reacthome-flow.service
```

Check the service status and view logs from the current boot:

```sh
systemctl --user status reacthome-flow.service
journalctl --user -u reacthome-flow.service -b
```

## PulseAudio

Restart PulseAudio:

```sh
systemctl --user restart pulseaudio
```

Set the microphone input volume to 24 dB:

```sh
pactl set-source-volume alsa_input.platform-soc_sound.stereo-fallback 24dB
```

Read the current microphone input volume:

```sh
pactl get-source-volume alsa_input.platform-soc_sound.stereo-fallback
```

### Volume scale

PulseAudio uses a cubic volume scale. A volume value of `65536` represents
0 dB (100%). Convert a dB value to a PulseAudio volume value with:

```text
volume = round(65536 × 10^(dB / 60))
```

To convert a PulseAudio volume value back to dB, use:

```text
dB = 60 × log10(volume / 65536)
```

| Gain | PulseAudio volume value | Amplitude multiplier |
| ---: | ---: | ---: |
| 0 dB | 65536 | ×1 |
| +6 dB | 82505 | ×2 |
| +12 dB | 103868 | ×4 |
| +18 dB | 130762 | ×8 |
| +24 dB | 164619 | ×15.85 |
| +30 dB | 207243 | ×31.62 |
| +36 dB | 260904 | ×63.1 |
| +42 dB | 328458 | ×125.89 |
| +48 dB | 413504 | ×251.19 |
