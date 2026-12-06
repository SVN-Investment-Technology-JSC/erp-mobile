import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // flutter_local_notifications + firebase_messaging: app làm delegate của trung tâm thông báo để nhận sự kiện
    // bấm thông báo và hiện thông báo khi app đang mở.
    UNUserNotificationCenter.current().delegate = self
    application.registerForRemoteNotifications()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Giữ màn hình sáng trong cuộc gọi/họp (kênh `ep_call/native`, hàm `setKeepScreenOn`).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "EpCallNative") {
      let channel = FlutterMethodChannel(name: "ep_call/native", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        if call.method == "setKeepScreenOn" {
          let on = (call.arguments as? [String: Any])?["on"] as? Bool ?? false
          DispatchQueue.main.async { UIApplication.shared.isIdleTimerDisabled = on }
          result(nil)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
