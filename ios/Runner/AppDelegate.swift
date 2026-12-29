import Flutter
import UIKit
import UserNotifications
import PushKit
import CallKit
import Intents
import AVFoundation
#if canImport(WebRTC)
import WebRTC
#endif
#if canImport(livekit_client)
import livekit_client
#endif

@main
@objc class AppDelegate: FlutterAppDelegate {
  /// Flutter engine chạy NGAY lúc khởi động, không chờ màn hình (scene). iOS đánh thức app ở nền bằng push VoIP khi app đã
  /// tắt hẳn: lúc đó không có scene nào, nên engine "ngầm" của storyboard chưa có; engine này giúp Dart đăng nhập lại, nối
  /// socket và vào phòng ngay khi người dùng bấm Nghe trên màn hình khoá (như Zalo). `SceneDelegate` gắn màn hình vào chính
  /// engine này khi app hiện lên, nên chỉ có một bản Dart.
  lazy var flutterEngine = FlutterEngine(name: "ep_main")

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // flutter_local_notifications + firebase_messaging: app làm delegate của trung tâm thông báo để nhận sự kiện
    // bấm thông báo và hiện thông báo khi app đang mở.
    UNUserNotificationCenter.current().delegate = self
    flutterEngine.run()
    // Đăng ký plugin với engine TRƯỚC `super` để plugin nhận các sự kiện vòng đời của app (khởi động, token APNs...).
    GeneratedPluginRegistrant.register(with: flutterEngine)
    registerNativeChannels(flutterEngine)
    // Cuộc gọi đến khi app tắt hẳn: PushKit + CallKit sẵn sàng NGAY lúc khởi động, xem `EpVoipCall`.
    EpVoipCall.shared.start()
    application.registerForRemoteNotifications()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func registerNativeChannels(_ registry: FlutterPluginRegistry) {
    // Giữ màn hình sáng trong cuộc gọi/họp (kênh `ep_call/native`, hàm `setKeepScreenOn`).
    if let registrar = registry.registrar(forPlugin: "EpCallNative") {
      let channel = FlutterMethodChannel(name: "ep_call/native", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        if call.method == "setKeepScreenOn" {
          let on = (call.arguments as? [String: Any])?["on"] as? Bool ?? false
          DispatchQueue.main.async { UIApplication.shared.isIdleTimerDisabled = on }
          result(nil)
        } else if call.method == "setProximity" {
          // Gọi thoại nghe bằng loa trong: áp tai thì tắt màn hình (CallKit tự lo khi đang ở màn hình của hệ thống).
          let on = (call.arguments as? [String: Any])?["on"] as? Bool ?? false
          DispatchQueue.main.async { UIDevice.current.isProximityMonitoringEnabled = on }
          result(nil)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    // Thông báo chat (kênh `ep_notify/native`, phía Dart: `native_notification_bridge.dart`): gỡ thông báo APNs/FCM đã hiện theo
    // `apns-collapse-id` (= identifier) hoặc `thread-id` khi cuộc đã đọc, và đặt số trên icon app theo số chưa đọc thật.
    if let registrar = registry.registrar(forPlugin: "EpNotifyNative") {
      let channel = FlutterMethodChannel(name: "ep_notify/native", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        let args = call.arguments as? [String: Any]
        if call.method == "removeDelivered" {
          let keys = Set((args?["keys"] as? [String]) ?? [])
          if keys.isEmpty {
            result(nil)
            return
          }
          let center = UNUserNotificationCenter.current()
          center.getDeliveredNotifications { notifications in
            let ids = notifications
              .filter { keys.contains($0.request.identifier) || keys.contains($0.request.content.threadIdentifier) }
              .map { $0.request.identifier }
            if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
            DispatchQueue.main.async { result(nil) }
          }
        } else if call.method == "setBadge" {
          let count = max(0, (args?["count"] as? Int) ?? 0)
          DispatchQueue.main.async {
            if #available(iOS 16.0, *) {
              UNUserNotificationCenter.current().setBadgeCount(count) { _ in }
            } else {
              UIApplication.shared.applicationIconBadgeNumber = count
            }
            result(nil)
          }
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    // Cuộc gọi đến qua PushKit/CallKit (kênh `ep_call/voip`, phía Dart: `call_voip_ios.dart`).
    if let registrar = registry.registrar(forPlugin: "EpCallVoip") {
      EpVoipCall.shared.attach(messenger: registrar.messenger())
    }
    // Ghi âm cuộc gọi (kênh `ep_call/recording`, xem `EpCallRecorder` bên dưới).
    if let registrar = registry.registrar(forPlugin: "EpCallRecording") {
      let channel = FlutterMethodChannel(name: "ep_call/recording", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        EpCallRecorder.shared.handle(call, result: result)
      }
    }
    // Cầu nối Apple Watch (chỉ hoạt động với tài khoản được phép trong Flutter).
    if let registrar = registry.registrar(forPlugin: "EpWatchDevPunch") {
      let channel = FlutterMethodChannel(name: "ep_watch/dev_punch", binaryMessenger: registrar.messenger())
      EpWatchPunchBridge.shared.activate(channel: channel)
    }
    // Nhận tệp / văn bản chia sẻ từ Share Extension iOS (kênh `ep_share/incoming`).
    if let registrar = registry.registrar(forPlugin: "EpIncomingShare") {
      EpIncomingShareBridge.shared.attach(registrar: registrar)
    }
  }
}

/*
 Ghi âm cuộc gọi/cuộc họp về máy người ghi (phía Dart: `call_recording_native.dart`). CHƯA BIÊN DỊCH THỬ TRÊN XCODE.
 Móc vào bộ xử lý âm thanh mà flutter_webrtc dựng sẵn (`AudioManager.sharedInstance()`):
  - `capturePostProcessingAdapter`: mic của mình (sau khử vọng/lọc ồn);
  - `renderPreProcessingAdapter`: tiếng mọi người khác đã được WebRTC trộn, trước khi ra loa.
 Hai luồng về 48 kHz mono, trộn theo đồng hồ thật (thiếu mẫu thì im lặng), ghi AAC vào `.m4a` bằng `AVAudioFile`.
 Không thêm quyền (micro đã có). Nếu không nhập được module `flutter_webrtc`/`WebRTC` thì báo `none` (nút ghi âm bị tắt).
 Lưu: phía Dart mở bảng chia sẻ (share_plus) để người dùng chọn "Lưu vào Tệp".
*/
#if canImport(flutter_webrtc) && canImport(WebRTC)
import AVFoundation
import os
import flutter_webrtc
import WebRTC

/// Hàng đợi PCM mono 48 kHz (Float, thang -1...1), đổi tần số tuyến tính, có khoá.
final class EpPcmQueue {
  private var buf: [Float] = []
  private var lock = os_unfair_lock()
  private var inRate: Double = 0
  private var pos: Double = 0
  private var prev: Float = 0
  private let outRate: Double = 48000
  private let maxLatency = 24000
  private let trimTo = 7200

  func push(_ pcm: AVAudioPCMBuffer) {
    let frames = Int(pcm.frameLength)
    let channels = Int(pcm.format.channelCount)
    let rate = pcm.format.sampleRate
    guard frames > 0, channels > 0, rate > 0 else { return }
    var mono = [Float](repeating: 0, count: frames)
    if let int16 = pcm.int16ChannelData {
      for c in 0..<channels {
        let src = int16[c]
        for i in 0..<frames { mono[i] += Float(src[i]) / 32768 }
      }
    } else if let f32 = pcm.floatChannelData {
      for c in 0..<channels {
        let src = f32[c]
        for i in 0..<frames { mono[i] += src[i] }
      }
    } else {
      return
    }
    if channels > 1 {
      let k = 1 / Float(channels)
      for i in 0..<frames { mono[i] *= k }
    }
    os_unfair_lock_lock(&lock)
    defer { os_unfair_lock_unlock(&lock) }
    if rate != inRate {
      inRate = rate
      pos = 0
      prev = 0
    }
    if rate == outRate {
      buf.append(contentsOf: mono)
    } else {
      let step = rate / outRate
      while pos < Double(frames - 1) {
        let i0 = Int(pos.rounded(.down))
        let frac = Float(pos - Double(i0))
        let s0 = i0 < 0 ? prev : mono[i0]
        let s1 = mono[i0 + 1]
        buf.append(s0 + (s1 - s0) * frac)
        pos += step
      }
      pos -= Double(frames)
      prev = mono[frames - 1]
    }
    if buf.count > maxLatency { buf.removeFirst(buf.count - trimTo) }
  }

  /// Lấy đúng `count` mẫu (thiếu thì im lặng).
  func pop(_ count: Int) -> [Float] {
    os_unfair_lock_lock(&lock)
    defer { os_unfair_lock_unlock(&lock) }
    let n = min(count, buf.count)
    var out = Array(buf[0..<n])
    buf.removeFirst(n)
    if n < count { out.append(contentsOf: [Float](repeating: 0, count: count - n)) }
    return out
  }

  var available: Int {
    os_unfair_lock_lock(&lock)
    defer { os_unfair_lock_unlock(&lock) }
    return buf.count
  }
}

final class EpAudioTap: NSObject, RTCAudioRenderer {
  private let onBuffer: (AVAudioPCMBuffer) -> Void
  init(_ onBuffer: @escaping (AVAudioPCMBuffer) -> Void) { self.onBuffer = onBuffer }
  func render(pcmBuffer: AVAudioPCMBuffer) { onBuffer(pcmBuffer) }
}

final class EpRecordingSession {
  private static let rate: Double = 48000
  private static let frame = 960 // 20 ms
  private static let leadSeconds = 0.15

  let url: URL
  var micEnabled: Bool
  private let mic = EpPcmQueue()
  private let remote = EpPcmQueue()
  private var micTap: EpAudioTap!
  private var remoteTap: EpAudioTap!
  private var file: AVAudioFile?
  private let format: AVAudioFormat
  private let queue = DispatchQueue(label: "ep.call.recorder")
  private var timer: DispatchSourceTimer?
  private var start = Date()
  private var framesWritten: Int64 = 0
  private var running = false

  init(url: URL, micEnabled: Bool) throws {
    self.url = url
    self.micEnabled = micEnabled
    guard let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.rate, channels: 1, interleaved: false) else {
      throw NSError(domain: "EpCallRecording", code: 1)
    }
    format = fmt
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    file = try AVAudioFile(
      forWriting: url,
      settings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: Self.rate,
        AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 64000,
      ],
      commonFormat: .pcmFormatFloat32,
      interleaved: false
    )
    micTap = EpAudioTap { [weak self] pcm in
      guard let self, self.running, self.micEnabled else { return }
      self.mic.push(pcm)
    }
    remoteTap = EpAudioTap { [weak self] pcm in
      guard let self, self.running else { return }
      self.remote.push(pcm)
    }
  }

  func begin() {
    start = Date()
    running = true
    let manager = AudioManager.sharedInstance()
    manager.capturePostProcessingAdapter.add(micTap)
    manager.renderPreProcessingAdapter.add(remoteTap)
    let t = DispatchSource.makeTimerSource(queue: queue)
    t.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(20))
    t.setEventHandler { [weak self] in self?.tick(flush: false) }
    timer = t
    t.resume()
  }

  private func tick(flush: Bool) {
    let elapsed = Date().timeIntervalSince(start) - Self.leadSeconds
    let due = Int64(elapsed * Self.rate)
    var left = flush ? Int(Self.leadSeconds * Self.rate) / Self.frame + 1 : Int.max
    while left > 0 {
      if flush {
        if mic.available == 0 && remote.available == 0 { break }
      } else if framesWritten + Int64(Self.frame) > due {
        break
      }
      left -= 1
      writeFrame()
    }
  }

  private func writeFrame() {
    let a = mic.pop(Self.frame)
    let b = remote.pop(Self.frame)
    guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Self.frame)),
          let dst = out.floatChannelData?[0] else { return }
    out.frameLength = AVAudioFrameCount(Self.frame)
    for i in 0..<Self.frame { dst[i] = max(-1, min(1, a[i] + b[i])) }
    do {
      try file?.write(from: out)
      framesWritten += Int64(Self.frame)
    } catch {
      NSLog("[EpCallRecording] write failed: \(error)")
    }
  }

  /// Dừng, đóng tệp. Trả (số byte, thời lượng ms).
  func finish() -> (Int64, Int64) {
    let manager = AudioManager.sharedInstance()
    manager.capturePostProcessingAdapter.remove(micTap)
    manager.renderPreProcessingAdapter.remove(remoteTap)
    timer?.cancel()
    timer = nil
    queue.sync {
      self.tick(flush: true)
      self.running = false
      self.file = nil // đóng tệp, ghi phần đuôi MP4
    }
    let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
    return (size, framesWritten * 1000 / Int64(Self.rate))
  }
}

final class EpCallRecorder {
  static let shared = EpCallRecorder()
  private var session: EpRecordingSession?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "capability":
      result("both")
    case "start":
      guard session == nil else {
        result(FlutterError(code: "busy", message: "đang ghi một bản khác.", details: nil))
        return
      }
      guard let path = args?["path"] as? String, !path.isEmpty else {
        result(FlutterError(code: "bad_args", message: "thiếu đường dẫn tệp.", details: nil))
        return
      }
      do {
        let s = try EpRecordingSession(url: URL(fileURLWithPath: path), micEnabled: args?["micOn"] as? Bool ?? true)
        s.begin()
        session = s
        result(nil)
      } catch {
        result(FlutterError(code: "start_failed", message: "không mở được bộ mã hoá âm thanh (\(error.localizedDescription)).", details: nil))
      }
    case "setMic":
      session?.micEnabled = args?["on"] as? Bool ?? false
      result(nil)
    case "stop":
      guard let s = session else {
        result(nil)
        return
      }
      session = nil
      DispatchQueue.global(qos: .userInitiated).async {
        let (bytes, durationMs) = s.finish()
        DispatchQueue.main.async {
          result(["path": s.url.path, "bytes": bytes, "durationMs": durationMs])
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
#else
/// Không nhập được flutter_webrtc/WebRTC: báo không hỗ trợ, nút ghi âm bị tắt.
final class EpCallRecorder {
  static let shared = EpCallRecorder()

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "capability":
      result("none")
    case "stop":
      result(nil)
    default:
      result(FlutterError(code: "unsupported", message: "máy này chưa hỗ trợ ghi âm cuộc gọi.", details: nil))
    }
  }
}
#endif

import WatchConnectivity

/// Cầu nối WatchConnectivity trên iPhone: nhận lệnh `checkIn` / `checkOut`
/// từ Apple Watch và chuyển thẳng vào Flutter `DevWatchBridge` (`ep_watch/dev_punch`).
final class EpWatchPunchBridge: NSObject, WCSessionDelegate {
  static let shared = EpWatchPunchBridge()
  private var channel: FlutterMethodChannel?

  func activate(channel: FlutterMethodChannel) {
    self.channel = channel
    guard WCSession.isSupported() else { return }
    let session = WCSession.default
    session.delegate = self
    session.activate()
  }

  func session(
    _ session: WCSession,
    activationDidCompleteWith activationState: WCSessionActivationState,
    error: Error?
  ) {}

  func sessionDidBecomeInactive(_ session: WCSession) {}

  func sessionDidDeactivate(_ session: WCSession) {
    session.activate()
  }

  func session(
    _ session: WCSession,
    didReceiveMessage message: [String: Any],
    replyHandler: @escaping ([String: Any]) -> Void
  ) {
    guard let action = message["action"] as? String,
          action == "checkIn" || action == "checkOut" else {
      replyHandler(["ok": false, "message": "Lệnh không hợp lệ."])
      return
    }
    DispatchQueue.main.async { [weak self] in
      guard let channel = self?.channel else {
        replyHandler(["ok": false, "message": "App iPhone chưa sẵn sàng."])
        return
      }
      channel.invokeMethod("punch", arguments: ["action": action]) { response in
        if let map = response as? [String: Any] {
          replyHandler(map)
        } else {
          replyHandler(["ok": false, "message": "Không nhận được phản hồi từ iPhone."])
        }
      }
    }
  }
}


/*
 Cuộc gọi đến khi iPhone đã tắt hẳn app (vuốt khỏi đa nhiệm): APNs VoIP (PushKit) đánh thức app, CallKit hiện màn hình cuộc
 gọi của hệ thống (như Zalo). Máy chủ gửi `call.incoming` qua VoIP tới máy có `voipToken` (xem `apns-voip.ts`); huỷ chuông vẫn
 đi FCM nền + sự kiện socket, cộng mốc hết giờ đổ chuông tự tắt ở đây.

 Luật của Apple: mỗi push VoIP PHẢI gọi `reportNewIncomingCall` ngay, nếu không iOS giết app và ngừng giao VoIP. Vì vậy phần
 này nằm ở native, không chờ Flutter: cuộc gọi hết hạn / đã kết thúc / app đang mở (đã có màn hình trong app) vẫn được báo rồi
 kết thúc ngay.

 Nghe / Từ chối / Kết thúc bấm trên CallKit được xếp vào hàng chờ (UserDefaults, sống qua lần khởi động) rồi báo Dart lấy về
 (`takePending`): Dart nhận cuộc gọi qua socket và vào phòng LiveKit như khi bấm thông báo. Dart báo lại `endCall` khi cuộc
 gọi kết thúc / bị huỷ / nhận ở máy khác để tắt màn hình CallKit. Engine Flutter chạy từ lúc khởi động (xem `AppDelegate`) nên
 bấm Nghe khi máy khoá thì Dart vào phòng ngay, CallKit giữ âm thanh. CHƯA BIÊN DỊCH THỬ TRÊN XCODE.
*/
final class EpVoipCall: NSObject, PKPushRegistryDelegate, CXProviderDelegate {
  static let shared = EpVoipCall()

  private struct Ringing {
    let callId: String
    let caller: String
    let expiresAtMs: Int64
    var answered: Bool
    var conversationId: String = ""
    var video: Bool = false
  }

  private static let pendingKey = "ep_voip_pending_actions"
  private static let tokenKey = "ep_voip_token"
  private static let endedKey = "ep_voip_ended_calls"
  /// Chuông mặc định khi gói thiếu `expiresAt` / `ringTimeoutMs`.
  private static let defaultRingMs: Int64 = 45_000

  private var registry: PKPushRegistry?
  private lazy var provider: CXProvider = {
    let config = CXProviderConfiguration()
    config.supportsVideo = true
    config.maximumCallGroups = 1
    config.maximumCallsPerCallGroup = 1
    config.supportedHandleTypes = [.generic]
    // Hiện cuộc gọi của app trong Nhật ký cuộc gọi (Điện thoại → Gần đây) như Zalo; bấm vào → gọi lại đúng hội thoại
    // (handle = id hội thoại, xem `callBackRequest`).
    config.includesCallsInRecents = true
    let provider = CXProvider(configuration: config)
    provider.setDelegate(self, queue: nil)
    return provider
  }()
  /// Bộ báo cho gói VoIP không cần đổ chuông (app đang mở, cuộc đã xong...): không ghi vào Nhật ký cuộc gọi.
  private lazy var staleProvider: CXProvider = {
    let config = CXProviderConfiguration()
    config.supportsVideo = true
    config.maximumCallGroups = 1
    config.maximumCallsPerCallGroup = 1
    config.supportedHandleTypes = [.generic]
    config.includesCallsInRecents = false
    return CXProvider(configuration: config)
  }()
  private var channel: FlutterMethodChannel?
  private var calls: [UUID: Ringing] = [:]
  private var uuidByCallId: [String: UUID] = [:]
  private var timers: [UUID: DispatchWorkItem] = [:]
  /// Cuộc gọi Dart đang ở trong (báo qua `setActiveCall`): gói VoIP của cuộc KHÁC đến lúc này là "máy bận" — báo CallKit rồi kết
  /// thúc ngay, không đổ chuông chồng lên cuộc đang gọi. Chỉ trong bộ nhớ: app khởi động lại thì rảnh.
  private var busyCallId: String?

  func start() {
    guard registry == nil else { return }
    _ = provider
    let registry = PKPushRegistry(queue: .main)
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
    self.registry = registry
  }

  func attach(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "ep_call/voip", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(nil) }
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "getToken":
        result(UserDefaults.standard.string(forKey: Self.tokenKey))
      case "takePending":
        let pending = UserDefaults.standard.array(forKey: Self.pendingKey) ?? []
        UserDefaults.standard.removeObject(forKey: Self.pendingKey)
        result(pending)
      case "endCall":
        let reason = args?["reason"] as? String
        DispatchQueue.main.async { self.endCall(callId: args?["callId"] as? String ?? "", reason: reason) }
        result(nil)
      case "ringingInApp":
        // Màn trong app đổ chuông: chỉ tắt CallKit khi app thật sự đang mở (engine chạy ở nền thì CallKit lo chuông).
        DispatchQueue.main.async {
          if UIApplication.shared.applicationState == .active {
            self.endCall(callId: args?["callId"] as? String ?? "", reason: "elsewhere")
          }
        }
        result(nil)
      case "appActive":
        result(UIApplication.shared.applicationState == .active)
      case "isAnswered":
        // Màn CallKit của cuộc này còn và đã bấm Nghe: Dart chỉ giao âm thanh cho CallKit khi đúng như vậy. Kênh chạy trên luồng
        // chính, cùng luồng với delegate của CXProvider (`setDelegate(queue: nil)`), nên đọc `calls` an toàn.
        let callId = args?["callId"] as? String ?? ""
        if let uuid = self.uuidByCallId[callId], self.calls[uuid]?.answered == true {
          result(true)
        } else {
          result(false)
        }
      case "apnsEnvironment":
        result(Self.apnsEnvironment())
      case "ringingCalls":
        // Các cuộc CallKit đang đổ chuông (chưa bấm Nghe): Dart hỏi máy chủ, cuộc đã kết thúc thì tắt (không đổ chuông "ma").
        let ringing: [String] = self.calls.values.filter { !$0.answered && !$0.callId.isEmpty }.map { $0.callId }
        result(ringing)
      case "setActiveCall":
        let id = (args?["callId"] as? String) ?? ""
        self.busyCallId = id.isEmpty ? nil : id
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  /// Môi trường APNs THẬT của bản đang cài, đọc từ hồ sơ ký `embedded.mobileprovision`: cài từ Xcode / hồ sơ development → "development"
  /// (token sandbox, kể cả khi build Release), Ad Hoc → "production". Bản TestFlight / App Store không có tệp này → "production".
  static func apnsEnvironment() -> String {
    #if targetEnvironment(simulator)
    return "development"
    #else
    guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
          let data = FileManager.default.contents(atPath: path),
          let text = String(data: data, encoding: .isoLatin1),
          let keyRange = text.range(of: "<key>aps-environment</key>"),
          let openTag = text.range(of: "<string>", range: keyRange.upperBound..<text.endIndex),
          let closeTag = text.range(of: "</string>", range: openTag.upperBound..<text.endIndex)
    else { return "production" }
    return text[openTag.upperBound..<closeTag.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
    #endif
  }

  // MARK: PushKit

  func pushRegistry(_ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType) {
    guard type == .voIP else { return }
    let token = credentials.token.map { String(format: "%02x", $0) }.joined()
    UserDefaults.standard.set(token, forKey: Self.tokenKey)
    channel?.invokeMethod("onToken", arguments: ["token": token])
  }

  func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
    guard type == .voIP else { return }
    UserDefaults.standard.removeObject(forKey: Self.tokenKey)
    channel?.invokeMethod("onToken", arguments: ["token": ""])
  }

  func pushRegistry(
    _ registry: PKPushRegistry,
    didReceiveIncomingPushWith payload: PKPushPayload,
    for type: PKPushType,
    completion: @escaping () -> Void
  ) {
    guard type == .voIP else { return completion() }
    let data = payload.dictionaryPayload
    let callId = (data["callId"] as? String) ?? ""
    let fromName = (data["fromName"] as? String) ?? ""
    let groupName = (data["groupName"] as? String) ?? ""
    let isVideo = ((data["media"] as? String) ?? "audio") == "video"
    let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
    let ringMs = Int64(truncating: (data["ringTimeoutMs"] as? NSNumber) ?? 0)
    let expiresAtMs = Self.parseIsoMs(data["expiresAt"] as? String)
      ?? nowMs + (ringMs > 0 ? ringMs : Self.defaultRingMs)

    let conversationId = (data["conversationId"] as? String) ?? ""
    let update = CXCallUpdate()
    // Handle = id hội thoại: mục trong Nhật ký cuộc gọi bấm lại sẽ mang id này về để gọi lại (thiếu thì dùng id cuộc gọi).
    update.remoteHandle = CXHandle(
      type: .generic,
      value: !conversationId.isEmpty ? conversationId : (callId.isEmpty ? UUID().uuidString : callId)
    )
    let caller = fromName.isEmpty ? "Có người" : fromName
    // Cuộc gọi NHÓM của ERP Connect (`connect.call.incoming` + `group: true`, đợt 23/12): "<người mời> · <tên nhóm | doanh nghiệp>".
    let connectGroup = (data["type"] as? String) == "connect.call.incoming" && ((data["group"] as? Bool) == true || (data["group"] as? String) == "true")
    let connectWhere = ((data["conversationTitle"] as? String) ?? "").isEmpty ? ((data["businessName"] as? String) ?? "") : ((data["conversationTitle"] as? String) ?? "")
    let label = connectGroup && !connectWhere.isEmpty ? connectWhere : groupName
    update.localizedCallerName = label.isEmpty ? caller : "\(caller) · \(label)"
    update.hasVideo = isVideo
    update.supportsHolding = false
    update.supportsGrouping = false
    update.supportsUngrouping = false
    update.supportsDTMF = false

    // Không cần đổ chuông nữa: gói hỏng, hết giờ, cuộc đã kết thúc trước đó, máy đang ở trong cuộc khác (bận), hay app đang mở
    // (màn trong app đã đổ chuông).
    let appActive = UIApplication.shared.applicationState == .active
    let expired = callId.isEmpty || expiresAtMs <= nowMs || wasEnded(callId)
    let busy = busyCallId != nil && busyCallId != callId
    let partner = Self.isPartnerConnectCall(data)
    let stale = expired
      || busy
      || partner
      || calls.values.contains(where: { $0.callId == callId })
      || appActive

    if stale {
      // Vẫn PHẢI báo CallKit (luật PushKit) nhưng qua bộ báo riêng không ghi Nhật ký cuộc gọi, với UUID riêng (không đụng cuộc
      // đang đổ chuông cùng id): cuộc đang đổ chuông trong app không hiện thành "cuộc gọi nhỡ" trong ứng dụng Điện thoại.
      let staleId = UUID()
      staleProvider.reportNewIncomingCall(with: staleId, update: update) { [weak self] _ in
        defer { completion() }
        self?.staleProvider.reportCall(with: staleId, endedAt: nil, reason: .remoteEnded)
      }
      // App đang mở: màn trong app đổ chuông — báo Dart nhặt cuộc này NGAY (socket có thể đang đứt, không có `call.incoming`).
      if appActive && !expired && !busy && !partner {
        let payload: [String: Any] = ["callId": callId, "callKit": false]
        channel?.invokeMethod("onIncomingPush", arguments: payload)
      }
      return
    }

    let uuid = uuidFor(callId)
    provider.reportNewIncomingCall(with: uuid, update: update) { [weak self] error in
      defer { completion() }
      guard let self = self else { return }
      if error != nil {
        self.forget(uuid)
        return
      }
      self.calls[uuid] = Ringing(
        callId: callId,
        caller: caller,
        expiresAtMs: expiresAtMs,
        answered: false,
        conversationId: conversationId,
        video: isVideo
      )
      self.scheduleTimeout(uuid, afterMs: expiresAtMs - nowMs)
      // Dart đang chạy (app ở nền, chưa bị tắt): báo để nó nhặt cuộc này (khởi động trước trong lúc đổ chuông) và hỏi máy chủ —
      // gói VoIP đến muộn của cuộc đã kết thúc thì tắt ngay, không đổ chuông "ma". App đã tắt hẳn thì Dart tự làm lúc khởi động.
      // Kênh Flutter chỉ được gọi trên luồng chính (khối hoàn tất của CallKit không hứa chạy trên luồng nào).
      let payload: [String: Any] = ["callId": callId, "callKit": true]
      DispatchQueue.main.async {
        self.channel?.invokeMethod("onIncomingPush", arguments: payload)
      }
    }
  }

  // MARK: CallKit

  func providerDidReset(_ provider: CXProvider) {
    timers.values.forEach { $0.cancel() }
    timers.removeAll()
    calls.removeAll()
    uuidByCallId.removeAll()
  }

  func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
    guard var call = calls[action.callUUID] else { return action.fail() }
    call.answered = true
    calls[action.callUUID] = call
    cancelTimeout(action.callUUID)
    // Âm thanh TRƯỚC khi fulfill: CallKit bật phiên âm thanh ngay sau fulfill theo đúng category đã đặt (playAndRecord +
    // voiceChat), và động cơ âm thanh WebRTC bị khoá tới `didActivate` — tránh "bắt máy mà không nghe tiếng" do WebRTC tự bật
    // phiên lúc app còn ở nền (bị iOS từ chối) hoặc tranh với CallKit.
    Self.prepareCallAudio(sessionActive: audioActive)
    action.fulfill()
    deliver(action: "accept", call: call)
  }

  func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
    let call = calls[action.callUUID]
    cancelTimeout(action.callUUID)
    forget(action.callUUID)
    action.fulfill()
    guard let call = call else { return }
    rememberEnded(call.callId)
    deliver(action: call.answered ? "end" : "decline", call: call)
  }

  func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
    action.fulfill()
    // Nút tắt tiếng trên màn hình CallKit / tai nghe: báo Dart bật/tắt micro thật.
    if let call = calls[action.callUUID], call.answered {
      deliver(action: action.isMuted ? "mute" : "unmute", call: call)
    }
  }

  func provider(_ provider: CXProvider, perform action: CXSetHeldCallAction) {
    action.fulfill()
  }

  /// CallKit đã bật phiên âm thanh của cuộc gọi (sau `didActivate`, tới `didDeactivate`).
  private var audioActive = false

  /// Mở/khoá động cơ âm thanh có thể dừng/chạy audio unit (tốn vài chục ms): làm trên một hàng đợi TUẦN TỰ ngoài luồng chính
  /// để giữ đúng thứ tự khoá → mở → khoá.
  private static let engineQueue = DispatchQueue(label: "ep.voip.audio-engine")

  private static func setEngine(available: Bool) {
    #if canImport(livekit_client)
    engineQueue.async {
      LiveKitPlugin.setEngineAvailability(isInputAvailable: available, isOutputAvailable: available)
    }
    #endif
  }

  // CallKit bật / tắt phiên âm thanh của cuộc gọi: báo WebRTC rồi MỞ khoá động cơ âm thanh của LiveKit (Dart đặt chế độ
  // `externalCallSystem` cho cuộc nhận từ CallKit nên LiveKit không tự bật/tắt phiên). Micro và loa chạy cả khi máy khoá.
  func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
    audioActive = true
    #if canImport(WebRTC)
    RTCAudioSession.sharedInstance().audioSessionDidActivate(audioSession)
    #endif
    Self.setEngine(available: true)
  }

  func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
    audioActive = false
    // Còn cuộc gọi CallKit (bị cuộc gọi thường chen ngang): khoá động cơ tới lần `didActivate` sau. Hết cuộc thì để Dart trả
    // phiên về chế độ tự quản (cuộc gọi trong app sau không bị khoá).
    if calls.values.contains(where: { $0.answered }) {
      Self.setEngine(available: false)
    }
    #if canImport(WebRTC)
    RTCAudioSession.sharedInstance().audioSessionDidDeactivate(audioSession)
    #endif
  }

  /// Đặt category cho cuộc gọi thoại (không tự bật phiên — CallKit bật) và khoá động cơ âm thanh tới `didActivate`.
  private static func prepareCallAudio(sessionActive: Bool) {
    #if canImport(WebRTC)
    // Bản sao (không sửa cấu hình dùng chung `webRTC()`); `setConfiguration(_:)` chỉ cấu hình, KHÔNG bật phiên.
    let config = RTCAudioSessionConfiguration()
    config.category = AVAudioSession.Category.playAndRecord.rawValue
    config.categoryOptions = [.allowBluetooth]
    config.mode = AVAudioSession.Mode.voiceChat.rawValue
    let rtc = RTCAudioSession.sharedInstance()
    rtc.lockForConfiguration()
    do {
      try rtc.setConfiguration(config)
    } catch {
      NSLog("[EpVoipCall] audio configuration failed: \(error)")
    }
    rtc.unlockForConfiguration()
    #else
    try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth])
    #endif
    if !sessionActive {
      // Engine chưa tạo (app vừa được đánh thức) thì giá trị được giữ và áp khi plugin LiveKit đăng ký.
      setEngine(available: false)
    }
  }

  // MARK: Gọi lại từ Nhật ký cuộc gọi

  /// Bấm một cuộc gọi của app trong Nhật ký cuộc gọi của iPhone (`INStartCallIntent`): giao Dart gọi lại đúng hội thoại.
  /// Trả `true` nếu đã xử lý.
  @discardableResult
  func handleUserActivity(_ activity: NSUserActivity) -> Bool {
    guard let request = Self.callBackRequest(from: activity) else { return false }
    var pending = UserDefaults.standard.array(forKey: Self.pendingKey) as? [[String: Any]] ?? []
    pending.append([
      "callId": "",
      "action": "callback",
      "conversationId": request.conversationId,
      "video": request.video,
      "caller": request.caller,
      "atMs": NSNumber(value: Int64(Date().timeIntervalSince1970 * 1000)),
    ])
    UserDefaults.standard.set(Array(pending.suffix(10)), forKey: Self.pendingKey)
    channel?.invokeMethod("onPending", arguments: nil)
    return true
  }

  private static func callBackRequest(from activity: NSUserActivity) -> (conversationId: String, video: Bool, caller: String)? {
    guard let intent = activity.interaction?.intent as? INStartCallIntent,
          let person = intent.contacts?.first,
          let handle = person.personHandle?.value,
          !handle.isEmpty
    else { return nil }
    return (handle, intent.callCapability == .videoCall, person.displayName)
  }

  // MARK: Nội bộ

  /// Dart báo cuộc gọi đã kết thúc / bị huỷ / được xử lý ở nơi khác: tắt màn CallKit (không phát lại hành động về Dart).
  /// [reason] từ Dart: `missed` (người gọi huỷ / hết giờ → Nhật ký ghi "nhỡ"), `ended` (cuộc đã kết thúc thật), `null` (máy này
  /// rời cuộc) — các lý do này tắt màn CallKit kể cả cuộc đã bấm Nghe.
  /// `cancel` (gói push "tắt chuông": máy chủ gửi cho MỌI máy của người vừa nhận, kể cả chính máy đã nhận) và `elsewhere` (đã
  /// nhận/từ chối ở máy khác, hoặc màn trong app đang đổ chuông) CHỈ để tắt chuông: cuộc máy này đã bấm Nghe thì GIỮ NGUYÊN —
  /// kết thúc nó là cắt tiếng giữa cuộc (iOS tắt phiên âm thanh rồi cho app ngủ, đứt cả socket lẫn phòng LiveKit: "bấm nghe
  /// xong bị out, mất kết nối").
  /// `answered_elsewhere` (máy chủ báo cuộc đã được nhận / đang diễn ra trên THIẾT BỊ KHÁC của chính mình — máy này bấm Nghe sau
  /// nên nhận 409, hoặc bị LiveKit đẩy ra vì cùng danh tính): tắt cả cuộc máy này đã bấm Nghe, lý do "trả lời ở nơi khác".
  private func endCall(callId: String, reason: String? = nil) {
    guard !callId.isEmpty else { return }
    if let uuid = uuidByCallId[callId], calls[uuid]?.answered == true, reason == "cancel" || reason == "elsewhere" {
      return
    }
    rememberEnded(callId)
    guard let uuid = uuidByCallId[callId] else { return }
    let answered = calls[uuid]?.answered ?? false
    cancelTimeout(uuid)
    forget(uuid)
    let ended: CXCallEndedReason
    if reason == "answered_elsewhere" {
      ended = .answeredElsewhere
    } else if answered || reason == "ended" {
      ended = .remoteEnded
    } else if reason == "missed" {
      ended = .unanswered
    } else {
      ended = .answeredElsewhere
    }
    provider.reportCall(with: uuid, endedAt: Date(), reason: ended)
  }

  private func scheduleTimeout(_ uuid: UUID, afterMs: Int64) {
    cancelTimeout(uuid)
    let work = DispatchWorkItem { [weak self] in
      guard let self = self, let call = self.calls[uuid], !call.answered else { return }
      self.rememberEnded(call.callId)
      self.forget(uuid)
      self.provider.reportCall(with: uuid, endedAt: Date(), reason: .unanswered)
    }
    timers[uuid] = work
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(max(afterMs, 1_000))), execute: work)
  }

  private func cancelTimeout(_ uuid: UUID) {
    timers.removeValue(forKey: uuid)?.cancel()
  }

  private func uuidFor(_ callId: String) -> UUID {
    if let existing = uuidByCallId[callId] { return existing }
    let uuid = UUID(uuidString: callId) ?? UUID()
    if !callId.isEmpty { uuidByCallId[callId] = uuid }
    return uuid
  }

  private func forget(_ uuid: UUID) {
    if let call = calls.removeValue(forKey: uuid) {
      uuidByCallId.removeValue(forKey: call.callId)
    } else if let key = uuidByCallId.first(where: { $0.value == uuid })?.key {
      uuidByCallId.removeValue(forKey: key)
    }
  }

  /// Xếp hành động vào hàng chờ bền rồi báo Dart (nếu engine đang chạy) lấy về. Engine chưa chạy thì Dart lấy lúc khởi động.
  private func deliver(action: String, call: Ringing) {
    var pending = UserDefaults.standard.array(forKey: Self.pendingKey) as? [[String: Any]] ?? []
    pending.append([
      "callId": call.callId,
      "action": action,
      "caller": call.caller,
      "expiresAtMs": NSNumber(value: call.expiresAtMs),
      "atMs": NSNumber(value: Int64(Date().timeIntervalSince1970 * 1000)),
    ])
    UserDefaults.standard.set(Array(pending.suffix(10)), forKey: Self.pendingKey)
    channel?.invokeMethod("onPending", arguments: nil)
  }

  /// Nhớ các cuộc đã kết thúc trong 10 phút: gói VoIP đến muộn của cuộc đó không đổ chuông lại.
  private func rememberEnded(_ callId: String) {
    guard !callId.isEmpty else { return }
    let nowMs = Date().timeIntervalSince1970 * 1000
    var ended = (UserDefaults.standard.dictionary(forKey: Self.endedKey) as? [String: Double]) ?? [:]
    ended = ended.filter { nowMs - $0.value < 600_000 }
    ended[callId] = nowMs
    UserDefaults.standard.set(ended, forKey: Self.endedKey)
  }

  private func wasEnded(_ callId: String) -> Bool {
    guard let ended = UserDefaults.standard.dictionary(forKey: Self.endedKey) as? [String: Double],
          let at = ended[callId] else { return false }
    return Date().timeIntervalSince1970 * 1000 - at < 600_000
  }

  /// Cuộc gọi phía khách (`connect.call.incoming`) của doanh nghiệp mình là KHÁCH bằng tài khoản ERP (cầu nối `partner/<mã-dn>`; Dart ghi danh
  /// sách `connect_partner_call_tenants_v1` vào UserDefaults với tiền tố `flutter.`): app nhận chuông này qua FCM (bấm thông báo mở màn nghe). Máy chủ không gửi
  /// VoIP cho thiết bị đăng ký qua cầu nối (không có token VoIP); nếu vẫn tới (đăng ký khách cũ cùng máy) thì PushKit buộc báo CallKit, nên báo rồi
  /// kết thúc ngay như cuộc "cũ", không để màn nghe máy chờ bấm Nghe vô ích.
  private static func isPartnerConnectCall(_ data: [AnyHashable: Any]) -> Bool {
    guard (data["type"] as? String) == "connect.call.incoming" else { return false }
    let code = ((data["tenantCode"] as? String) ?? "").lowercased()
    guard !code.isEmpty,
      let raw = UserDefaults.standard.string(forKey: "flutter.connect_partner_call_tenants_v1"),
      let json = raw.data(using: .utf8),
      let object = try? JSONSerialization.jsonObject(with: json, options: []),
      let tenants = object as? [String: Any]
    else { return false }
    return tenants[code] != nil
  }

  private static func parseIsoMs(_ value: String?) -> Int64? {
    guard let value = value, !value.isEmpty else { return nil }
    let withFraction = ISO8601DateFormatter()
    withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plain = ISO8601DateFormatter()
    guard let date = withFraction.date(from: value) ?? plain.date(from: value) else { return nil }
    return Int64(date.timeIntervalSince1970 * 1000)
  }
}

/// Nhận gói chia sẻ do Share Extension để trong App Group (`group.com.savina.enterprise.platform`) và chuyển sang Flutter qua
/// kênh `ep_share/incoming` (hợp đồng 1:1 với Android). Hàng đợi `incoming_share/pending_shares/*.json` (mỗi lần chia sẻ một
/// tệp, xem `ShareViewController.swift`): đọc hết, xoá, GỘP thành một gói (Dart chỉ giữ một gói chờ, gửi rời thì gói trước bị đè).
///  - Chỉ đẩy `onIncomingShare` khi Dart đã gắn handler (đã gọi `consumeInitialShare`), nếu không gói rơi mất.
///  - Không giao khi app đang chạy nền (vd PushKit đánh thức cho cuộc gọi): để tới khi màn hình hiện (`sceneDidBecomeActive`).
///  - Là `FlutterSceneLifeCycleDelegate`: báo "đã xử lý" URL `savinaerp://share-incoming` lúc mở app nguội để Flutter KHÔNG
///    chuyển nó sang deep link (`FlutterDeepLinkingEnabled`); lúc app đang chạy `SceneDelegate` đã lọc URL này trước `super`.
final class EpIncomingShareBridge: NSObject, FlutterSceneLifeCycleDelegate {
  static let shared = EpIncomingShareBridge()
  private static let appGroupId = "group.com.savina.enterprise.platform"
  private static let maxAge: TimeInterval = 2 * 60 * 60

  private var channel: FlutterMethodChannel?
  /// Dart đã gắn handler `onIncomingShare` (Dart gắn handler rồi mới gọi `consumeInitialShare`).
  private var dartReady = false
  /// Gói đã lấy khỏi đĩa nhưng Dart chưa nhận (vd vừa hot restart): trả ở lần `consumeInitialShare` kế tiếp.
  private var stash: [String: Any]?

  private override init() {
    super.init()
  }

  func attach(registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "ep_share/incoming", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      switch call.method {
      case "consumeInitialShare":
        self.dartReady = true
        if UIApplication.shared.applicationState == .background {
          // Bị đánh thức ở nền: giữ trên đĩa, giao khi màn hình hiện.
          result(nil)
        } else {
          result(self.drainAll())
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    channel = ch
    registrar.addSceneDelegate(self)
  }

  static func isShareUrl(_ url: URL) -> Bool {
    return url.scheme?.lowercased() == "savinaerp" && url.host?.lowercased() == "share-incoming"
  }

  /// Trả `true` nếu URL là `savinaerp://share-incoming` (đã xử lý ở đây, không chuyển tiếp sang deep link).
  func handleIncomingUrl(_ url: URL) -> Bool {
    guard Self.isShareUrl(url) else { return false }
    deliverPendingIfAny()
    return true
  }

  func deliverPendingIfAny() {
    guard let channel, dartReady, UIApplication.shared.applicationState != .background else { return }
    guard let payload = drainAll() else { return }
    channel.invokeMethod("onIncomingShare", arguments: payload) { [weak self] result in
      guard let self else { return }
      if let obj = result as? NSObject, obj === FlutterMethodNotImplemented {
        self.stash = EpIncomingShareBridge.merge([self.stash, payload].compactMap { $0 })
      }
    }
  }

  // MARK: FlutterSceneLifeCycleDelegate

  /// Mở app nguội bằng URL chia sẻ: trả YES để Flutter bỏ qua deep link của lần kết nối này (gói được giao qua kênh riêng).
  @objc(scene:willConnectToSession:options:)
  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    guard let options = connectionOptions else { return false }
    return options.urlContexts.contains { EpIncomingShareBridge.isShareUrl($0.url) }
  }

  /// Dự phòng: `SceneDelegate` đã lọc URL chia sẻ trước `super`, nên ở đây bình thường không còn URL chia sẻ nào.
  @objc(scene:openURLContexts:)
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    return URLContexts.contains { EpIncomingShareBridge.isShareUrl($0.url) }
  }

  // MARK: Hàng đợi trên đĩa

  private func drainAll() -> [String: Any]? {
    var payloads: [[String: Any]] = []
    if let stash {
      payloads.append(stash)
      self.stash = nil
    }
    payloads.append(contentsOf: readQueue())
    return EpIncomingShareBridge.merge(payloads)
  }

  /// Đọc rồi xoá mọi gói trong hàng đợi (cũ trước); mục quá 2 giờ bị bỏ. Đọc cả `pending_share.json` kiểu cũ nếu còn.
  private func readQueue() -> [[String: Any]] {
    let fm = FileManager.default
    guard let container = fm.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupId) else { return [] }
    let root = container.appendingPathComponent("incoming_share", isDirectory: true)
    var urls: [URL] = []
    let legacy = root.appendingPathComponent("pending_share.json")
    if fm.fileExists(atPath: legacy.path) { urls.append(legacy) }
    let queueDir = root.appendingPathComponent("pending_shares", isDirectory: true)
    let keys: Set<URLResourceKey> = [.contentModificationDateKey]
    let entries = ((try? fm.contentsOfDirectory(at: queueDir, includingPropertiesForKeys: Array(keys))) ?? [])
      .filter { $0.pathExtension == "json" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
    urls.append(contentsOf: entries)

    let cutoff = Date().addingTimeInterval(-Self.maxAge)
    var result: [[String: Any]] = []
    for url in urls {
      defer { try? fm.removeItem(at: url) }
      if let date = (try? url.resourceValues(forKeys: keys))?.contentModificationDate, date < cutoff { continue }
      guard let data = try? Data(contentsOf: url),
            let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
        continue
      }
      result.append(EpIncomingShareBridge.normalize(obj))
    }
    return result
  }

  /// Tệp không còn trên đĩa (bị dọn) thì báo `error: "missing"` với `path` rỗng thay vì đưa Dart một đường dẫn chết.
  private static func normalize(_ obj: [String: Any]) -> [String: Any] {
    var out = obj
    if let files = obj["files"] as? [[String: Any]] {
      out["files"] = files.map { file -> [String: Any] in
        var entry = file
        if let path = file["path"] as? String, !path.isEmpty, !FileManager.default.fileExists(atPath: path) {
          entry["path"] = ""
          if ((file["error"] as? String) ?? "").isEmpty { entry["error"] = "missing" }
        }
        return entry
      }
    }
    return out
  }

  /// Gộp nhiều gói thành một; `id` của gói gộp là các id nối bằng dấu phẩy.
  static func merge(_ payloads: [[String: Any]]) -> [String: Any]? {
    var files: [Any] = []
    var texts: [String] = []
    var ids: [String] = []
    var subject = ""
    for payload in payloads {
      if let list = payload["files"] as? [Any] { files.append(contentsOf: list) }
      if let text = (payload["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
         !text.isEmpty, !texts.contains(text) {
        texts.append(text)
      }
      if subject.isEmpty, let value = (payload["subject"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) {
        subject = value
      }
      if let id = payload["id"] as? String, !id.isEmpty { ids.append(id) }
    }
    if files.isEmpty && texts.isEmpty { return nil }
    return ["id": ids.joined(separator: ","), "files": files, "text": texts.joined(separator: "\n"), "subject": subject]
  }
}
