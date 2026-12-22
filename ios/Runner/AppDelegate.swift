import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var openChannel: FlutterMethodChannel?
  private var received: URL?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // La voce si deve sentire anche con l'interruttore silenzioso. Il microfono
    // cambia categoria da sé quando parte.
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()

    FlutterMethodChannel(name: "ripasso/screen", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        UIApplication.shared.isIdleTimerDisabled = (call.arguments as? Bool) == true
        result(nil)
      }

    openChannel = FlutterMethodChannel(name: "ripasso/open", binaryMessenger: messenger)
    openChannel?.setMethodCallHandler { [weak self] call, result in
      guard call.method == "take" else { return result(FlutterMethodNotImplemented) }
      guard let url = self?.received else { return result(nil) }
      self?.received = nil
      DispatchQueue.global(qos: .userInitiated).async {
        let text = AppDelegate.read(url)
        DispatchQueue.main.async {
          result(text ?? FlutterError(code: "read", message: "File non leggibile", details: nil))
        }
      }
    }
  }

  /// File aperto da un'altra app (per esempio da WhatsApp).
  func keep(_ url: URL) {
    guard url.isFileURL else { return }
    received = url
    openChannel?.invokeMethod("opened", arguments: nil)
  }

  private static func read(_ url: URL) -> String? {
    let scoped = url.startAccessingSecurityScopedResource()
    defer {
      if scoped { url.stopAccessingSecurityScopedResource() }
      // La copia che iOS mette in Inbox non serve più.
      if url.deletingLastPathComponent().lastPathComponent == "Inbox" {
        try? FileManager.default.removeItem(at: url)
      }
    }
    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    guard size <= 20 * 1024 * 1024, let data = try? Data(contentsOf: url) else { return nil }
    return String(data: data, encoding: .utf8)
  }
}
