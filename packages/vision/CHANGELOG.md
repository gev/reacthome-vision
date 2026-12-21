## 5.0.0

* **Breaking change** — Glue `await` now builds a widget once all supplied states satisfy `exists?`. For Futures, use `then` from `ffi.vision.then` with the same arguments as before.
* Add `RawDb.closeAll()` for graceful database shutdown.

## 4.0.0

* Rename the client PubSub Glue RPC from `put` to `publish`, including the Dart binding and module.
* Requires a server that sends `publish` messages, such as reacthome-proxy 0.6.0.0.

## 0.0.1

* TODO: Describe initial release.
