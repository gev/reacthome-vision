# Reacthome Flow for Embedded Linux

## udev rules

Copy the DRI symlink rule so the display DRM device is available at
`/dev/dri/display` regardless of whether the board uses the `vc4-drm` or
`rockchip-drm` driver:

```sh
sudo install -D -m 0644 \
  env/etc/udev/rules.d/99-dri-symlinks.rules \
  /etc/udev/rules.d/99-dri-symlinks.rules
```

Reload the udev rules and trigger them for already-present devices:

```sh
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=drm
```

## User systemd service

From the project root, copy the service unit into systemd's user unit directory:

```sh
sudo install -D -m 0644 \
  env/etc/systemd/user/reacthome-flow.service \
  /etc/systemd/user/reacthome-flow.service
```

Enable lingering for the `pi` user, reload the user service manager, and enable
the ReactHome Flow service:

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
