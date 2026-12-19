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
    // Mở app bằng cách bấm một cuộc gọi của app trong Nhật ký cuộc gọi (app đang tắt): gọi lại hội thoại đó.
    for activity in connectionOptions.userActivities {
      EpVoipCall.shared.handleUserActivity(activity)
    }
    // Mở app nguội từ Share Extension (`savinaerp://share-incoming`): gói nằm trong App Group, Dart lấy qua `consumeInitialShare`
    // (hoặc `sceneDidBecomeActive`). `connectionOptions` không lọc được nên URL này vẫn tới `super`, nhưng
    // `EpIncomingShareBridge` (đăng ký `addSceneDelegate`) báo đã xử lý nên Flutter không biến nó thành deep link.
    for urlContext in connectionOptions.urlContexts {
      _ = EpIncomingShareBridge.shared.handleIncomingUrl(urlContext.url)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  /// App đang chạy: URL chia sẻ xử lý tại chỗ, chỉ URL khác mới chuyển cho Flutter (deep link / plugin).
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    var remaining: Set<UIOpenURLContext> = []
    for ctx in URLContexts {
      if !EpIncomingShareBridge.shared.handleIncomingUrl(ctx.url) {
        remaining.insert(ctx)
      }
    }
    if !remaining.isEmpty {
      super.scene(scene, openURLContexts: remaining)
    }
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    EpIncomingShareBridge.shared.deliverPendingIfAny()
  }

  /// Bấm một cuộc gọi của app trong Nhật ký cuộc gọi khi app đang chạy: gọi lại; hoạt động khác để Flutter xử lý như cũ.
  override func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    if EpVoipCall.shared.handleUserActivity(userActivity) { return }
    super.scene(scene, continue: userActivity)
  }
}
