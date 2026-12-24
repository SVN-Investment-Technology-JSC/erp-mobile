import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:xml/xml.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../core/network/api_client_helper.dart';
import 'in_app_media_player.dart';
import 'zoomable_image.dart';
import '../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// `officeLegacy`: Word/Excel/PowerPoint đời cũ và OpenDocument (`.doc .xls .ppt .pptx .odt .ods .odp .rtf`), xem qua bản PDF
/// máy chủ chuyển; `archive`: tệp nén không đọc được trong app (`.rar .7z .tar .gz`...) nên bấm là tải về.
enum InAppFileKind { image, pdf, excel, docx, zip, text, video, audio, officeLegacy, archive, other }

/// Xin bản PDF xem trước của tệp Office đời cũ (chat: `GET /api/platform/v1/chat/attachments/:id/preview`;
/// tài liệu Workspace: `GET /api/workspace/v1/documents/:id/download?mode=pdf`). Lỗi trả lời nhắn tiếng Việt của máy chủ.
typedef OfficePdfPreviewLoader = Future<({String? url, String? error})> Function();

typedef ParsedExcelSheet = ({String name, List<List<String>> rows, int totalRows});
typedef ParsedDocxBlock = ({String text, bool isHeading, List<List<String>>? tableRows});
typedef ParsedZipEntry = ({String name, int sizeBytes, bool isDir});

/// Màn hình xem tệp trực tiếp ngay trong app (không đá ra trình duyệt ngoài):
/// - Ảnh: zoom/pan bằng `InteractiveViewer`
/// - PDF: xem từng trang, zoom bằng `PdfPreview` (`printing`)
/// - Excel (`.xlsx`): đọc sheet & hiển thị bảng cuộn 2 chiều (có XML fallback chống lỗi `numFmtId`)
/// - Văn bản (`.txt`, `.csv`, `.json`, `.md`, `.xml`): hiển thị trực tiếp
/// - Word `.docx`: đọc đoạn văn, tiêu đề, bảng; CSV: xem dạng bảng (bật/tắt dạng chữ)
/// - Video / âm thanh: phát ngay trong app (`InAppMediaPlayer`)
/// - Office đời cũ (`.doc .xls .ppt .pptx .odt .ods .odp .rtf`): có [officePdfLoader] thì xem bản PDF máy chủ chuyển
/// - Tệp nén `.rar .7z ...`: tải về / chia sẻ ngay; định dạng khác: mở `inAppBrowserView`
///
/// Luôn tích hợp đủ 3 thao tác: **Xem trực tiếp**, **Tải về**, và **Xoá** (khi có quyền).
/// Nút thao tác thêm ở thanh dưới của màn xem tệp (ví dụ chat: Trả lời, Chuyển tiếp tin chứa tệp). Bấm xong đóng màn xem.
class InAppFileAction {
  const InAppFileAction({required this.label, required this.icon, required this.onSelected, this.slot});

  final String label;
  final IconData icon;

  /// Vị trí icon (MobileIconSlots) của nút; web gán icon thì vẽ icon web thay [icon].
  final String? slot;
  final VoidCallback onSelected;
}

class InAppFileViewerScreen extends StatefulWidget {
  final String fileName;
  final String? url;
  final Uint8List? initialBytes;
  final String? contentType;
  final bool canDelete;
  final Future<bool> Function()? onDelete;

  /// Có thì tệp Office đời cũ được xem dưới dạng PDF do máy chủ chuyển (không có thì giữ hành vi cũ: mở trình xem ngoài).
  final OfficePdfPreviewLoader? officePdfLoader;

  /// Có thì hiện thanh nút có chữ ở dưới (các nút này + "Chia sẻ"), như Zalo.
  final List<InAppFileAction> actions;

  const InAppFileViewerScreen({
    super.key,
    required this.fileName,
    this.url,
    this.initialBytes,
    this.contentType,
    this.canDelete = false,
    this.onDelete,
    this.officePdfLoader,
    this.actions = const [],
  });

  static const Set<String> _legacyOfficeExts = {'doc', 'xls', 'ppt', 'pptx', 'odt', 'ods', 'odp', 'rtf'};
  static const Set<String> _archiveExts = {'rar', '7z', 'tar', 'gz', 'tgz', 'bz2', 'xz'};
  static const Set<String> _videoExts = {'mp4', 'mov', 'm4v', 'webm', '3gp', 'mkv'};
  static const Set<String> _audioExts = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'oga', 'opus', 'flac', 'amr'};

  /// Đuôi tệp (chữ thường, không dấu chấm); rỗng nếu không có.
  static String extensionOf(String fileName) {
    final name = fileName.trim().toLowerCase();
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1);
  }

  /// Tệp Office đời cũ cần máy chủ chuyển sang PDF mới xem được (khớp web `office-preview`).
  static bool isLegacyOfficeFile(String fileName) => _legacyOfficeExts.contains(extensionOf(fileName));

  /// Phân loại tệp từ `contentType` và đuôi `fileName`.
  static InAppFileKind detectKind({required String fileName, String? contentType}) {
    // Tệp lưu nhãn `application/octet-stream` (kéo thả, dán, app mobile) thì quyết theo đuôi tệp như web.
    var ct = (contentType ?? '').toLowerCase().trim();
    if (ct == 'application/octet-stream' || ct == 'binary/octet-stream') ct = '';
    final lower = fileName.toLowerCase().trim();
    final ext = extensionOf(fileName);
    if (!ct.contains('svg') &&
        (ct.startsWith('image/') ||
            lower.endsWith('.png') ||
            lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.webp') ||
            lower.endsWith('.gif'))) {
      return InAppFileKind.image;
    }
    if (ct == 'application/pdf' || lower.endsWith('.pdf')) {
      return InAppFileKind.pdf;
    }
    if (ct.contains('spreadsheetml') || lower.endsWith('.xlsx')) {
      return InAppFileKind.excel;
    }
    if (ct.contains('wordprocessingml') || lower.endsWith('.docx')) {
      return InAppFileKind.docx;
    }
    if (ct == 'application/zip' || ct == 'application/x-zip-compressed' || lower.endsWith('.zip')) {
      return InAppFileKind.zip;
    }
    if (ct.startsWith('text/') ||
        ct == 'application/json' ||
        lower.endsWith('.txt') ||
        lower.endsWith('.csv') ||
        lower.endsWith('.json') ||
        lower.endsWith('.md') ||
        lower.endsWith('.xml') ||
        lower.endsWith('.log')) {
      return InAppFileKind.text;
    }
    if (ct.startsWith('video/') || _videoExts.contains(ext)) return InAppFileKind.video;
    if (ct.startsWith('audio/') || _audioExts.contains(ext)) return InAppFileKind.audio;
    if (_legacyOfficeExts.contains(ext) ||
        ct == 'application/msword' ||
        ct == 'application/vnd.ms-excel' ||
        ct == 'application/vnd.ms-powerpoint' ||
        ct == 'application/rtf' ||
        ct == 'text/rtf' ||
        ct.contains('presentationml') ||
        ct.contains('opendocument')) {
      return InAppFileKind.officeLegacy;
    }
    if (_archiveExts.contains(ext) ||
        ct == 'application/x-rar-compressed' ||
        ct == 'application/vnd.rar' ||
        ct == 'application/x-7z-compressed' ||
        ct == 'application/gzip' ||
        ct == 'application/x-tar') {
      return InAppFileKind.archive;
    }
    return InAppFileKind.other;
  }

  /// Đọc CSV (dấu phẩy hoặc chấm phẩy, có ngoặc kép) thành bảng để xem như Excel.
  static List<List<String>> parseCsv(String content, {int maxRows = 300}) {
    var text = content;
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final firstLine = text.split('\n').first;
    final sep = ';'.allMatches(firstLine).length > ','.allMatches(firstLine).length ? ';' : ',';
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          cell.write(ch);
        }
        continue;
      }
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == sep) {
        row.add(cell.toString());
        cell.clear();
      } else if (ch == '\n' || ch == '\r') {
        if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(cell.toString());
        cell.clear();
        rows.add(row);
        row = <String>[];
        if (rows.length >= maxRows) return rows;
      } else {
        cell.write(ch);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  /// Mở xem tệp trực tiếp trong app:
  /// - Ảnh, PDF, Excel `.xlsx`, Văn bản → mở `InAppFileViewerScreen` xem trực tiếp ngay.
  /// - Định dạng khác (`.docx`, `.xls`, ...) không có nút Xoá → mở thẳng `inAppBrowserView` luôn, không bắt chọn option!
  static Future<bool?> open(
    BuildContext context, {
    required String fileName,
    String? url,
    Uint8List? initialBytes,
    String? contentType,
    bool canDelete = false,
    Future<bool> Function()? onDelete,
    OfficePdfPreviewLoader? officePdfLoader,
    List<InAppFileAction> actions = const [],
  }) async {
    final kind = detectKind(fileName: fileName, contentType: contentType);
    // Tệp nén (trừ .zip xem được danh sách bên trong) không xem được trong app: bấm là tải về / chia sẻ như web.
    if (kind == InAppFileKind.archive && !canDelete) {
      await downloadAndShare(context, fileName: fileName, url: url, bytes: initialBytes);
      return null;
    }
    final opensOutside =
        kind == InAppFileKind.other || (kind == InAppFileKind.officeLegacy && officePdfLoader == null);
    // Có nút thao tác (trả lời, chuyển tiếp...) thì vẫn mở màn xem của app để hiện các nút đó.
    if (opensOutside && (url ?? '').isNotEmpty && !canDelete && actions.isEmpty) {
      final uri = Uri.tryParse(url!.trim());
      if (uri != null) {
        final opened = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
        if (opened) return null;
      }
    }
    if (!context.mounted) return null;
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => InAppFileViewerScreen(
          fileName: fileName,
          url: url,
          initialBytes: initialBytes,
          contentType: contentType,
          canDelete: canDelete,
          onDelete: onDelete,
          officePdfLoader: officePdfLoader,
          actions: actions,
        ),
      ),
    );
  }

  /// Tải tệp về máy / chia sẻ (chống lỗi FFI `objective_c` trên iOS Simulator và chống tràn SnackBar).
  static Future<bool> downloadAndShare(
    BuildContext context, {
    required String fileName,
    String? url,
    Uint8List? bytes,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final safeName = _sanitizeFileName(fileName);
    try {
      final data = bytes ?? await fetchFileBytes(url ?? '');
      if (data == null || data.isEmpty) {
        if (context.mounted) {
          _showShortSnack(messenger, 'Không thể tải dữ liệu tệp.', isError: true);
        }
        return false;
      }

      // 1. Lưu file tạm (fallback sang Directory.systemTemp nếu path_provider lỗi FFI trên iOS Simulator)
      Directory dir;
      try {
        dir = await getTemporaryDirectory();
      } catch (_) {
        dir = Directory.systemTemp;
      }
      final outFile = File('${dir.path}/$safeName');
      await outFile.writeAsBytes(data, flush: true);

      // 2. Mở Share/Save sheet hệ thống
      try {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(outFile.path)],
            fileNameOverrides: [safeName],
          ),
        );
        return true;
      } catch (_) {
        // Fallback 1: PDF dùng Printing.sharePdf
        if (safeName.toLowerCase().endsWith('.pdf')) {
          try {
            await Printing.sharePdf(bytes: data, filename: safeName);
            return true;
          } catch (_) {}
        }
        // Fallback 2: Mở in-app browser để lưu trực tiếp nếu SharePlus gặp lỗi dyld trên Simulator
        final uri = Uri.tryParse((url ?? '').trim());
        if (uri != null && await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) {
          return true;
        }
        if (context.mounted) {
          _showShortSnack(messenger, 'Đã lưu tạm tệp: $safeName');
        }
        return true;
      }
    } catch (_) {
      final uri = Uri.tryParse((url ?? '').trim());
      if (uri != null && await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) {
        return true;
      }
      if (context.mounted) {
        _showShortSnack(messenger, 'Không thể tải tệp xuống lúc này.', isError: true);
      }
      return false;
    }
  }

  static void _showShortSnack(ScaffoldMessengerState messenger, String msg, {bool isError = false}) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(msg, maxLines: 2, overflow: TextOverflow.ellipsis),
        backgroundColor: isError ? WebPalette.danger500 : WebPalette.success500,
      ),
    );
  }

  /// Lưu tệp VỀ MÁY (khác Chia sẻ): ảnh và video vào thư viện ảnh (album "SVN ERP"); tệp khác (PDF, Word, Excel...) qua hộp "Lưu vào..."
  /// của điện thoại để người dùng chọn thư mục (Tải xuống, Tệp, Drive...). Trả `true` khi đã lưu; người dùng đóng hộp thì `false`, không báo lỗi.
  static Future<bool> saveToDevice(
    BuildContext context, {
    required String fileName,
    String? url,
    Uint8List? bytes,
    InAppFileKind? kind,
    Future<Uint8List?> Function(String url)? fetchBytes,
    Future<void> Function(String path, {String? album})? putImage,
    Future<void> Function(String path, {String? album})? putVideo,
    Future<Uri?> Function({required String fileName, required Uint8List bytes})? saveFile,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final safeName = _sanitizeFileName(fileName);
    final detected = kind ?? detectKind(fileName: safeName, contentType: '');
    try {
      final data = bytes ?? await (fetchBytes ?? fetchFileBytes)(url ?? '');
      if (data == null || data.isEmpty) {
        _showShortSnack(messenger, 'Không thể tải dữ liệu tệp.', isError: true);
        return false;
      }
      // Thư viện ảnh của iOS/Android chỉ nhận ảnh và video phổ biến; WebM, MKV (vd. bản ghi họp cũ) đi qua hộp Lưu vào... như tệp thường.
      final galleryVideo = detected == InAppFileKind.video && !RegExp(r'\.(webm|mkv)$', caseSensitive: false).hasMatch(safeName);
      if (detected == InAppFileKind.image || galleryVideo) {
        Directory dir;
        try {
          dir = await getTemporaryDirectory();
        } catch (_) {
          dir = Directory.systemTemp;
        }
        final fallbackExt = detected == InAppFileKind.image ? '.jpg' : '.mp4';
        final hasExt = RegExp(r'\.[A-Za-z0-9]{2,5}$').hasMatch(safeName);
        final file = File('${dir.path}/${hasExt ? safeName : '$safeName$fallbackExt'}');
        await file.writeAsBytes(data, flush: true);
        try {
          final put = detected == InAppFileKind.image ? (putImage ?? Gal.putImage) : (putVideo ?? Gal.putVideo);
          await put(file.path, album: 'SVN ERP');
        } finally {
          try {
            await file.delete();
          } catch (_) {}
        }
        _showShortSnack(messenger, detected == InAppFileKind.image ? 'Đã lưu ảnh vào thư viện' : 'Đã lưu video vào thư viện');
        return true;
      }
      final saved = await (saveFile ?? _pickerSaveFile)(fileName: safeName, bytes: data);
      if (saved == null) return false; // người dùng đóng hộp Lưu vào...
      _showShortSnack(messenger, 'Đã lưu tệp: $safeName');
      return true;
    } on GalException catch (error) {
      _showShortSnack(
        messenger,
        error.type == GalExceptionType.permissionDenied
            ? 'Chưa có quyền lưu vào thư viện. Hãy cấp quyền Ảnh cho ứng dụng trong Cài đặt của điện thoại.'
            : error.type == GalExceptionType.notEnoughSpace
            ? 'Điện thoại không đủ dung lượng để lưu.'
            : 'Không lưu được tệp. Dùng Chia sẻ để lưu bằng ứng dụng khác.',
        isError: true,
      );
      return false;
    } catch (_) {
      _showShortSnack(messenger, 'Không lưu được tệp. Dùng Chia sẻ để lưu bằng ứng dụng khác.', isError: true);
      return false;
    }
  }

  static Future<Uri?> _pickerSaveFile({required String fileName, required Uint8List bytes}) =>
      FilePicker.saveFile(fileName: fileName, bytes: bytes, dialogTitle: 'Lưu tệp vào');

  static String _sanitizeFileName(String raw) {
    final clean = raw.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return clean.isEmpty ? 'document_${DateTime.now().millisecondsSinceEpoch}' : clean;
  }

  /// Tải bytes từ URL: tự gắn cookie nếu là URL cùng domain ERP, không gắn auth header cho presigned S3/MinIO URL.
  static Future<Uint8List?> fetchFileBytes(String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final isAbsolute = trimmed.startsWith('http://') || trimmed.startsWith('https://');
    final baseUri = Uri.tryParse(AuthProvider.authBaseUrl);
    final targetUri = isAbsolute ? Uri.tryParse(trimmed) : Uri.tryParse('${AuthProvider.authBaseUrl}$trimmed');
    if (targetUri == null) return null;

    final isSameOrigin = baseUri != null && targetUri.host.toLowerCase() == baseUri.host.toLowerCase();
    final dio = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 60),
      responseType: ResponseType.bytes,
      validateStatus: (s) => s != null && s < 400,
    ));
    if (isSameOrigin) {
      ApiClientHelper.configureDio(dio);
    }
    final res = await dio.get<List<int>>(isSameOrigin && !isAbsolute ? trimmed : targetUri.toString());
    final data = res.data;
    if (data == null || data.isEmpty) return null;
    return Uint8List.fromList(data);
  }

  /// Parse `.xlsx`: ưu tiên `excel`, nếu gặp lỗi `numFmtId` (file xuất từ WPS/LibreOffice/Excel cũ)
  /// thì tự động đọc thẳng XML (`xl/workbook.xml`, `xl/sharedStrings.xml`, `xl/worksheets/*.xml`), bỏ qua `styles.xml`.
  static List<ParsedExcelSheet> parseXlsxBytes(Uint8List bytes) {
    try {
      final decoded = xls.Excel.decodeBytes(bytes);
      final parsed = <ParsedExcelSheet>[];
      for (final entry in decoded.tables.entries) {
        final allRows = entry.value.rows;
        // Thư viện `excel` trả CHUỖI CÔNG THỨC (`+I19*D19`) cho ô có công thức, không có giá trị đã tính: gặp công thức thì đọc thẳng XML để
        // lấy giá trị đã lưu trong tệp (`<v>`), người xem thấy số chứ không thấy công thức.
        if (allRows.any((row) => row.any((cell) => cell?.value is xls.FormulaCellValue))) {
          return _decodeXlsxXmlFallback(bytes);
        }
        final limited = allRows.take(300).map((row) {
          return row.map((cell) => cell?.value?.toString() ?? '').toList();
        }).toList();
        parsed.add((name: entry.key, rows: limited, totalRows: allRows.length));
      }
      if (parsed.isNotEmpty) return parsed;
    } catch (_) {
      // Fallback sang XML parser trực tiếp (không phụ thuộc styles.xml / numFmtId).
    }
    return _decodeXlsxXmlFallback(bytes);
  }

  static List<ParsedExcelSheet> _decodeXlsxXmlFallback(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    ArchiveFile? findEntry(String path) {
      final target = path.toLowerCase();
      for (final f in archive.files) {
        if (f.name.toLowerCase() == target) return f;
      }
      return null;
    }

    String readUtf8(ArchiveFile f) {
      final content = f.content;
      if (content is List<int>) return utf8.decode(content, allowMalformed: true);
      return '';
    }

    // 1. Shared strings table
    final sharedStrings = <String>[];
    final ssFile = findEntry('xl/sharedStrings.xml');
    if (ssFile != null) {
      final doc = XmlDocument.parse(readUtf8(ssFile));
      for (final si in doc.findAllElements('si')) {
        final buf = StringBuffer();
        for (final t in si.findAllElements('t')) {
          buf.write(t.innerText);
        }
        sharedStrings.add(buf.toString());
      }
    }

    // 2. Sheet names from workbook.xml
    final sheetNames = <String>[];
    final wbFile = findEntry('xl/workbook.xml');
    if (wbFile != null) {
      final doc = XmlDocument.parse(readUtf8(wbFile));
      for (final sh in doc.findAllElements('sheet')) {
        final name = sh.getAttribute('name')?.trim();
        if (name != null && name.isNotEmpty) sheetNames.add(name);
      }
    }

    // 3. Collect worksheet files sorted numerically (sheet1.xml, sheet2.xml, ...)
    final sheetFiles = archive.files
        .where((f) {
          final n = f.name.toLowerCase();
          return n.startsWith('xl/worksheets/sheet') && n.endsWith('.xml');
        })
        .toList()
      ..sort((a, b) {
        final na = int.tryParse(RegExp(r'sheet(\d+)\.xml$', caseSensitive: false).firstMatch(a.name)?.group(1) ?? '') ?? 0;
        final nb = int.tryParse(RegExp(r'sheet(\d+)\.xml$', caseSensitive: false).firstMatch(b.name)?.group(1) ?? '') ?? 0;
        return na.compareTo(nb);
      });

    final result = <ParsedExcelSheet>[];
    for (var idx = 0; idx < sheetFiles.length; idx++) {
      final name = idx < sheetNames.length ? sheetNames[idx] : 'Sheet ${idx + 1}';
      final doc = XmlDocument.parse(readUtf8(sheetFiles[idx]));
      final rowEls = doc.findAllElements('row').toList();
      final rows = <List<String>>[];

      for (final rowEl in rowEls.take(300)) {
        final rowCells = <String>[];
        for (final c in rowEl.findElements('c')) {
          final ref = c.getAttribute('r') ?? '';
          final colIdx = _colIndexFromRef(ref);
          final targetIdx = colIdx ?? rowCells.length;
          while (rowCells.length <= targetIdx) {
            rowCells.add('');
          }
          final type = c.getAttribute('t') ?? '';
          String value = '';
          if (type == 's') {
            final vText = c.findElements('v').firstOrNull?.innerText.trim() ?? '';
            final sIdx = int.tryParse(vText);
            if (sIdx != null && sIdx >= 0 && sIdx < sharedStrings.length) {
              value = sharedStrings[sIdx];
            }
          } else if (type == 'inlineStr') {
            value = c.findAllElements('t').map((e) => e.innerText).join();
          } else {
            value = c.findElements('v').firstOrNull?.innerText ?? '';
          }
          rowCells[targetIdx] = value;
        }
        rows.add(rowCells);
      }
      result.add((name: name, rows: rows, totalRows: rowEls.length));
    }
    return result;
  }

  static int? _colIndexFromRef(String cellRef) {
    final letters = RegExp(r'^([A-Za-z]+)').firstMatch(cellRef)?.group(1);
    if (letters == null || letters.isEmpty) return null;
    int col = 0;
    for (final code in letters.toUpperCase().codeUnits) {
      col = col * 26 + (code - 64);
    }
    return col - 1;
  }

  /// Parse `.docx` trực tiếp từ `word/document.xml` (đoạn văn, tiêu đề & bảng) — xem ngay trong app.
  static List<ParsedDocxBlock> parseDocxBytes(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    ArchiveFile? docEntry;
    for (final f in archive.files) {
      if (f.name.toLowerCase() == 'word/document.xml') {
        docEntry = f;
        break;
      }
    }
    if (docEntry == null || docEntry.content is! List<int>) return const [];
    final xmlStr = utf8.decode(docEntry.content as List<int>, allowMalformed: true);
    final doc = XmlDocument.parse(xmlStr);
    final body = doc.findAllElements('body', namespace: '*').firstOrNull;
    if (body == null) return const [];

    final blocks = <ParsedDocxBlock>[];
    for (final child in body.childElements) {
      final local = child.name.local;
      if (local == 'p') {
        final styleVal = child
                .findAllElements('pStyle', namespace: '*')
                .firstOrNull
                ?.getAttribute('val', namespace: '*') ??
            '';
        final isHeading = styleVal.toLowerCase().contains('heading') || styleVal.toLowerCase() == 'title';
        final text = child.findAllElements('t', namespace: '*').map((e) => e.innerText).join().trim();
        if (text.isNotEmpty) {
          blocks.add((text: text, isHeading: isHeading, tableRows: null));
        }
      } else if (local == 'tbl') {
        final rows = <List<String>>[];
        for (final tr in child.findElements('tr', namespace: '*')) {
          final cells = <String>[];
          for (final tc in tr.findElements('tc', namespace: '*')) {
            final cellText = tc.findAllElements('t', namespace: '*').map((e) => e.innerText).join().trim();
            cells.add(cellText);
          }
          if (cells.isNotEmpty) rows.add(cells);
        }
        if (rows.isNotEmpty) {
          blocks.add((text: '', isHeading: false, tableRows: rows));
        }
      }
    }
    return blocks;
  }

  /// Parse `.zip`: liệt kê danh sách tệp bên trong để xem trước ngay trong app.
  static List<ParsedZipEntry> parseZipBytes(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    return archive.files
        .where((f) => !f.name.startsWith('__MACOSX/'))
        .map((f) => (name: f.name, sizeBytes: f.size, isDir: !f.isFile))
        .toList();
  }

  @override
  State<InAppFileViewerScreen> createState() => _InAppFileViewerScreenState();
}

class _InAppFileViewerScreenState extends State<InAppFileViewerScreen> {
  late final InAppFileKind _kind;
  Uint8List? _bytes;
  bool _loading = true;
  bool _downloading = false;
  bool _deleting = false;
  String? _error;

  List<ParsedExcelSheet> _sheets = const [];
  List<ParsedDocxBlock> _docxBlocks = const [];
  List<ParsedZipEntry> _zipEntries = const [];
  int _selectedSheetIndex = 0;

  /// Tệp Office đời cũ đã có bản PDF của máy chủ: hiện như PDF.
  bool _showAsPdf = false;
  String? _pdfName;

  /// CSV: xem dạng bảng (mặc định) hoặc chữ thô.
  List<List<String>>? _csvRows;
  bool _csvAsTable = true;

  final TransformationController _excelTransformController = TransformationController();
  double _excelScale = 1.0;

  @override
  void initState() {
    super.initState();
    _kind = InAppFileViewerScreen.detectKind(
      fileName: widget.fileName,
      contentType: widget.contentType,
    );
    _excelTransformController.addListener(_onExcelTransformChanged);
    _load();
  }

  @override
  void dispose() {
    _excelTransformController.removeListener(_onExcelTransformChanged);
    _excelTransformController.dispose();
    super.dispose();
  }

  void _onExcelTransformChanged() {
    final nextScale = _excelTransformController.value.getMaxScaleOnAxis();
    if ((nextScale - _excelScale).abs() >= 0.02 && mounted) {
      setState(() => _excelScale = nextScale);
    }
  }

  void _setExcelZoom(double targetScale) {
    final clamped = targetScale.clamp(0.35, 4.0);
    final current = _excelTransformController.value.clone();
    final curScale = current.getMaxScaleOnAxis();
    if (curScale <= 0) return;
    final factor = clamped / curScale;
    final m = Matrix4.identity()..scaleByDouble(factor, factor, 1.0, 1.0);
    _excelTransformController.value = m.multiplied(current);
    setState(() => _excelScale = clamped);
  }

  void _resetExcelZoom() {
    _excelTransformController.value = Matrix4.identity();
    setState(() => _excelScale = 1.0);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_kind == InAppFileKind.video || _kind == InAppFileKind.audio) {
        // Trình phát tự tải theo luồng, không cần tải trọn tệp trước.
        setState(() => _loading = false);
        return;
      }
      if (_kind == InAppFileKind.officeLegacy && widget.officePdfLoader != null) {
        await _loadOfficePdf();
        return;
      }
      // Word/Excel hiện đại (`.docx`, `.xlsx`): điện thoại không dựng được đúng bố cục (mất màu, ô gộp, công thức hiện thành chuỗi) nên ưu
      // tiên bản PDF máy chủ chuyển bằng LibreOffice. Máy chủ chưa bật/bận/lỗi thì lặng lẽ quay về cách dựng trong app như cũ.
      if ((_kind == InAppFileKind.excel || _kind == InAppFileKind.docx) && widget.officePdfLoader != null) {
        if (await _loadOfficePdf(silent: true)) return;
      }
      final opensOutside = _kind == InAppFileKind.other || _kind == InAppFileKind.officeLegacy;
      if (opensOutside && widget.initialBytes == null) {
        setState(() => _loading = false);
        // Tự mở luôn trong trình duyệt nội bộ, không bắt chọn option lại!
        if ((widget.url ?? '').isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _openInAppBrowser();
          });
        }
        return;
      }
      final bytes = widget.initialBytes ?? await InAppFileViewerScreen.fetchFileBytes(widget.url ?? '');
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        setState(() {
          _loading = false;
          _error = 'Không tải được nội dung tệp để xem trước.';
        });
        return;
      }

      if (_kind == InAppFileKind.excel) {
        _sheets = InAppFileViewerScreen.parseXlsxBytes(bytes);
      } else if (_kind == InAppFileKind.docx) {
        _docxBlocks = InAppFileViewerScreen.parseDocxBytes(bytes);
      } else if (_kind == InAppFileKind.zip) {
        _zipEntries = InAppFileViewerScreen.parseZipBytes(bytes);
      } else if (_kind == InAppFileKind.text && InAppFileViewerScreen.extensionOf(widget.fileName) == 'csv') {
        final rows = InAppFileViewerScreen.parseCsv(utf8.decode(bytes, allowMalformed: true));
        _csvRows = rows.isEmpty ? null : rows;
      }

      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      // Nếu lỗi đọc native và có URL → mở thẳng inAppBrowserView luôn!
      if ((widget.url ?? '').isNotEmpty) {
        setState(() => _loading = false);
        await _openInAppBrowser();
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Định dạng tệp này chưa hỗ trợ xem trực tiếp.';
      });
    }
  }

  /// Office đời cũ: xin bản PDF của máy chủ rồi hiện như PDF; lỗi thì hiện đúng lời nhắn của máy chủ kèm nút Tải về.
  /// `silent`: không hiện lỗi mà trả `false` để chỗ gọi quay về cách khác (dùng cho `.docx`/`.xlsx`). Trả `true` khi đã hiện bản PDF.
  Future<bool> _loadOfficePdf({bool silent = false}) async {
    ({String? url, String? error}) res;
    try {
      res = await widget.officePdfLoader!();
    } catch (_) {
      if (silent) return false;
      rethrow;
    }
    if (!mounted) return !silent;
    final pdfUrl = res.url ?? '';
    if (pdfUrl.isEmpty) {
      if (silent) return false;
      setState(() {
        _loading = false;
        _error = (res.error ?? '').trim().isNotEmpty
            ? res.error!.trim()
            : 'Không chuyển được tệp để xem trước, hãy tải về.';
      });
      return false;
    }
    final bytes = await InAppFileViewerScreen.fetchFileBytes(pdfUrl);
    if (!mounted) return !silent;
    if (bytes == null || bytes.isEmpty) {
      if (silent) return false;
      setState(() {
        _loading = false;
        _error = 'Không tải được bản xem trước, hãy tải về.';
      });
      return false;
    }
    final base = widget.fileName.contains('.')
        ? widget.fileName.substring(0, widget.fileName.lastIndexOf('.'))
        : widget.fileName;
    setState(() {
      _bytes = bytes;
      _showAsPdf = true;
      _pdfName = '$base.pdf';
      _loading = false;
    });
    return true;
  }

  Future<void> _handleDownload() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    // Bản PDF xem trước của tệp Office là bản chuyển đổi: Tải về luôn lấy tệp gốc.
    await InAppFileViewerScreen.downloadAndShare(
      context,
      fileName: widget.fileName,
      url: widget.url,
      bytes: _showAsPdf ? null : _bytes,
    );
    if (mounted) setState(() => _downloading = false);
  }

  /// Nút Tải xuống: lưu tệp về máy (ảnh, video vào thư viện; tệp khác qua hộp Lưu vào...). Bản PDF xem trước của tệp Office là bản chuyển
  /// đổi: luôn lấy tệp gốc từ địa chỉ.
  Future<void> _handleSave() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    await InAppFileViewerScreen.saveToDevice(
      context,
      fileName: widget.fileName,
      url: widget.url,
      bytes: _showAsPdf ? null : _bytes,
      kind: _kind,
    );
    if (mounted) setState(() => _downloading = false);
  }

  Future<void> _handleDelete() async {
    if (_deleting || widget.onDelete == null) return;
    setState(() => _deleting = true);
    final deleted = await widget.onDelete!();
    if (!mounted) return;
    setState(() => _deleting = false);
    if (deleted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _openInAppBrowser() async {
    final uri = Uri.tryParse((widget.url ?? '').trim());
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        title: Text(
          widget.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
        ),
        actions: [
          if (_kind == InAppFileKind.text && _csvRows != null)
            IconButton(
              tooltip: _csvAsTable ? 'Xem dạng chữ' : 'Xem dạng bảng',
              onPressed: () => setState(() => _csvAsTable = !_csvAsTable),
              icon: BrandSlotIcon.lucide(MobileIconSlots.filePreviewViewMode, _csvAsTable ? LucideIcons.alignLeft : LucideIcons.table2, color: WebPalette.neutral600),
            ),
          if ((widget.url ?? '').isNotEmpty &&
              _kind != InAppFileKind.image &&
              _kind != InAppFileKind.other &&
              _kind != InAppFileKind.officeLegacy &&
              _kind != InAppFileKind.video &&
              _kind != InAppFileKind.audio)
            IconButton(
              tooltip: 'Mở bằng trình xem hệ thống',
              onPressed: _openInAppBrowser,
              icon: BrandSlotIcon.lucide(MobileIconSlots.filePreviewOpenExternal, LucideIcons.externalLink, color: WebPalette.neutral600, size: 21),
            ),
          IconButton(
            key: const Key('viewerDownloadTop'),
            tooltip: 'Tải xuống máy',
            onPressed: _downloading ? null : _handleSave,
            icon: _downloading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : BrandSlotIcon.lucide(MobileIconSlots.filePreviewDownload, LucideIcons.download, color: WebPalette.info500),
          ),
          if (widget.canDelete && widget.onDelete != null)
            IconButton(
              tooltip: 'Xoá tệp',
              onPressed: _deleting ? null : _handleDelete,
              icon: _deleting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : BrandSlotIcon.lucide(MobileIconSlots.filePreviewDelete, LucideIcons.trash2, color: WebPalette.danger500),
            ),
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: widget.actions.isEmpty
          ? null
          : SafeArea(
              top: false,
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: WebPalette.neutral200)),
                ),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final action in widget.actions)
                      _ViewerAction(
                        slot: action.slot,
                        icon: action.icon,
                        label: action.label,
                        onTap: () {
                          Navigator.of(context).pop();
                          action.onSelected();
                        },
                      ),
                    _ViewerAction(
                      key: const Key('viewerDownload'),
                      slot: MobileIconSlots.filePreviewDownload,
                      icon: LucideIcons.download,
                      label: 'Tải xuống',
                      onTap: _downloading ? null : _handleSave,
                    ),
                    _ViewerAction(
                      slot: MobileIconSlots.filePreviewShare,
                      icon: LucideIcons.share,
                      label: 'Chia sẻ',
                      onTap: _downloading ? null : _handleDownload,
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(strokeWidth: 2.5),
            SizedBox(height: 12),
            Text('Đang mở tệp xem trước...', style: TextStyle(fontSize: 13, color: WebPalette.neutral500)),
          ],
        ),
      );
    }

    if (_error != null) {
      return _buildFallbackCard(_error!);
    }

    if (_showAsPdf && _bytes != null) {
      return PdfPreview(
        build: (_) async => _bytes!,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        allowPrinting: true,
        allowSharing: true,
        pdfFileName: _pdfName ?? widget.fileName,
      );
    }

    switch (_kind) {
      case InAppFileKind.image:
        if (_bytes == null) return _buildFallbackCard('Không có dữ liệu ảnh.');
        return Container(
          color: WebPalette.neutral900,
          width: double.infinity,
          height: double.infinity,
          child: ZoomableImage(
            child: Image.memory(_bytes!, fit: BoxFit.contain),
          ),
        );

      case InAppFileKind.pdf:
        if (_bytes == null) return _buildFallbackCard('Không có dữ liệu PDF.');
        return PdfPreview(
          build: (_) async => _bytes!,
          canChangePageFormat: false,
          canChangeOrientation: false,
          canDebug: false,
          allowPrinting: true,
          allowSharing: true,
          pdfFileName: widget.fileName,
        );

      case InAppFileKind.excel:
        if (_sheets.isEmpty) return _buildFallbackCard('Tệp Excel không có dữ liệu bảng.');
        final current = _sheets[_selectedSheetIndex.clamp(0, _sheets.length - 1)];
        final maxCols = current.rows.fold<int>(0, (acc, r) => r.length > acc ? r.length : acc);
        return Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: WebPalette.neutral200, width: 0.7)),
              ),
              child: Row(
                children: [
                  if (_sheets.length > 1)
                    Expanded(
                      child: SizedBox(
                        height: scaledExtent(context, 34),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _sheets.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 6),
                          itemBuilder: (_, idx) => ChoiceChip(
                            label: Text(_sheets[idx].name, style: const TextStyle(fontSize: 12)),
                            selected: idx == _selectedSheetIndex,
                            onSelected: (_) {
                              setState(() => _selectedSheetIndex = idx);
                              _resetExcelZoom();
                            },
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: Text(
                        current.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                      ),
                    ),
                  const SizedBox(width: 8),
                  _buildZoomToolbar(),
                ],
              ),
            ),
            if (current.totalRows > current.rows.length)
              Container(
                width: double.infinity,
                color: WebPalette.primary100Xfef3c7,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text(
                  'Đang hiển thị ${current.rows.length}/${current.totalRows} dòng đầu. Bấm Tải về hoặc Mở ngoài để xem toàn bộ.',
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.warning800X92400e),
                ),
              ),
            Expanded(
              child: current.rows.isEmpty || maxCols == 0
                  ? const Center(child: Text('Sheet trống.', style: TextStyle(color: WebPalette.neutral400)))
                  : _buildZoomableExcelTable(current.rows, maxCols),
            ),
          ],
        );

      case InAppFileKind.docx:
        if (_docxBlocks.isEmpty) return _buildFallbackCard('Tài liệu Word trống hoặc không đọc được nội dung.');
        return InteractiveViewer(
          minScale: 0.75,
          maxScale: 3.5,
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _docxBlocks.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, idx) {
              final b = _docxBlocks[idx];
              if (b.tableRows != null) {
                final rows = b.tableRows!;
                final maxCols = rows.fold<int>(0, (acc, r) => r.length > acc ? r.length : acc);
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Table(
                    defaultColumnWidth: const FixedColumnWidth(140),
                    border: TableBorder.all(color: WebPalette.neutral300, width: 0.7),
                    children: rows.asMap().entries.map((entry) {
                      final isHdr = entry.key == 0;
                      final r = entry.value;
                      return TableRow(
                        decoration: BoxDecoration(color: isHdr ? WebPalette.neutral100Xeff6ff : Colors.white),
                        children: List.generate(maxCols, (c) {
                          final val = c < r.length ? r[c] : '';
                          return Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              val,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: isHdr ? FontWeight.w700 : FontWeight.w400,
                                color: WebPalette.neutral900,
                              ),
                            ),
                          );
                        }),
                      );
                    }).toList(),
                  ),
                );
              }
              return SelectableText(
                b.text,
                style: TextStyle(
                  fontSize: b.isHeading ? 16 : 14,
                  fontWeight: b.isHeading ? FontWeight.w700 : FontWeight.w400,
                  height: 1.5,
                  color: WebPalette.neutral900,
                ),
              );
            },
          ),
        );

      case InAppFileKind.zip:
        if (_zipEntries.isEmpty) return _buildFallbackCard('Tệp nén trống.');
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: _zipEntries.length,
          separatorBuilder: (_, _) => const Divider(height: 12),
          itemBuilder: (_, idx) {
            final e = _zipEntries[idx];
            final kb = (e.sizeBytes / 1024).toStringAsFixed(1);
            return Row(
              children: [
                Icon(
                  e.isDir ? LucideIcons.folder : LucideIcons.file,
                  size: 18,
                  color: e.isDir ? WebPalette.warning600Xd97706 : WebPalette.info500,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    e.name,
                    style: const TextStyle(fontSize: 13, color: WebPalette.neutral900),
                  ),
                ),
                if (!e.isDir)
                  Text('$kb KB', style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
              ],
            );
          },
        );

      case InAppFileKind.video:
      case InAppFileKind.audio:
        return Container(
          color: WebPalette.neutral900,
          width: double.infinity,
          height: double.infinity,
          child: InAppMediaPlayer(
            url: widget.url,
            bytes: widget.initialBytes,
            fileName: widget.fileName,
            audioOnly: _kind == InAppFileKind.audio,
          ),
        );

      case InAppFileKind.officeLegacy:
      case InAppFileKind.archive:
        return _buildFallbackCard('Tệp này chưa xem trực tiếp được trong app. Bấm Tải về để mở bằng ứng dụng khác.');

      case InAppFileKind.text:
        final csv = _csvRows;
        if (csv != null && _csvAsTable) {
          final maxCols = csv.fold<int>(0, (acc, r) => r.length > acc ? r.length : acc);
          if (maxCols > 0) return _buildZoomableExcelTable(csv, maxCols);
        }
        final content = _bytes == null ? '' : utf8.decode(_bytes!, allowMalformed: true);
        return InteractiveViewer(
          minScale: 0.75,
          maxScale: 3.5,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              content.isEmpty ? '(Tệp trống)' : content,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.45, color: WebPalette.neutral900),
            ),
          ),
        );

      case InAppFileKind.other:
        return _buildFallbackCard('Đang mở tệp trong trình xem nội bộ...');
    }
  }

  Widget _buildZoomToolbar() {
    final pct = (_excelScale * 100).round();
    return Container(
      decoration: BoxDecoration(
        color: WebPalette.neutral100,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _setExcelZoom(_excelScale - 0.25),
            borderRadius: const BorderRadius.horizontal(left: Radius.circular(8)),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 7, vertical: 5),
              child: BrandSlotIcon.lucide(MobileIconSlots.filePreviewZoomOut, LucideIcons.minus, size: 16, color: WebPalette.neutral700),
            ),
          ),
          InkWell(
            onTap: _resetExcelZoom,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              child: Text(
                '$pct%',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
              ),
            ),
          ),
          InkWell(
            onTap: () => _setExcelZoom(_excelScale + 0.25),
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 7, vertical: 5),
              child: BrandSlotIcon.lucide(MobileIconSlots.filePreviewZoomIn, LucideIcons.plus, size: 16, color: WebPalette.neutral700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildZoomableExcelTable(List<List<String>> rows, int maxCols) {
    final colWidths = <int, TableColumnWidth>{
      0: const FixedColumnWidth(40),
    };
    for (var c = 0; c < maxCols; c++) {
      var maxLen = 4;
      final sampleLimit = rows.length > 80 ? 80 : rows.length;
      for (var r = 0; r < sampleLimit; r++) {
        if (c < rows[r].length) {
          final len = rows[r][c].trim().length;
          if (len > maxLen) maxLen = len;
        }
      }
      final width = (maxLen * 7.5 + 24).clamp(64.0, 240.0);
      colWidths[c + 1] = FixedColumnWidth(width);
    }

    return Container(
      color: WebPalette.neutral100,
      width: double.infinity,
      height: double.infinity,
      child: InteractiveViewer(
        transformationController: _excelTransformController,
        constrained: false,
        minScale: 0.35,
        maxScale: 4.0,
        boundaryMargin: const EdgeInsets.all(24),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: WebPalette.neutral300, width: 0.8),
            ),
            child: Table(
              columnWidths: colWidths,
              border: TableBorder.all(color: WebPalette.neutral200, width: 0.7),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: List.generate(rows.length, (rowIdx) {
                final row = rows[rowIdx];
                final isHeader = rowIdx == 0;
                return TableRow(
                  decoration: BoxDecoration(
                    color: isHeader
                        ? WebPalette.neutral100Xeff6ff
                        : (rowIdx.isEven ? Colors.white : WebPalette.neutral50),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                      child: Text(
                        '${rowIdx + 1}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: WebPalette.neutral400,
                        ),
                      ),
                    ),
                    ...List.generate(maxCols, (colIdx) {
                      final val = colIdx < row.length ? row[colIdx] : '';
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                        child: Text(
                          val,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isHeader ? FontWeight.w700 : FontWeight.w400,
                            color: WebPalette.neutral900,
                            height: 1.3,
                          ),
                        ),
                      );
                    }),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackCard(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.file, size: 44, color: WebPalette.info500),
              const SizedBox(height: 12),
              Text(
                widget.fileName,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if ((widget.url ?? '').isNotEmpty &&
                      _kind != InAppFileKind.officeLegacy &&
                      _kind != InAppFileKind.archive)
                    OutlinedButton.icon(
                      onPressed: _openInAppBrowser,
                      icon: BrandSlotIcon.lucide(MobileIconSlots.filePreviewOpenExternal, LucideIcons.externalLink, size: 17),
                      label: const Text('Mở lại trình xem'),
                    ),
                  FilledButton.icon(
                    onPressed: _downloading ? null : _handleSave,
                    icon: BrandSlotIcon.lucide(MobileIconSlots.filePreviewDownload, LucideIcons.download, size: 17),
                    label: const Text('Tải xuống'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _downloading ? null : _handleDownload,
                    icon: BrandSlotIcon.lucide(MobileIconSlots.filePreviewShare, LucideIcons.share, size: 17),
                    label: const Text('Chia sẻ'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewerAction extends StatelessWidget {
  const _ViewerAction({super.key, required this.icon, required this.label, required this.onTap, this.slot});

  final IconData icon;
  final String? slot;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null ? WebPalette.neutral400 : WebPalette.neutral900;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandSlotIcon.lucide(slot, icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 12, color: color)),
          ],
        ),
      ),
    );
  }
}
