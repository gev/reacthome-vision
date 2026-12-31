import Cocoa
import FlutterMacOS
import UniformTypeIdentifiers

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let files = FlutterMethodChannel(
      name: "net.reacthome.music/files",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    files.setMethodCallHandler { [weak self] call, result in
      guard call.method == "openMidi" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let window = self else { result(nil); return }
      let panel = NSOpenPanel()
      panel.allowedContentTypes = [.midi]
      panel.allowsMultipleSelection = false
      panel.canChooseDirectories = false
      panel.beginSheetModal(for: window) { response in
        result(response == .OK ? panel.url?.path : nil)
      }
    }

    super.awakeFromNib()
  }
}
