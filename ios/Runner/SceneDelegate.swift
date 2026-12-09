import Flutter
import UIKit

/// Màn hình app dùng lại Flutter engine đã chạy từ lúc khởi động (`AppDelegate.flutterEngine`) thay vì engine mới của
/// storyboard: Dart đã có thể đang xử lý cuộc gọi nhận từ màn hình khoá trước khi app hiện lên.
class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let windowScene = scene as? UIWindowScene, let app = UIApplication.shared.delegate as? AppDelegate {
      let engine = app.flutterEngine
      // Scene mở lại sau khi bị gỡ: engine vẫn giữ màn cũ, dùng lại để khỏi gắn hai màn vào một engine.
      let controller = engine.viewController ?? FlutterViewController(engine: engine, nibName: nil, bundle: nil)
      let window = UIWindow(windowScene: windowScene)
      window.rootViewController = controller
      self.window = window
      window.makeKeyAndVisible()
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
