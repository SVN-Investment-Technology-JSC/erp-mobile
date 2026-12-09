import Combine
import Foundation
import WatchConnectivity
import WatchKit

final class WatchPunchSession: NSObject, ObservableObject, WCSessionDelegate {
  @Published var isSending: Bool = false
  @Published var statusText: String = ""
  @Published var isError: Bool = false

  override init() {
    super.init()
    if WCSession.isSupported() {
      let session = WCSession.default
      session.delegate = self
      session.activate()
    }
  }

  func sendPunch(_ action: String) {
    guard !isSending else { return }
    guard WCSession.isSupported() else {
      setStatus("Không hỗ trợ kết nối iPhone", error: true)
      return
    }
    let session = WCSession.default
    if session.activationState != .activated {
      session.activate()
    }
    guard session.isReachable else {
      WKInterfaceDevice.current().play(.failure)
      setStatus("Hãy mở app Savina trên iPhone", error: true)
      return
    }

    DispatchQueue.main.async {
      self.isSending = true
      self.isError = false
      self.statusText = action == "checkIn" ? "Đang chấm vào..." : "Đang chấm ra..."
    }

    session.sendMessage(
      ["action": action],
      replyHandler: { [weak self] reply in
        let ok = reply["ok"] as? Bool ?? false
        let msg = reply["message"] as? String ?? (ok ? "Thành công" : "Thất bại")
        WKInterfaceDevice.current().play(ok ? .success : .failure)
        DispatchQueue.main.async {
          self?.isSending = false
          self?.isError = !ok
          self?.statusText = msg
        }
      },
      errorHandler: { [weak self] error in
        WKInterfaceDevice.current().play(.failure)
        DispatchQueue.main.async {
          self?.isSending = false
          self?.isError = true
          self?.statusText = "Lỗi kết nối: \(error.localizedDescription)"
        }
      }
    )
  }

  private func setStatus(_ text: String, error: Bool) {
    DispatchQueue.main.async {
      self.statusText = text
      self.isError = error
    }
  }

  func session(
    _ session: WCSession,
    activationDidCompleteWith activationState: WCSessionActivationState,
    error: Error?
  ) {}
}
