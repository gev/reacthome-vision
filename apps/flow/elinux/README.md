# Reacthome Flow for Embedded Linux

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
