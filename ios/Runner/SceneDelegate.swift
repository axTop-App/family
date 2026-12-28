import Flutter
import UIKit
import app_links

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let chosen = connectionOptions.shortcutItem { _ = follow(chosen) }
  }

  override func windowScene(
    _ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
    completionHandler(follow(shortcutItem))
  }

  /// What was just entered is still on its way to the server.
  override func sceneDidEnterBackground(_ scene: UIScene) {
    super.sceneDidEnterBackground(scene)
    (UIApplication.shared.delegate as? AppDelegate)?.stayAwake(for: 15)
  }

  /// A shortcut on the app's icon names the link it stands for, as on
  /// Android (`shortcuts.xml`).
  private func follow(_ shortcut: UIApplicationShortcutItem) -> Bool {
    guard let link = URL(string: shortcut.type), link.scheme == "yuvomi" else { return false }
    AppLinks.shared.handleLink(url: link)
    return true
  }
}
