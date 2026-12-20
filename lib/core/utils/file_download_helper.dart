import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../shared/widgets/in_app_file_viewer_screen.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Helper tiện ích tải tệp tin và lưu trữ trực tiếp vào bộ nhớ máy (Download directory)
/// Giải quyết triệt để vấn đề: bấm tải chỉ mở trình duyệt web xem trước chứ không lưu vào máy.
class FileDownloadHelper {
  /// Thực hiện toàn bộ quy trình: Lấy URL -> Tải bytes -> Lưu file vào Download -> Thông báo cho người dùng
  static Future<bool> downloadDocument({
    required BuildContext context,
    required String docName,
    required String fileName,
    required Future<String?> Function() fetchDownloadUrl,
    Dio? dioClient,
  }) async {
    final messenger = ScaffoldMessenger.of(context);

    // 1. Thông báo đang chuẩn bị tải
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Đang tải tệp: $fileName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 30),
      ),
    );

    try {
      // 2. Lấy link tải
      final downloadUrl = await fetchDownloadUrl();
      if (downloadUrl == null || downloadUrl.trim().isEmpty) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Không thể lấy liên kết tải của tài liệu này!'),
            backgroundColor: WebPalette.danger500,
          ),
        );
        return false;
      }

      // 3. Xác định thư mục lưu trữ trên thiết bị
      final saveDirectory = await _resolveSaveDirectory();
      var safeName = fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
      if (safeName.isEmpty) safeName = 'document_${DateTime.now().millisecondsSinceEpoch}';

      // Xử lý trùng tên: tự động thêm (1), (2)...
      var savePath = '${saveDirectory.path}/$safeName';
      var file = File(savePath);
      int counter = 1;
      final dotIndex = safeName.lastIndexOf('.');
      final baseName = dotIndex != -1 ? safeName.substring(0, dotIndex) : safeName;
      final ext = dotIndex != -1 ? safeName.substring(dotIndex) : '';

      while (await file.exists()) {
        savePath = '${saveDirectory.path}/$baseName ($counter)$ext';
        file = File(savePath);
        counter++;
      }

      // 4. Tiến hành tải xuống bằng Dio
      final isAbsoluteUrl = downloadUrl.startsWith('http://') || downloadUrl.startsWith('https://');
      // URL ký sẵn của kho tệp (MinIO, tên miền khác máy chủ API) phải tải bằng Dio TRẦN: Dio của app tự gắn
      // cookie + Authorization, kho sẽ từ chối (hai kiểu xác thực) và token bị gửi sang máy chủ khác.
      final apiHost = Uri.tryParse(AuthProvider.authBaseUrl)?.host.toLowerCase();
      final sameOrigin = !isAbsoluteUrl || Uri.tryParse(downloadUrl)?.host.toLowerCase() == apiHost;
      final dio = (sameOrigin ? dioClient : null) ?? Dio();
      final finalUrl = isAbsoluteUrl
          ? downloadUrl
          : (dio.options.baseUrl.isNotEmpty ? '${dio.options.baseUrl}$downloadUrl' : downloadUrl);

      await dio.download(finalUrl, savePath);

      // 5. Thông báo tải thành công kèm tuỳ chọn xem ngay trong app (không nhảy ra trình duyệt ngoài)
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Đã tải về máy: $safeName',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          backgroundColor: WebPalette.success500,
          duration: const Duration(seconds: 7),
          action: SnackBarAction(
            label: 'Xem ngay',
            textColor: Colors.white,
            onPressed: () async {
              if (!context.mounted) return;
              try {
                final bytes = await File(savePath).readAsBytes();
                if (!context.mounted) return;
                await InAppFileViewerScreen.open(
                  context,
                  fileName: safeName,
                  url: finalUrl,
                  initialBytes: bytes,
                );
              } catch (_) {
                if (!context.mounted) return;
                await InAppFileViewerScreen.open(context, fileName: safeName, url: finalUrl);
              }
            },
          ),
        ),
      );

      return true;
    } catch (e) {
      messenger.hideCurrentSnackBar();
      // Fallback: mở trực tiếp trong InAppFileViewerScreen thay vì đá ra trình duyệt ngoài
      try {
        final fallbackUrl = await fetchDownloadUrl();
        if (fallbackUrl != null && fallbackUrl.isNotEmpty && context.mounted) {
          await InAppFileViewerScreen.open(
            context,
            fileName: fileName,
            url: fallbackUrl,
          );
          return true;
        }
      } catch (_) {}

      messenger.showSnackBar(
        SnackBar(
          content: Text('Lỗi khi tải xuống: $e'),
          backgroundColor: WebPalette.danger500,
        ),
      );
      return false;
    }
  }

  /// Tìm thư mục lưu trữ phù hợp nhất trên từng nền tảng
  static Future<Directory> _resolveSaveDirectory() async {
    if (Platform.isAndroid) {
      // Ưu tiên thư mục Download công khai của Android (mọi File Manager đều thấy ngay)
      final publicDownload = Directory('/storage/emulated/0/Download');
      if (await publicDownload.exists()) {
        return publicDownload;
      }
      try {
        final extDir = await getExternalStorageDirectory();
        if (extDir != null) return extDir;
      } catch (_) {}
    } else if (Platform.isIOS) {
      return await getApplicationDocumentsDirectory();
    } else {
      try {
        final dlDir = await getDownloadsDirectory();
        if (dlDir != null) return dlDir;
      } catch (_) {}
    }

    return await getApplicationDocumentsDirectory();
  }
}
