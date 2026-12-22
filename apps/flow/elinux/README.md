# Reacthome Flow for Embedded Linux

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

## Audio stacks

Use `env/pipewire` for current devices and `env/pulseaudio` for legacy devices.
Install only the configuration for the selected audio stack.

PipeWire:

```sh
sudo install -D -m 0644 \
  env/pipewire/etc/asound.conf \
  /etc/asound.conf
install -D -m 0644 \
  env/pipewire/.config/pipewire/pipewire.conf.d/10-mic-boost.conf \
  ~/.config/pipewire/pipewire.conf.d/10-mic-boost.conf
install -D -m 0644 \
  env/pipewire/.config/pipewire/pipewire.conf.d/20-quantum.conf \
  ~/.config/pipewire/pipewire.conf.d/20-quantum.conf
```

PulseAudio:

```sh
sudo install -D -m 0644 \
  env/pulseaudio/etc/asound.conf \
  /etc/asound.conf
install -D -m 0644 \
  env/pulseaudio/.config/pulse/default.pa \
  ~/.config/pulse/default.pa
```

## User systemd service

Select the same audio stack and copy its service unit to the systemd user unit
directory:

```sh
AUDIO_STACK=pipewire # or pulseaudio
sudo install -D -m 0644 \
  "env/${AUDIO_STACK}/etc/systemd/user/reacthome-flow.service" \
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

## PipeWire

The `10-mic-boost.conf` fragment creates the stereo virtual source `mic_boost`
from `alsa_input.platform-soc_sound.stereo-fallback`, applies +24 dB gain and
makes it the default audio source. The `20-quantum.conf` fragment fixes the
audio quantum at 256 frames (5.33 ms at 48 kHz) to prevent buffer underruns.

Restart PipeWire and WirePlumber after installing or changing the fragment:

```sh
systemctl --user restart pipewire wireplumber
```

Check that `mic_boost` is selected as the default source:

```sh
wpctl status
pw-metadata -n default 0 default.audio.source
```

### Gain

The filter uses a linear amplitude multiplier. Convert dB to the `Mult` value
with:

```text
Mult = 10^(dB / 20)
```

The configured +24 dB gain corresponds to `Mult = 15.848932`.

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
