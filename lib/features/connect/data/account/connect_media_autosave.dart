import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import 'connect_device_prefs.dart';

/// "Lưu ảnh/file tự động" (màn 11) làm Ở MÁY: khi bật, ảnh/video NHẬN được (người khác gửi) tự lưu vào thư viện ảnh (album "ERP Connect"),
/// tệp khác lưu vào thư mục tài liệu của app (`ERP Connect/`). Chỉ tin mới đến sau khi bật (không tải lại lịch sử). Tắt thì không tải gì.
/// Máy chủ chỉ giữ cờ trong quyền riêng tư (`autoSaveMedia`) để đổi máy vẫn nhớ; việc lưu không qua máy chủ.
class ConnectMediaAutoSave {
  ConnectMediaAutoSave({
    required this.wallet,
    required this.repositoryFor,
    bool Function()? enabled,
    Future<Uint8List> Function(String url)? download,
    Future<void> Function(Uint8List bytes, String fileName)? saveImage,
    Future<void> Function(Uint8List bytes, String fileName)? saveVideo,
    Future<void> Function(Uint8List bytes, String fileName)? saveFile,
  }) : _enabled = enabled ?? (() => ConnectDevicePrefs.autoSaveMedia),
       _download = download ?? _defaultDownload,
       _saveImage = saveImage ?? _defaultSaveImage,
       _saveVideo = saveVideo ?? _defaultSaveVideo,
       _saveFile = saveFile ?? _defaultSaveFile;

  final List<CustomerSession> Function() wallet;
  final ConnectChatRepository Function(String tenantCode) repositoryFor;
  final bool Function() _enabled;
  final Future<Uint8List> Function(String url) _download;
  final Future<void> Function(Uint8List bytes, String fileName) _saveImage;
  final Future<void> Function(Uint8List bytes, String fileName) _saveVideo;
  final Future<void> Function(Uint8List bytes, String fileName) _saveFile;

  final Map<String, StreamSubscription<ConnectEvent>> _subs = {};
  final Set<String> _done = {};

  /// Đã lưu (test).
  final List<String> saved = [];

  /// Nghe tin mới của mọi doanh nghiệp trong ví (gọi lại khi ví đổi).
  void sync() {
    final codes = {for (final s in wallet()) s.tenantCode};
    for (final k in _subs.keys.where((k) => !codes.contains(k)).toList()) {
      _subs.remove(k)?.cancel();
    }
    for (final code in codes) {
      _subs[code] ??= repositoryFor(code).events().where((e) => e.kind == ConnectEventKind.message).listen((e) => unawaited(handle(code, e)));
    }
  }

  Future<void> handle(String tenantCode, ConnectEvent e) async {
    if (!_enabled()) return;
    CustomerSession? session;
    for (final s in wallet()) {
      if (s.tenantCode == tenantCode) session = s;
    }
    if (session == null) return;
    final repo = repositoryFor(tenantCode);
    try {
      final page = await repo.loadMessages(e.conversationId);
      final list = e.messageId == null ? page.messages.reversed.take(1) : page.messages.where((m) => m.id == e.messageId);
      for (final m in list) {
        if (m.senderId == session.accountId || m.isDeleted || m.autoDeleted || !_done.add('$tenantCode/${m.id}')) continue;
        for (final a in m.attachments) {
          if (a.id.isEmpty) continue;
          final url = await repo.attachmentUrl(a.id, download: true);
          if (url == null || url.isEmpty) continue;
          final bytes = await _download(url);
          final name = a.fileName.isEmpty ? a.id : a.fileName;
          if (a.isImage) {
            await _saveImage(bytes, name);
          } else if (a.contentType.startsWith('video/')) {
            await _saveVideo(bytes, name);
          } else {
            await _saveFile(bytes, name);
          }
          saved.add(name);
        }
      }
    } catch (err) {
      debugPrint('[ConnectMediaAutoSave] $err');
    }
  }

  void dispose() {
    for (final s in _subs.values) {
      s.cancel();
    }
    _subs.clear();
  }

  static Future<Uint8List> _defaultDownload(String url) async {
    final r = await Dio().get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
    return Uint8List.fromList(r.data ?? const []);
  }

  static const String album = 'ERP Connect';

  static Future<void> _defaultSaveImage(Uint8List bytes, String fileName) async {
    if (!await Gal.hasPermission(toAlbum: true) && !await Gal.requestPermission(toAlbum: true)) return;
    await Gal.putImageBytes(bytes, album: album, name: fileName.replaceAll(RegExp(r'\.[^.]+$'), ''));
  }

  static Future<void> _defaultSaveVideo(Uint8List bytes, String fileName) async {
    if (!await Gal.hasPermission(toAlbum: true) && !await Gal.requestPermission(toAlbum: true)) return;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${DateTime.now().millisecondsSinceEpoch}-${_safe(fileName)}');
    await f.writeAsBytes(bytes, flush: true);
    try {
      await Gal.putVideo(f.path, album: album);
    } finally {
      try {
        await f.delete();
      } catch (_) {}
    }
  }

  static Future<void> _defaultSaveFile(Uint8List bytes, String fileName) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/$album');
    await dir.create(recursive: true);
    var target = File('${dir.path}/${_safe(fileName)}');
    if (await target.exists()) target = File('${dir.path}/${DateTime.now().millisecondsSinceEpoch}-${_safe(fileName)}');
    await target.writeAsBytes(bytes, flush: true);
  }

  static String _safe(String name) => name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
}
