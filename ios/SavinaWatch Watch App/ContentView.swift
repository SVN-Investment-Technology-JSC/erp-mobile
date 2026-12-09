import SwiftUI

struct ContentView: View {
  @StateObject private var session = WatchPunchSession()

  private static let timeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss"
    return f
  }()

  private static let dateFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "dd/MM/yyyy"
    return f
  }()

  var body: some View {
    VStack(spacing: 10) {
      // Thời gian thực trên Apple Watch
      TimelineView(.periodic(from: .now, by: 1)) { context in
        VStack(spacing: 2) {
          Text(Self.timeFormatter.string(from: context.date))
            .font(.system(size: 26, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundColor(.white)
          Text(Self.dateFormatter.string(from: context.date))
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(.gray)
        }
      }

      // 2 nút hình tròn: Chấm công vào (Xanh lá) & Chấm công ra (Đỏ)
      HStack(spacing: 14) {
        punchCircleButton(
          title: "Vào",
          icon: "arrow.right.circle.fill",
          color: Color(red: 0.09, green: 0.64, blue: 0.29),
          action: "checkIn"
        )
        punchCircleButton(
          title: "Ra",
          icon: "arrow.left.circle.fill",
          color: Color(red: 0.86, green: 0.15, blue: 0.15),
          action: "checkOut"
        )
      }
      .disabled(session.isSending)

      // Trạng thái phản hồi từ iPhone
      if !session.statusText.isEmpty {
        Text(session.statusText)
          .font(.system(size: 11, weight: .semibold))
          .foregroundColor(session.isError ? .red : .green)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .padding(.horizontal, 4)
      }
    }
    .padding(.vertical, 6)
  }

  private func punchCircleButton(
    title: String,
    icon: String,
    color: Color,
    action: String
  ) -> some View {
    Button {
      session.sendPunch(action)
    } label: {
      VStack(spacing: 3) {
        if session.isSending {
          ProgressView()
            .tint(.white)
        } else {
          Image(systemName: icon)
            .font(.system(size: 20, weight: .semibold))
        }
        Text(title)
          .font(.system(size: 13, weight: .bold))
      }
      .foregroundColor(.white)
      .frame(width: 72, height: 72)
      .background(Circle().fill(color))
      .opacity(session.isSending ? 0.65 : 1.0)
    }
    .buttonStyle(.plain)
  }
}
