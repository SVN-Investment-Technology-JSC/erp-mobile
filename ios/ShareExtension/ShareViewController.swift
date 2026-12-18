import UIKit
import UniformTypeIdentifiers

/// Share Extension cho iOS: nhận tệp / ảnh / video / liên kết / văn bản từ bảng Chia sẻ của iOS (Zalo, Files, Mail, Photos...),
/// sao chép vào App Group container chung rồi mở app chính qua `savinaerp://share-incoming`.
final class ShareViewController: UIViewController {
  private static let appGroupId = "group.com.savina.enterprise.platform"
  private static let hostUrlString = "savinaerp://share-incoming"

  private var didStart = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor.black.withAlphaComponent(0.25)

    let card = UIView()
    card.backgroundColor = .systemBackground
    card.layer.cornerRadius = 16
    card.translatesAutoresizingMaskIntoConstraints = false

    let spinner = UIActivityIndicatorView(style: .medium)
    spinner.startAnimating()
    spinner.translatesAutoresizingMaskIntoConstraints = false

    let label = UILabel()
    label.text = "Đang chuyển sang SVN ERP..."
    label.font = .systemFont(ofSize: 15, weight: .semibold)
    label.textColor = .label
    label.translatesAutoresizingMaskIntoConstraints = false

    card.addSubview(spinner)
    card.addSubview(label)
    view.addSubview(card)

    NSLayoutConstraint.activate([
      card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      spinner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
      spinner.centerYAnchor.constraint(equalTo: card.centerYAnchor),
      label.leadingAnchor.constraint(equalTo: spinner.trailingAnchor, constant: 12),
      label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
      label.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
      label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
    ])
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !didStart else { return }
    didStart = true
    processIncomingItems()
  }

  private func processIncomingItems() {
    guard let containerUrl = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupId) else {
      finishExtension()
      return
    }
    let shareDir = containerUrl.appendingPathComponent("incoming_share", isDirectory: true)
    try? FileManager.default.createDirectory(at: shareDir, withIntermediateDirectories: true)
    cleanupOldFiles(in: shareDir)

    let extensionItems = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
    let group = DispatchGroup()
    let lock = NSLock()
    var sharedFiles: [[String: Any]] = []
    var textParts: [String] = []
    var subject = ""

    func appendFile(_ entry: [String: Any]?) {
      guard let entry else { return }
      lock.lock()
      sharedFiles.append(entry)
      lock.unlock()
    }

    func appendText(_ text: String?) {
      guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return }
      lock.lock()
      textParts.append(trimmed)
      lock.unlock()
    }

    for item in extensionItems {
      if subject.isEmpty, let title = item.attributedTitle?.string.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
        subject = title
      }
      for provider in item.attachments ?? [] {
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
          // Quan trọng: với `public.file-url`, BẮT BUỘC dùng `loadItem` để lấy URL thật của file gốc;
          // KHÔNG gọi `loadFileRepresentation(forTypeIdentifier: public.file-url)` vì iOS sẽ tạo file tạm tên "file URL" chỉ chứa chuỗi đường dẫn.
          group.enter()
          provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
            if let url = self.extractUrl(from: data),
               let entry = self.copyFile(from: url, to: shareDir, suggestedName: provider.suggestedName, fallbackMime: nil) {
              appendFile(entry)
              group.leave()
              return
            }
            if let fallbackType = self.preferredBinaryTypeId(provider) {
              self.loadFileOrFallback(provider: provider, typeId: fallbackType, shareDir: shareDir, fallbackMime: nil) { entry in
                appendFile(entry)
                group.leave()
              }
            } else {
              group.leave()
            }
          }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
          group.enter()
          loadFileOrFallback(provider: provider, typeId: UTType.movie.identifier, shareDir: shareDir, fallbackMime: "video/mp4") { entry in
            appendFile(entry)
            group.leave()
          }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
          group.enter()
          provider.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil) { data, _ in
            var entry: [String: Any]?
            if let url = self.extractUrl(from: data) {
              entry = self.copyFile(from: url, to: shareDir, suggestedName: provider.suggestedName, fallbackMime: "image/jpeg")
            } else if let image = data as? UIImage, let jpeg = image.jpegData(compressionQuality: 0.88) {
              let base = self.cleanSuggestedName(provider.suggestedName, defaultExt: "jpg")
              entry = self.saveData(jpeg, name: base, mimeType: "image/jpeg", to: shareDir)
            } else if let rawData = data as? Data {
              let base = self.cleanSuggestedName(provider.suggestedName, defaultExt: "jpg")
              entry = self.saveData(rawData, name: base, mimeType: "image/jpeg", to: shareDir)
            }
            if entry != nil {
              appendFile(entry)
              group.leave()
            } else {
              provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                if let url {
                  appendFile(self.copyFile(from: url, to: shareDir, suggestedName: provider.suggestedName, fallbackMime: "image/jpeg"))
                }
                group.leave()
              }
            }
          }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
          group.enter()
          provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { data, _ in
            defer { group.leave() }
            if let url = self.extractUrl(from: data) {
              if url.isFileURL {
                appendFile(self.copyFile(from: url, to: shareDir, suggestedName: provider.suggestedName, fallbackMime: nil))
              } else {
                appendText(url.absoluteString)
              }
            }
          }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) && !hasBinaryFileType(provider) {
          group.enter()
          provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { data, _ in
            defer { group.leave() }
            if let text = data as? String {
              appendText(text)
            } else if let raw = data as? Data, let text = String(data: raw, encoding: .utf8) {
              appendText(text)
            }
          }
        } else if let fileTypeId = preferredBinaryTypeId(provider) {
          // Nhiều app (như Zalo, Word, PDF Viewer) chia sẻ tệp theo UTI riêng (pdf, docx, xlsx, public.data...) thay vì public.file-url.
          group.enter()
          loadFileOrFallback(provider: provider, typeId: fileTypeId, shareDir: shareDir, fallbackMime: nil) { entry in
            appendFile(entry)
            group.leave()
          }
        }
      }
    }

    group.notify(queue: .main) {
      let combinedText = textParts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
      if !sharedFiles.isEmpty || !combinedText.isEmpty {
        let manifest: [String: Any] = [
          "files": sharedFiles,
          "text": combinedText,
          "subject": subject,
        ]
        if let jsonData = try? JSONSerialization.data(withJSONObject: manifest, options: []) {
          let manifestUrl = shareDir.appendingPathComponent("pending_share.json")
          try? jsonData.write(to: manifestUrl, options: .atomic)
        }
        self.openHostApp()
      }
      self.finishExtension()
    }
  }

  /// Tải tệp bằng `loadFileRepresentation` (chuẩn nhất cho Zalo/Files/Mail — phải copy đồng bộ trong callback),
  /// fallback sang `loadItem` nếu app nguồn chỉ cung cấp URL hoặc Data.
  private func loadFileOrFallback(
    provider: NSItemProvider,
    typeId: String,
    shareDir: URL,
    fallbackMime: String?,
    completion: @escaping ([String: Any]?) -> Void
  ) {
    provider.loadFileRepresentation(forTypeIdentifier: typeId) { url, _ in
      if let url, let entry = self.copyFile(from: url, to: shareDir, suggestedName: provider.suggestedName, fallbackMime: fallbackMime) {
        completion(entry)
        return
      }
      provider.loadItem(forTypeIdentifier: typeId, options: nil) { data, _ in
        if let url = self.extractUrl(from: data),
           let entry = self.copyFile(from: url, to: shareDir, suggestedName: provider.suggestedName, fallbackMime: fallbackMime) {
          completion(entry)
          return
        }
        if let rawData = data as? Data, !rawData.isEmpty {
          let ext = UTType(typeId)?.preferredFilenameExtension ?? "bin"
          let name = self.cleanSuggestedName(provider.suggestedName, defaultExt: ext)
          let mime = UTType(typeId)?.preferredMIMEType ?? fallbackMime ?? "application/octet-stream"
          completion(self.saveData(rawData, name: name, mimeType: mime, to: shareDir))
          return
        }
        completion(nil)
      }
    }
  }

  private func hasBinaryFileType(_ provider: NSItemProvider) -> Bool {
    return preferredBinaryTypeId(provider) != nil
  }

  private func preferredBinaryTypeId(_ provider: NSItemProvider) -> String? {
    for id in provider.registeredTypeIdentifiers {
      if id == UTType.plainText.identifier ||
          id == UTType.utf8PlainText.identifier ||
          id == UTType.url.identifier ||
          id == UTType.fileURL.identifier ||
          id == UTType.data.identifier {
        continue
      }
      if let ut = UTType(id), ut.conforms(to: .data) || ut.conforms(to: .content) || ut.conforms(to: .item) {
        return id
      }
    }
    if !provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) &&
        provider.hasItemConformingToTypeIdentifier(UTType.data.identifier) {
      return UTType.data.identifier
    }
    return nil
  }

  private func extractUrl(from data: Any?) -> URL? {
    if let url = data as? URL { return url }
    if let raw = data as? Data {
      if let url = URL(dataRepresentation: raw, relativeTo: nil) { return url }
      if let str = String(data: raw, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
         let url = URL(string: str) {
        return url
      }
    }
    if let str = data as? String, let url = URL(string: str.trimmingCharacters(in: .whitespacesAndNewlines)) {
      return url
    }
    return nil
  }

  private func cleanSuggestedName(_ suggested: String?, defaultExt: String) -> String {
    let trimmed = suggested?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !trimmed.isEmpty {
      if trimmed.contains(".") || defaultExt.isEmpty { return trimmed }
      return "\(trimmed).\(defaultExt)"
    }
    let ts = Int(Date().timeIntervalSince1970 * 1000)
    return defaultExt.isEmpty ? "shared_\(ts)" : "shared_\(ts).\(defaultExt)"
  }

  private func copyFile(from sourceUrl: URL, to dir: URL, suggestedName: String?, fallbackMime: String?) -> [String: Any]? {
    let accessed = sourceUrl.startAccessingSecurityScopedResource()
    defer {
      if accessed { sourceUrl.stopAccessingSecurityScopedResource() }
    }
    let urlName = sourceUrl.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
    let fileName: String
    if !urlName.isEmpty && urlName != "/" && urlName.lowercased() != "file url" {
      fileName = urlName
    } else {
      fileName = cleanSuggestedName(suggestedName, defaultExt: sourceUrl.pathExtension)
    }
    let safeName = fileName.replacingOccurrences(of: "/", with: "_")
    let uniquePrefix = "\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(8))"
    let destUrl = dir.appendingPathComponent("\(uniquePrefix)_\(safeName)")

    var copied = false
    do {
      try FileManager.default.copyItem(at: sourceUrl, to: destUrl)
      copied = true
    } catch {
      // Thử đọc qua NSFileCoordinator (hữu ích khi chia sẻ file từ iCloud Drive / Zalo / Files).
      var coordError: NSError?
      NSFileCoordinator().coordinate(readingItemAt: sourceUrl, options: [], error: &coordError) { coordUrl in
        if (try? FileManager.default.copyItem(at: coordUrl, to: destUrl)) != nil {
          copied = true
        } else if let data = try? Data(contentsOf: coordUrl), !data.isEmpty {
          copied = (try? data.write(to: destUrl, options: .atomic)) != nil
        }
      }
    }
    guard copied else { return nil }

    let attrs = try? FileManager.default.attributesOfItem(atPath: destUrl.path)
    let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
    guard size > 0 else {
      try? FileManager.default.removeItem(at: destUrl)
      return nil
    }

    // Bảo vệ bổ sung: nếu iOS trả về file tạm chỉ chứa chuỗi "file:///..." thì giải tham chiếu sang file thật.
    if size < 2048 && (urlName.lowercased() == "file url" || destUrl.pathExtension.isEmpty),
       let text = try? String(contentsOf: destUrl, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
       text.hasPrefix("file://"),
       let realUrl = URL(string: text),
       realUrl != sourceUrl {
      try? FileManager.default.removeItem(at: destUrl)
      return copyFile(from: realUrl, to: dir, suggestedName: suggestedName, fallbackMime: fallbackMime)
    }

    let mime = mimeType(for: destUrl) ?? fallbackMime ?? "application/octet-stream"
    return [
      "path": destUrl.path,
      "name": fileName,
      "mimeType": mime,
      "sizeBytes": size,
    ]
  }

  private func saveData(_ data: Data, name: String, mimeType: String, to dir: URL) -> [String: Any]? {
    guard !data.isEmpty else { return nil }
    let safeName = name.replacingOccurrences(of: "/", with: "_")
    let uniquePrefix = "\(Int(Date().timeIntervalSince1970 * 1000))_\(UUID().uuidString.prefix(8))"
    let destUrl = dir.appendingPathComponent("\(uniquePrefix)_\(safeName)")
    do {
      try data.write(to: destUrl, options: .atomic)
      return [
        "path": destUrl.path,
        "name": name,
        "mimeType": mimeType,
        "sizeBytes": data.count,
      ]
    } catch {
      return nil
    }
  }

  private func mimeType(for url: URL) -> String? {
    let ext = url.pathExtension
    guard !ext.isEmpty, let utType = UTType(filenameExtension: ext) else { return nil }
    return utType.preferredMIMEType
  }

  private func cleanupOldFiles(in dir: URL) {
    let cutoff = Date().addingTimeInterval(-2 * 60 * 60)
    guard let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else {
      return
    }
    for url in items where url.lastPathComponent != "pending_share.json" {
      if let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, date < cutoff {
        try? FileManager.default.removeItem(at: url)
      }
    }
  }

  private func openHostApp() {
    guard let url = URL(string: Self.hostUrlString) else { return }
    var responder: UIResponder? = self
    while let current = responder {
      if let application = current as? UIApplication {
        application.open(url, options: [:], completionHandler: nil)
        return
      }
      responder = current.next
    }
  }

  private func finishExtension() {
    extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
  }
}
