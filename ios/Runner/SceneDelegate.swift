import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    keep(connectionOptions.urlContexts)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    keep(URLContexts)
  }

  private func keep(_ contexts: Set<UIOpenURLContext>) {
    guard let url = contexts.first?.url else { return }
    (UIApplication.shared.delegate as? AppDelegate)?.keep(url)
  }
}
