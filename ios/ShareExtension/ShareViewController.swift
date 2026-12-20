import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Share Extension iOS: nhận tệp / ảnh / video / liên kết / văn bản từ bảng Chia sẻ (Ảnh, Tệp, Zalo, Mail...), chép vào App Group
/// rồi mở app chính qua `savinaerp://share-incoming`.
///
/// Bố cục trong App Group (`group.com.savina.enterprise.platform`), khớp `EpIncomingShareBridge` trong `AppDelegate.swift`:
///  - `incoming_share/<uuid>/<tên>`: tệp của MỘT lần chia sẻ (thư mục riêng nên không đè tên nhau);
///  - `incoming_share/pending_shares/<thời điểm>_<uuid>.json`: hàng đợi, mỗi lần chia sẻ một tệp (chia sẻ liên tiếp không mất).
/// Gói: `{id, files: [{path, name, mimeType, sizeBytes, error?}], text, subject}`; tệp bị bỏ qua có `path` rỗng và `error`
/// (vd `too_large`).
///
/// Bộ nhớ extension bị giới hạn (~120 MB): xử lý TUẦN TỰ từng mục, chép tệp bằng FileManager (không nạp cả tệp vào `Data`),
/// HEIC → JPEG bằng ImageIO, chỉ nhận dạng `Data` khi nguồn không đưa tệp và ≤ 20 MB.
final class ShareViewController: UIViewController {
  private static let appGroupId = "group.com.savina.enterprise.platform"
  private static let hostUrlString = "savinaerp://share-incoming"
  /// Trần mỗi tệp, khớp `CHAT_MAX_ATTACHMENT_BYTES` của máy chủ (100 MB) và Android.
  private static let maxFileBytes: Int64 = 100 * 1024 * 1024
  /// Mục chỉ có ở dạng `Data` (đã nằm trong bộ nhớ) lớn hơn mức này thì bỏ.
  private static let maxInMemoryBytes = 20 * 1024 * 1024
  /// Cạnh dài tối đa của ảnh JPEG đổi từ HEIC (ảnh 48 MP thu về ~12 MP để không vượt bộ nhớ extension).
  private static let maxJpegPixelSize = 4096
  private static let maxNameBytes = 180
  private static let maxAge: TimeInterval = 2 * 60 * 60
  private static let errTooLarge = "too_large"

  private let fm = FileManager.default
  private let spinner = UIActivityIndicatorView(style: .medium)
  private let label = UILabel()
  private var didStart = false
  private var didFinish = false

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor.black.withAlphaComponent(0.25)

    let card = UIView()
    card.backgroundColor = .systemBackground
    card.layer.cornerRadius = 16
    card.translatesAutoresizingMaskIntoConstraints = false

    spinner.startAnimating()
    label.text = Self.text("share_ext_sending", "Đang chuyển sang SVN ERP…")
    label.font = .systemFont(ofSize: 15, weight: .semibold)
    label.textColor = .label
    label.numberOfLines = 0
    label.textAlignment = .center

    let stack = UIStackView(arrangedSubviews: [spinner, label])
    stack.axis = .horizontal
    stack.spacing = 12
    stack.alignment = .center
    stack.translatesAutoresizingMaskIntoConstraints = false

    card.addSubview(stack)
    view.addSubview(card)

    NSLayoutConstraint.activate([
      card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      card.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
      card.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24),
      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
    ])
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !didStart else { return }
    didStart = true
    start()
  }

  // MARK: - Luồng chính

  private func start() {
    guard let container = fm.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupId) else {
      showMessageThenFinish(Self.text("share_ext_failed", "Không đọc được nội dung chia sẻ."))
      return
    }
    let root = container.appendingPathComponent("incoming_share", isDirectory: true)
    let queueDir = root.appendingPathComponent("pending_shares", isDirectory: true)
    try? fm.createDirectory(at: queueDir, withIntermediateDirectories: true)
    sweep(root: root, queueDir: queueDir)

    let session = ShareSession(root: root)
    try? fm.createDirectory(at: session.dir, withIntermediateDirectories: true)

    var providers: [NSItemProvider] = []
    for item in (extensionContext?.inputItems as? [NSExtensionItem]) ?? [] {
      if session.subject.isEmpty,
         let title = item.attributedTitle?.string.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
        session.subject = title
      }
      providers.append(contentsOf: item.attachments ?? [])
    }

    DispatchQueue.global(qos: .userInitiated).async {
      self.importSequentially(providers, index: 0, session: session) {
        DispatchQueue.main.async { self.finishImport(session: session, queueDir: queueDir) }
      }
    }
  }

  /// Từng mục một (không song song) để chỉ có một tệp/ảnh trong bộ nhớ tại một thời điểm.
  private func importSequentially(
    _ providers: [NSItemProvider], index: Int, session: ShareSession, done: @escaping () -> Void
  ) {
    guard index < providers.count else {
      done()
      return
    }
    importProvider(providers[index], session: session) {
      self.importSequentially(providers, index: index + 1, session: session, done: done)
    }
  }

  private func finishImport(session: ShareSession, queueDir: URL) {
    if !session.hasUsableFile {
      try? fm.removeItem(at: session.dir)
    }
    guard session.hasUsableContent else {
      showMessageThenFinish(
        session.hasTooLarge
          ? Self.text("share_ext_too_large", "Tệp quá lớn để gửi (tối đa 100 MB).")
          : Self.text("share_ext_failed", "Không đọc được nội dung chia sẻ."))
      return
    }
    guard enqueue(session.payload(), id: session.id, queueDir: queueDir) else {
      try? fm.removeItem(at: session.dir)
      showMessageThenFinish(Self.text("share_ext_failed", "Không đọc được nội dung chia sẻ."))
      return
    }
    openHostApp { opened in
      if opened {
        self.finishExtension()
      } else {
        // Gói đã nằm trong hàng đợi: app tự giao khi được mở (`sceneDidBecomeActive`).
        self.showMessageThenFinish(Self.text("share_ext_saved_open_app", "Đã lưu. Mở SVN ERP để gửi."))
      }
    }
  }

  private func enqueue(_ payload: [String: Any], id: String, queueDir: URL) -> Bool {
    guard JSONSerialization.isValidJSONObject(payload),
          let data = try? JSONSerialization.data(withJSONObject: payload, options: []) else {
      return false
    }
    let ms = Int64(Date().timeIntervalSince1970 * 1000)
    let url = queueDir.appendingPathComponent("\(ms)_\(id).json")
    return (try? data.write(to: url, options: .atomic)) != nil
  }

  // MARK: - Đọc từng mục

  private func importProvider(_ provider: NSItemProvider, session: ShareSession, completion: @escaping () -> Void) {
    let suggested = provider.suggestedName
    if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
      // `public.file-url`: phải dùng `loadItem` để lấy URL thật; `loadFileRepresentation(public.file-url)` chỉ cho một tệp tạm
      // tên "file URL" chứa chuỗi đường dẫn.
      provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
        if let url = self.extractUrl(from: data), url.isFileURL,
           self.importFile(at: url, nameOverride: nil, suggestedName: suggested, typeHint: nil, session: session) {
          completion()
          return
        }
        if let typeId = self.preferredBinaryTypeId(provider) {
          self.loadFileOrFallback(provider, typeId: typeId, session: session, completion: completion)
        } else {
          completion()
        }
      }
    } else if provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
      // Video: luôn đi đường tệp (`loadFileRepresentation`), không nạp vào bộ nhớ.
      let typeId = concreteTypeId(provider, conformingTo: .movie) ?? UTType.movie.identifier
      loadFileOrFallback(provider, typeId: typeId, session: session, completion: completion)
    } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
      // Lấy đúng kiểu ảnh đăng ký (vd `public.heic`) để biết định dạng thật và đặt đuôi tệp đúng.
      let typeId = concreteTypeId(provider, conformingTo: .image) ?? UTType.image.identifier
      loadFileOrFallback(provider, typeId: typeId, session: session, completion: completion)
    } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
      provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { data, _ in
        if let url = self.extractUrl(from: data) {
          if url.isFileURL {
            _ = self.importFile(at: url, nameOverride: nil, suggestedName: suggested, typeHint: nil, session: session)
          } else {
            session.addText(url.absoluteString)
          }
        }
        completion()
      }
    } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) && preferredBinaryTypeId(provider) == nil {
      provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { data, _ in
        if let text = data as? String {
          session.addText(text)
        } else if let attributed = data as? NSAttributedString {
          session.addText(attributed.string)
        } else if let raw = data as? Data, raw.count <= Self.maxInMemoryBytes {
          session.addText(String(data: raw, encoding: .utf8))
        }
        completion()
      }
    } else if let typeId = preferredBinaryTypeId(provider) {
      // Nhiều app (Zalo, Word, trình xem PDF) chia sẻ theo UTI riêng (pdf, docx, xlsx, public.data...) thay vì public.file-url.
      loadFileOrFallback(provider, typeId: typeId, session: session, completion: completion)
    } else {
      completion()
    }
  }

  /// `loadFileRepresentation` (tệp tạm, chỉ tồn tại trong callback nên phải chép ngay trong đó); không được thì `loadItem`
  /// (URL tệp, `UIImage`, hoặc `Data` ≤ 20 MB).
  private func loadFileOrFallback(
    _ provider: NSItemProvider, typeId: String, session: ShareSession, completion: @escaping () -> Void
  ) {
    let suggested = provider.suggestedName
    let hint = UTType(typeId)
    provider.loadFileRepresentation(forTypeIdentifier: typeId) { url, _ in
      if let url, self.importFile(at: url, nameOverride: nil, suggestedName: suggested, typeHint: hint, session: session) {
        completion()
        return
      }
      provider.loadItem(forTypeIdentifier: typeId, options: nil) { data, _ in
        if let url = self.extractUrl(from: data), url.isFileURL,
           self.importFile(at: url, nameOverride: nil, suggestedName: suggested, typeHint: hint, session: session) {
          completion()
          return
        }
        if let image = data as? UIImage {
          self.importImageObject(image, suggestedName: suggested, session: session)
        } else if let raw = data as? Data, !raw.isEmpty {
          self.importData(raw, suggestedName: suggested, typeHint: hint, session: session)
        }
        completion()
      }
    }
  }

  /// Chép một tệp vào thư mục của lần chia sẻ (HEIC → JPEG). Trả `true` khi đã xử lý xong mục này (kể cả khi bỏ vì quá
  /// 100 MB), `false` khi không đọc được để bên gọi thử cách khác.
  private func importFile(
    at source: URL, nameOverride: String?, suggestedName: String?, typeHint: UTType?, session: ShareSession
  ) -> Bool {
    let accessed = source.startAccessingSecurityScopedResource()
    defer {
      if accessed { source.stopAccessingSecurityScopedResource() }
    }
    let values = try? source.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .totalFileSizeKey])
    if values?.isDirectory == true { return false }

    let urlName = source.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
    let isUrlStub = urlName.lowercased() == "file url"
    var name: String
    if let nameOverride, !nameOverride.isEmpty {
      name = nameOverride
    } else if !urlName.isEmpty && urlName != "/" && !isUrlStub {
      name = urlName
    } else {
      let ext = source.pathExtension.isEmpty ? (typeHint?.preferredFilenameExtension ?? "") : source.pathExtension
      name = cleanSuggestedName(suggestedName, defaultExt: ext)
    }
    name = sanitizeName(name)
    if (name as NSString).pathExtension.isEmpty, let ext = typeHint?.preferredFilenameExtension {
      name += ".\(ext)"
    }

    // Biết trước dung lượng vượt trần: không chép.
    if let knownSize = (values?.fileSize ?? values?.totalFileSize).map({ Int64($0) }), knownSize > Self.maxFileBytes {
      session.addFile(errorEntry(name: name, mime: mimeType(forName: name, hint: typeHint), size: knownSize, error: Self.errTooLarge))
      return true
    }

    let dest = session.uniqueURL(for: name)
    guard copyItem(from: source, to: dest), let size = fileSize(dest), size > 0 else {
      try? fm.removeItem(at: dest)
      return false
    }
    if size > Self.maxFileBytes {
      try? fm.removeItem(at: dest)
      session.addFile(errorEntry(name: name, mime: mimeType(forName: name, hint: typeHint), size: size, error: Self.errTooLarge))
      return true
    }

    // iOS đôi khi đưa tệp tạm chỉ chứa chuỗi "file:///...": đi theo tới tệp thật.
    if size < 2048 && (isUrlStub || dest.pathExtension.isEmpty),
       let text = try? String(contentsOf: dest, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
       text.hasPrefix("file://"), let realUrl = URL(string: text), realUrl != source {
      try? fm.removeItem(at: dest)
      return importFile(at: realUrl, nameOverride: nil, suggestedName: suggestedName, typeHint: typeHint, session: session)
    }

    // HEIC/HEIF → JPEG từ bản sao cục bộ (bản gốc có thể nằm trên iCloud); đổi không được thì giữ HEIC.
    if isHeic(dest, hint: typeHint) {
      let jpg = session.uniqueURL(for: dest.deletingPathExtension().lastPathComponent + ".jpg")
      if convertHeicToJpeg(from: dest, to: jpg), let jpgSize = fileSize(jpg), jpgSize > 0 {
        try? fm.removeItem(at: dest)
        session.addFile(fileEntry(url: jpg, mime: "image/jpeg", size: jpgSize))
        return true
      }
      try? fm.removeItem(at: jpg)
    }

    session.addFile(fileEntry(url: dest, mime: mimeType(forName: dest.lastPathComponent, hint: typeHint), size: size))
    return true
  }

  /// Mục chỉ có ở dạng `Data`: > 20 MB thì bỏ (kèm lỗi), còn lại ghi ra tệp tạm rồi đi đường `importFile`.
  private func importData(_ data: Data, suggestedName: String?, typeHint: UTType?, session: ShareSession) {
    let ext = typeHint?.preferredFilenameExtension ?? "bin"
    let name = sanitizeName(cleanSuggestedName(suggestedName, defaultExt: ext))
    guard data.count <= Self.maxInMemoryBytes else {
      session.addFile(
        errorEntry(name: name, mime: mimeType(forName: name, hint: typeHint), size: Int64(data.count), error: Self.errTooLarge))
      return
    }
    let tmp = session.dir.appendingPathComponent(".tmp-\(UUID().uuidString)")
    guard (try? data.write(to: tmp, options: .atomic)) != nil else { return }
    defer { try? fm.removeItem(at: tmp) }
    _ = importFile(at: tmp, nameOverride: name, suggestedName: suggestedName, typeHint: typeHint, session: session)
  }

  private func importImageObject(_ image: UIImage, suggestedName: String?, session: ShareSession) {
    guard let jpeg = image.jpegData(compressionQuality: 0.9) else { return }
    let base = (sanitizeName(cleanSuggestedName(suggestedName, defaultExt: "jpg")) as NSString).deletingPathExtension
    importData(jpeg, suggestedName: base + ".jpg", typeHint: .jpeg, session: session)
  }

  // MARK: - Tệp

  private func copyItem(from source: URL, to dest: URL) -> Bool {
    if (try? fm.copyItem(at: source, to: dest)) != nil { return true }
    // iCloud Drive / Zalo / Tệp: đọc qua NSFileCoordinator (tải tệp về nếu cần).
    var copied = false
    var coordError: NSError?
    NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: source, options: [], error: &coordError) { readUrl in
      try? self.fm.removeItem(at: dest)
      if (try? self.fm.copyItem(at: readUrl, to: dest)) != nil {
        copied = true
      } else {
        copied = self.streamCopy(from: readUrl, to: dest)
      }
    }
    return copied
  }

  /// Chép theo khối 64 KB (không nạp cả tệp vào bộ nhớ); dừng ngay khi vượt trần (bên gọi thấy kích thước > trần).
  private func streamCopy(from source: URL, to dest: URL) -> Bool {
    guard let input = InputStream(url: source), let output = OutputStream(url: dest, append: false) else { return false }
    input.open()
    output.open()
    defer {
      input.close()
      output.close()
    }
    let chunk = 64 * 1024
    var buffer = [UInt8](repeating: 0, count: chunk)
    var total: Int64 = 0
    while true {
      let read = input.read(&buffer, maxLength: chunk)
      if read < 0 { return false }
      if read == 0 { break }
      var written = 0
      while written < read {
        let w = buffer.withUnsafeBufferPointer { ptr -> Int in
          guard let base = ptr.baseAddress else { return -1 }
          return output.write(base + written, maxLength: read - written)
        }
        if w <= 0 { return false }
        written += w
      }
      total += Int64(read)
      if total > Self.maxFileBytes { break }
    }
    return true
  }

  private func fileSize(_ url: URL) -> Int64? {
    guard let attrs = try? fm.attributesOfItem(atPath: url.path), let size = attrs[.size] as? NSNumber else { return nil }
    return size.int64Value
  }

  /// Ảnh HEIC/HEIF? Theo đuôi tệp / kiểu do nguồn khai báo; tệp không đuôi hoặc kiểu ảnh chung thì đọc đầu tệp để biết.
  private func isHeic(_ url: URL, hint: UTType?) -> Bool {
    let ext = url.pathExtension.lowercased()
    if ext == "heic" || ext == "heif" || ext == "hif" { return true }
    if let hint, hint.conforms(to: .heic) || hint.conforms(to: .heif) { return true }
    guard ext.isEmpty || hint?.conforms(to: .image) == true else { return false }
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let cfType = CGImageSourceGetType(src),
          let type = UTType(cfType as String) else {
      return false
    }
    return type.conforms(to: .heic) || type.conforms(to: .heif)
  }

  /// HEIC → JPEG (chất lượng 0.9) bằng ImageIO, đọc thẳng từ tệp (không dựng UIImage). Hướng chụp (EXIF orientation) được xoay
  /// thẳng vào điểm ảnh và ghi orientation = 1, nên ảnh đứng đúng chiều ở mọi nơi (kể cả máy chủ không đọc EXIF).
  private func convertHeicToJpeg(from source: URL, to dest: URL) -> Bool {
    return autoreleasepool { () -> Bool in
      let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
      guard let src = CGImageSourceCreateWithURL(source as CFURL, sourceOptions), CGImageSourceGetCount(src) > 0 else {
        return false
      }
      let index = CGImageSourceGetPrimaryImageIndex(src)
      var maxSide = Self.maxJpegPixelSize
      if let props = CGImageSourceCopyPropertiesAtIndex(src, index, nil) as? [CFString: Any],
         let width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
         let height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
         width > 0, height > 0 {
        maxSide = min(max(width, height), Self.maxJpegPixelSize)
      }
      let thumbnailOptions: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: maxSide,
        kCGImageSourceShouldCacheImmediately: true,
      ]
      guard let image = CGImageSourceCreateThumbnailAtIndex(src, index, thumbnailOptions as CFDictionary),
            let destination = CGImageDestinationCreateWithURL(dest as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
        return false
      }
      let destinationOptions: [CFString: Any] = [
        kCGImageDestinationLossyCompressionQuality: 0.9,
        kCGImagePropertyOrientation: 1,
      ]
      CGImageDestinationAddImage(destination, image, destinationOptions as CFDictionary)
      return CGImageDestinationFinalize(destination)
    }
  }

  /// Xoá thư mục tệp / mục hàng đợi cũ hơn 2 giờ.
  private func sweep(root: URL, queueDir: URL) {
    let cutoff = Date().addingTimeInterval(-Self.maxAge)
    let keys: Set<URLResourceKey> = [.contentModificationDateKey]
    func isOld(_ url: URL) -> Bool {
      guard let date = (try? url.resourceValues(forKeys: keys))?.contentModificationDate else { return false }
      return date < cutoff
    }
    for url in (try? fm.contentsOfDirectory(at: queueDir, includingPropertiesForKeys: Array(keys))) ?? [] where isOld(url) {
      try? fm.removeItem(at: url)
    }
    for url in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: Array(keys))) ?? []
    where url.lastPathComponent != queueDir.lastPathComponent && isOld(url) {
      try? fm.removeItem(at: url)
    }
  }

  // MARK: - Tên tệp, kiểu

  private func concreteTypeId(_ provider: NSItemProvider, conformingTo parent: UTType) -> String? {
    for id in provider.registeredTypeIdentifiers {
      guard !id.lowercased().contains("thumbnail"), let type = UTType(id), !type.isDynamic, type.conforms(to: parent) else {
        continue
      }
      return id
    }
    return nil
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
    if let raw = data as? Data, raw.count < 4096 {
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
    let ts = Int64(Date().timeIntervalSince1970 * 1000)
    return defaultExt.isEmpty ? "shared_\(ts)" : "shared_\(ts).\(defaultExt)"
  }

  /// Bỏ đường dẫn, ký tự điều khiển / cấm, dấu chấm đầu (`..`), giới hạn độ dài; giữ nguyên chữ có dấu.
  private func sanitizeName(_ raw: String) -> String {
    let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
    var name = raw.components(separatedBy: forbidden).joined(separator: "_")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    while name.hasPrefix(".") { name.removeFirst() }
    name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    if name.isEmpty { name = "shared_\(Int64(Date().timeIntervalSince1970 * 1000))" }
    if name.utf8.count > Self.maxNameBytes {
      let ns = name as NSString
      let ext = ns.pathExtension
      let suffix = (ext.isEmpty || ext.count > 10) ? "" : ".\(ext)"
      var base = suffix.isEmpty ? name : ns.deletingPathExtension
      while !base.isEmpty && (base + suffix).utf8.count > Self.maxNameBytes { base.removeLast() }
      name = (base.isEmpty ? "shared" : base) + suffix
    }
    return name
  }

  private func mimeType(forName name: String, hint: UTType?) -> String {
    let ext = (name as NSString).pathExtension
    if !ext.isEmpty, let type = UTType(filenameExtension: ext), let mime = type.preferredMIMEType { return mime }
    return hint?.preferredMIMEType ?? "application/octet-stream"
  }

  private func fileEntry(url: URL, mime: String, size: Int64) -> [String: Any] {
    return ["path": url.path, "name": url.lastPathComponent, "mimeType": mime, "sizeBytes": size]
  }

  private func errorEntry(name: String, mime: String, size: Int64, error: String) -> [String: Any] {
    return ["path": "", "name": name, "mimeType": mime, "sizeBytes": size, "error": error]
  }

  // MARK: - Mở app chính, kết thúc

  /// Mở app chính bằng chuỗi responder tới `UIApplication`. Gọi qua runtime vì API mở URL bị cấm biên dịch trong extension
  /// (`APPLICATION_EXTENSION_API_ONLY = YES`). iOS 18 bỏ `openURL:` (luôn trả NO) nên dùng `openURL:options:completionHandler:`.
  private func openHostApp(completion: @escaping (Bool) -> Void) {
    guard let url = URL(string: Self.hostUrlString), let app = findApplication() else {
      completion(false)
      return
    }
    if #available(iOS 18.0, *) {
      let selector = NSSelectorFromString("openURL:options:completionHandler:")
      guard app.responds(to: selector), let imp = app.method(for: selector) else {
        completion(false)
        return
      }
      typealias OpenWithOptions = @convention(c) (AnyObject, Selector, AnyObject, AnyObject, AnyObject?) -> Void
      let open = unsafeBitCast(imp, to: OpenWithOptions.self)
      var reported = false
      let report: (Bool) -> Void = { ok in
        guard !reported else { return }
        reported = true
        completion(ok)
      }
      let handler: @convention(block) (Bool) -> Void = { ok in DispatchQueue.main.async { report(ok) } }
      open(app, selector, url as NSURL, NSDictionary(), unsafeBitCast(handler, to: AnyObject.self))
      // Phòng khi hệ thống không gọi lại: coi như chưa mở được (gói vẫn nằm trong hàng đợi).
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) { report(false) }
    } else {
      let selector = NSSelectorFromString("openURL:")
      guard app.responds(to: selector), let imp = app.method(for: selector) else {
        completion(false)
        return
      }
      typealias OpenUrl = @convention(c) (AnyObject, Selector, AnyObject) -> Bool
      let open = unsafeBitCast(imp, to: OpenUrl.self)
      completion(open(app, selector, url as NSURL))
    }
  }

  /// Đi theo chuỗi responder (VC → view → window → scene → UIApplication); `UIApplication.shared` bị cấm trong extension.
  private func findApplication() -> UIApplication? {
    var responder: UIResponder? = self
    while let current = responder {
      if let application = current as? UIApplication { return application }
      responder = current.next
    }
    return nil
  }

  private func showMessageThenFinish(_ message: String) {
    spinner.stopAnimating()
    spinner.isHidden = true
    label.text = message
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { self.finishExtension() }
  }

  private func finishExtension() {
    guard !didFinish else { return }
    didFinish = true
    extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
  }

  private static func text(_ key: String, _ fallback: String) -> String {
    return NSLocalizedString(key, tableName: nil, bundle: .main, value: fallback, comment: "")
  }
}

/// Kết quả gom được của một lần chia sẻ. Các mục xử lý tuần tự nhưng callback chạy trên nhiều luồng nên vẫn khoá.
private final class ShareSession {
  let id: String
  let dir: URL
  var subject = ""
  private let lock = NSLock()
  private var usedNames = Set<String>()
  private var files: [[String: Any]] = []
  private var texts: [String] = []

  init(root: URL) {
    id = UUID().uuidString
    dir = root.appendingPathComponent(id, isDirectory: true)
  }

  func addFile(_ entry: [String: Any]) {
    lock.lock()
    files.append(entry)
    lock.unlock()
  }

  func addText(_ text: String?) {
    guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return }
    lock.lock()
    if !texts.contains(trimmed) { texts.append(trimmed) }
    lock.unlock()
  }

  /// Đường dẫn không trùng trong thư mục của lần chia sẻ: `a.jpg`, `a (2).jpg`, ...
  func uniqueURL(for name: String) -> URL {
    lock.lock()
    defer { lock.unlock() }
    let ns = name as NSString
    let base = ns.deletingPathExtension
    let ext = ns.pathExtension
    var candidate = name
    var n = 2
    while usedNames.contains(candidate.lowercased()) ||
            FileManager.default.fileExists(atPath: dir.appendingPathComponent(candidate).path) {
      candidate = ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)"
      n += 1
    }
    usedNames.insert(candidate.lowercased())
    return dir.appendingPathComponent(candidate)
  }

  var hasUsableFile: Bool {
    lock.lock()
    defer { lock.unlock() }
    return files.contains { ($0["path"] as? String)?.isEmpty == false }
  }

  var hasUsableContent: Bool {
    lock.lock()
    let hasText = !texts.isEmpty
    lock.unlock()
    return hasText || hasUsableFile
  }

  var hasTooLarge: Bool {
    lock.lock()
    defer { lock.unlock() }
    return files.contains { ($0["error"] as? String) == "too_large" }
  }

  func payload() -> [String: Any] {
    lock.lock()
    defer { lock.unlock() }
    return ["id": id, "files": files, "text": texts.joined(separator: "\n"), "subject": subject]
  }
}
